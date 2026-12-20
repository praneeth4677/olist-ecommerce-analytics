"""Loads the 6 cleaned CSVs into MySQL WITHOUT LOAD DATA LOCAL INFILE (so error 2068 can't happen).
Run AFTER 01_schema.sql has created the empty tables.

    pip install pymysql
    python load_mysql.py                      # asks for your MySQL password
    python load_mysql.py <user> <host> <database> <cleaned_folder>

Blanks become NULL, '8.0' becomes 8. Works with Windows or Linux line endings.
Uses the csv module (not pandas), so the zstandard problem does not matter here."""
import csv, sys, os, getpass
from decimal import Decimal
from pathlib import Path
import pymysql

user   = sys.argv[1] if len(sys.argv) > 1 else "root"
host   = sys.argv[2] if len(sys.argv) > 2 else "localhost"
dbname = sys.argv[3] if len(sys.argv) > 3 else "olist"
folder = Path(sys.argv[4] if len(sys.argv) > 4 else "C:/Users/nagap/Desktop/Ecommerce-Analytics/Cleaned")
pw = os.environ.get("MYSQL_PWD") or getpass.getpass(f"MySQL password for {user}@{host} (press Enter if none): ")

# column kinds, in CSV order: t = text, i = integer, d<scale> = decimal
SPEC = {
 "dim_date": "t i i i t t t i i i",
 "dim_customers": "t t i t t d6 d6",
 "dim_sellers": "t i t t d6 d6",
 "dim_products": "t t t i i i i i i i",
 "fact_orders": "t t t t t t t t t i t i i i i i i i t d2 d2 i d2 i i t i i",
 "fact_order_items": "t i t t t d2 d2 t t t i d2",
}
ORDER = ["dim_date", "dim_customers", "dim_sellers", "dim_products", "fact_orders", "fact_order_items"]

def conv(kind, x):
    if x is None or x.strip() == "":
        return None
    if kind == "t": return x
    if kind == "i": return int(Decimal(x))
    return Decimal(x).quantize(Decimal(1).scaleb(-int(kind[1:])))

con = pymysql.connect(host=host, user=user, password=pw, database=dbname, charset="utf8mb4")
cur = con.cursor()
cur.execute("SET FOREIGN_KEY_CHECKS = 0")
for t in ORDER:
    kinds = SPEC[t].split()
    with open(folder / f"{t}.csv", newline="", encoding="utf-8") as f:
        rd = csv.reader(f); header = next(rd)
        assert len(header) == len(kinds), (t, len(header), len(kinds))
        sql = f"INSERT INTO {t} ({', '.join('`'+c+'`' for c in header)}) VALUES ({', '.join(['%s']*len(header))})"
        batch, n = [], 0
        for row in rd:
            batch.append([conv(k, v) for k, v in zip(kinds, row)])
            if len(batch) == 5000:
                cur.executemany(sql, batch); n += len(batch); batch = []
        if batch: cur.executemany(sql, batch); n += len(batch)
    con.commit(); print(f"{t:18s} {n:>8,} rows loaded")
cur.execute("SET FOREIGN_KEY_CHECKS = 1"); con.commit()
cur.execute("SELECT COUNT(*) FROM dim_customers WHERE lat IS NULL"); print("customers with no coordinates:", cur.fetchone()[0], "(expected 279)")
cur.execute("SELECT ROUND(SUM(price),2) FROM fact_order_items WHERE is_valid_order=1"); print("valid-order revenue:", cur.fetchone()[0], "(expected 13494400.74)")
con.close()