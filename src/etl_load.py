"""Load the raw Superstore CSV into PostgreSQL and build the star schema.

The raw file holds three worksheets stacked one after another:
  1. Orders   (21 columns, 9,994 rows)
  2. People   ("Person,Region" header, regional managers)
  3. Returns  ("Returned,Order ID" header, returned order IDs)

Steps
  extract   split the file into its three worksheets
  load      copy each into a text-only staging table (sql/01_schema.sql)
  transform run sql/02_transform.sql to populate the dimensions and fact table

Run:
  createdb superstore
  python src/etl_load.py                       # uses $DATABASE_URL or local default
  python src/etl_load.py postgresql://user:pass@host:5432/superstore
"""
import csv
import io
import os
import sys
from pathlib import Path

import psycopg2

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "data" / "raw" / "superstore.csv"
SQL = ROOT / "sql"
DSN = sys.argv[1] if len(sys.argv) > 1 else os.environ.get("DATABASE_URL", "dbname=superstore")
HEADERS = {"Row ID": "orders", "Person": "people", "Returned": "returns"}


def extract(path: Path) -> dict[str, list[list[str]]]:
    """Split the stacked CSV into orders, people and returns rows."""
    sheets: dict[str, list[list[str]]] = {"orders": [], "people": [], "returns": []}
    current = None
    with path.open(newline="", encoding="utf-8") as f:
        for row in csv.reader(f):
            if not any(cell.strip() for cell in row):
                continue
            if row[0].strip() in HEADERS:
                current = HEADERS[row[0].strip()]
                continue
            width = 21 if current == "orders" else 2
            sheets[current].append((row + [""] * width)[:width])
    return sheets


def copy_rows(cur, table: str, rows: list[list[str]]) -> None:
    buf = io.StringIO()
    csv.writer(buf).writerows(rows)
    buf.seek(0)
    cur.copy_expert(f"COPY retail.{table} FROM STDIN WITH (FORMAT csv, NULL '')", buf)


def main() -> None:
    sheets = extract(RAW)
    print("Extracted:", {k: len(v) for k, v in sheets.items()})
    with psycopg2.connect(DSN) as conn, conn.cursor() as cur:
        cur.execute((SQL / "01_schema.sql").read_text())
        copy_rows(cur, "stg_superstore", sheets["orders"])
        copy_rows(cur, "stg_people", sheets["people"])
        copy_rows(cur, "stg_returns", sheets["returns"])
        cur.execute((SQL / "02_transform.sql").read_text())
        for notice in conn.notices:
            print(notice.strip())
        for table in ["dim_date", "dim_customer", "dim_product", "dim_geography", "dim_ship_mode", "fact_sales"]:
            cur.execute(f"SELECT COUNT(*) FROM retail.{table}")
            print(f"  {table:15s} {cur.fetchone()[0]:>6,} rows")
    print("Star schema ready in schema 'retail'.")


if __name__ == "__main__":
    main()
