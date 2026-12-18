"""Configuration: DB connection params and paths. Values come from environment variables / .env."""
import os
from pathlib import Path

try:
    from dotenv import load_dotenv
    load_dotenv()
except ImportError:  # python-dotenv is optional
    pass

ROOT_DIR = Path(__file__).resolve().parents[1]
SQL_DIR = ROOT_DIR / "sql"
RAW_DIR = ROOT_DIR / "data" / "raw"

DB_HOST = os.getenv("DB_HOST", "127.0.0.1")
DB_PORT = int(os.getenv("DB_PORT", "3306"))
DB_USER = os.getenv("DB_USER", "root")
DB_PASSWORD = os.getenv("DB_PASSWORD", "")

STG_SCHEMA = "stg"
DW_SCHEMA = "dw"

SOURCE_BASE_URL = (
    "https://raw.githubusercontent.com/graphql-compose/graphql-compose-examples/"
    "master/examples/northwind/data/csv"
)

# staging table name -> source file name on GitHub (raw copy is saved as raw_<table>.csv)
SOURCE_TABLES = {
    "categories": "categories.csv",
    "customers": "customers.csv",
    "employees": "employees.csv",
    "employee_territories": "employee_territories.csv",
    "orders": "orders.csv",
    "order_details": "order_details.csv",
    "products": "products.csv",
    "regions": "regions.csv",
    "shippers": "shippers.csv",
    "suppliers": "suppliers.csv",
    "territories": "territories.csv",
}
