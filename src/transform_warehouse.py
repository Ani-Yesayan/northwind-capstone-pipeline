"""Phase 2: build dw tables and run the idempotent upsert scripts (04_ and 05_); plus quality checks."""
from sqlalchemy import text

from . import config
from .db_connector import get_engine, run_sql_file

FACT_AND_DIMS = ["dim_customer", "dim_product", "dim_employee", "dim_shipper", "fact_sales"]


def create_warehouse() -> None:
    engine = get_engine()
    with engine.connect() as conn:
        n = conn.execute(text("SELECT COUNT(*) FROM information_schema.tables "
                              "WHERE table_schema='dw' AND table_name='dim_date'")).scalar()
        filled = 0
        if n:
            filled = conn.execute(text("SELECT COUNT(*) FROM dw.dim_date")).scalar()
    # 2,921,xxx days expected; skip the heavy generator if the table is already complete
    if filled >= 2_900_000:
        print("  dim_date already generated -> running DDL only")
        from .db_connector import _split_statements
        sql = (config.SQL_DIR / "03_create_warehouse.sql").read_text(encoding="utf-8")
        stmts = [s for s in _split_statements(sql) if not s.startswith("INSERT IGNORE INTO dw.dim_date")]
        with engine.begin() as conn:
            for s in stmts:
                if "tmp_digits" in s:
                    continue
                conn.execute(text(s))
        return
    run_sql_file(engine, config.SQL_DIR / "03_create_warehouse.sql")


def load_warehouse() -> None:
    engine = get_engine()
    run_sql_file(engine, config.SQL_DIR / "04_upsert_dimensions.sql")
    run_sql_file(engine, config.SQL_DIR / "05_upsert_fact_sales.sql")


def snapshot() -> dict[str, tuple]:
    """CHECKSUM of the business tables (dim_date excluded: static) used to prove idempotency."""
    engine = get_engine()
    out = {}
    with engine.connect() as conn:
        for t in FACT_AND_DIMS:
            cnt = conn.execute(text(f"SELECT COUNT(*) FROM dw.{t}")).scalar()
            chk = conn.execute(text(f"CHECKSUM TABLE dw.{t}")).fetchone()[1]
            out[t] = (cnt, chk)
    return out


def validate_warehouse() -> bool:
    """Row-count reconciliation + duplicate + orphan checks. Returns True when all pass."""
    engine = get_engine()
    checks = {
        "fact rows == stg.order_details rows":
            "SELECT (SELECT COUNT(*) FROM dw.fact_sales) = (SELECT COUNT(*) FROM stg.order_details)",
        "net revenue reconciles with stg":
            "SELECT ABS((SELECT SUM(net_amount) FROM dw.fact_sales) - "
            "(SELECT SUM(unitPrice*quantity*(1-discount)) FROM stg.order_details)) < 0.01",
        "no duplicate (order_id, product_id)":
            "SELECT COUNT(*) = 0 FROM (SELECT order_id, product_id FROM dw.fact_sales "
            "GROUP BY order_id, product_id HAVING COUNT(*) > 1) d",
        "no orphan customer_key":
            "SELECT COUNT(*) = 0 FROM dw.fact_sales f LEFT JOIN dw.dim_customer d USING (customer_key) WHERE d.customer_key IS NULL",
        "no orphan product_key":
            "SELECT COUNT(*) = 0 FROM dw.fact_sales f LEFT JOIN dw.dim_product d USING (product_key) WHERE d.product_key IS NULL",
        "no orphan employee_key":
            "SELECT COUNT(*) = 0 FROM dw.fact_sales f LEFT JOIN dw.dim_employee d USING (employee_key) WHERE d.employee_key IS NULL",
        "no orphan shipper_key":
            "SELECT COUNT(*) = 0 FROM dw.fact_sales f LEFT JOIN dw.dim_shipper d USING (shipper_key) WHERE d.shipper_key IS NULL",
        "no orphan order_date_key":
            "SELECT COUNT(*) = 0 FROM dw.fact_sales f LEFT JOIN dw.dim_date d ON d.date_key = f.order_date_key WHERE d.date_key IS NULL",
        "dim_date reaches 9999-12-31":
            "SELECT MAX(full_date) = '9999-12-31' AND MIN(full_date) = '1990-01-01' FROM dw.dim_date",
    }
    ok = True
    with engine.connect() as conn:
        for name, q in checks.items():
            passed = bool(conn.execute(text(q)).scalar())
            ok &= passed
            print(f"  [{'PASS' if passed else 'FAIL'}] {name}")
    return ok
