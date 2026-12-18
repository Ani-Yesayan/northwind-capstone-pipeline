"""Phase 1: extract the 11 Northwind CSVs (if needed) and load them 1:1 into the stg schema."""
import urllib.request

import pandas as pd
from sqlalchemy import text

from . import config
from .db_connector import get_engine


def extract_raw_csvs(refresh: bool = False) -> None:
    """Download the 11 source CSVs to data/raw/raw_<table>.csv (skipped if already present)."""
    config.RAW_DIR.mkdir(parents=True, exist_ok=True)
    for table, fname in config.SOURCE_TABLES.items():
        target = config.RAW_DIR / f"raw_{table}.csv"
        if target.exists() and not refresh:
            continue
        url = f"{config.SOURCE_BASE_URL}/{fname}"
        print(f"  downloading {url}")
        urllib.request.urlretrieve(url, target)


def load_staging() -> dict[str, int]:
    """TRUNCATE + reload every stg table from its raw CSV -> repeatable on every run."""
    engine = get_engine(config.STG_SCHEMA)
    counts = {}
    for table in config.SOURCE_TABLES:
        path = config.RAW_DIR / f"raw_{table}.csv"
        # everything read as text; the literal string NULL (SQL Server export) becomes a real NULL
        df = pd.read_csv(path, dtype=str, keep_default_na=False, na_values=["NULL"])
        df = df.astype(object).where(df.notna(), None)
        with engine.begin() as conn:
            conn.execute(text(f"TRUNCATE TABLE `{table}`"))
            df.to_sql(table, conn, if_exists="append", index=False, chunksize=2000, method="multi")
        counts[table] = len(df)
        print(f"  stg.{table}: {len(df)} rows")
    return counts
