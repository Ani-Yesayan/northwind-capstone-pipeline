"""Master entry point:  python run_pipeline.py [--refresh-raw] [--verify-idempotency]"""
import argparse
import sys
import time

from src import config
from src.db_connector import get_engine, run_sql_file
from src.stage_raw_data import extract_raw_csvs, load_staging
from src.transform_warehouse import (create_warehouse, load_warehouse, snapshot, validate_warehouse)


def main() -> int:
    ap = argparse.ArgumentParser(description="Northwind end-to-end ETL pipeline (stg -> dw)")
    ap.add_argument("--refresh-raw", action="store_true", help="re-download the raw CSVs from GitHub")
    ap.add_argument("--verify-idempotency", action="store_true",
                    help="run the dw load a second time and compare table checksums")
    args = ap.parse_args()
    t0 = time.time()

    print("[1/6] Creating schemas stg and dw")
    run_sql_file(get_engine(), config.SQL_DIR / "01_create_db_and_schemas.sql")
    print("[2/6] Creating staging tables")
    run_sql_file(get_engine(), config.SQL_DIR / "02_create_staging.sql")
    print("[3/6] Extracting raw CSVs and loading stg (1:1)")
    extract_raw_csvs(refresh=args.refresh_raw)
    load_staging()
    print("[4/6] Creating warehouse tables + date dimension")
    create_warehouse()
    print("[5/6] Upserting dimensions and fact_sales")
    load_warehouse()
    print("[6/6] Validating")
    ok = validate_warehouse()

    if args.verify_idempotency:
        print("Idempotency check: snapshot -> re-run stg + dw load -> snapshot")
        before = snapshot()
        load_staging()
        load_warehouse()
        after = snapshot()
        same = before == after
        for t in before:
            print(f"  {t}: {before[t]} -> {after[t]}")
        print(f"  [{'PASS' if same else 'FAIL'}] identical final state")
        ok &= same

    print(f"Done in {time.time() - t0:.0f}s - {'SUCCESS' if ok else 'CHECKS FAILED'}")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
