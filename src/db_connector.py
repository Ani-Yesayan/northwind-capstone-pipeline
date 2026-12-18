"""Thin wrapper around a SQLAlchemy engine (MySQL / PyMySQL) + SQL-file runner."""
import re
from pathlib import Path
from urllib.parse import quote_plus

from sqlalchemy import create_engine, text
from sqlalchemy.engine import Engine

from . import config


def get_engine(schema: str | None = None) -> Engine:
    pwd = quote_plus(config.DB_PASSWORD)
    db = f"/{schema}" if schema else ""
    url = f"mysql+pymysql://{config.DB_USER}:{pwd}@{config.DB_HOST}:{config.DB_PORT}{db}?charset=utf8mb4"
    return create_engine(url, pool_pre_ping=True)


def _split_statements(sql: str) -> list[str]:
    sql = re.sub(r"--[^\n]*", "", sql)             # strip line comments
    sql = re.sub(r"/\*.*?\*/", "", sql, flags=re.S)  # strip block comments
    return [s.strip() for s in sql.split(";") if s.strip()]


def run_sql_file(engine: Engine, path: Path) -> None:
    """Execute every statement of a .sql file in one transaction."""
    statements = _split_statements(Path(path).read_text(encoding="utf-8"))
    with engine.begin() as conn:
        for stmt in statements:
            conn.execute(text(stmt))
    print(f"  ran {Path(path).name} ({len(statements)} statements)")
