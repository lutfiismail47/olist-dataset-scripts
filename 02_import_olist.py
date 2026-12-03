"""
02_import_olist.py  |  Pembersihan dan impor CSV Olist ke MySQL (10 tabel)

Prasyarat:
    pip install pymysql pandas
    1) Jalankan 01_ddl.sql terlebih dahulu (membuat database dan tabel kosong).
    2) Siapkan folder berisi 8 file CSV Olist (geolocation tidak dipakai).

Contoh:
    python 02_import_olist.py --dir "D:/olist" --user root --password "katasandi"
    python 02_import_olist.py --dir ./olist --user root --password "x" --truncate

Aturan pembersihan (semuanya berasal dari audit Tahap 1-3):
  - Semua kolom dibaca sebagai teks agar kode zip '01046' tidak menjadi 1046.
  - Sel kosong menjadi NULL; teks seperti "NA" tidak diubah.
  - customers   : customer_unique_id yang unik (96.096 baris).
  - zip_codes   : pasangan (zip, state) dari customers.csv (zip -> state tanpa pelanggaran).
  - orders      : orders.csv digabung customers.csv lewat customer_id.
  - reviews     : satu baris per review_id (isinya identik pada semua duplikat).
  - order_reviews : pasangan (order_id, review_id) dari order_reviews.csv.
  - product_categories : 71 baris translasi + 2 kategori yang hilang di data sumber.
  - products    : kolom salah eja (lenght) diganti length.
  - Spasi di tepi dan spasi ganda pada nama kota dirapikan.
"""
import argparse
import glob
import os
import sys

import pandas as pd
import pymysql

# Dua kategori yang dipakai products.csv tetapi tidak ada di file translasi.
# Nama Inggris di bawah adalah TERJEMAHAN BUATAN KELOMPOK, bukan dari dataset.
EXTRA_CATEGORIES = [
    ("pc_gamer", "pc_gamer"),
    ("portateis_cozinha_e_preparadores_de_alimentos",
     "portable_kitchen_and_food_preparers"),
]

# Urutan impor mengikuti ketergantungan foreign key.
IMPORT_ORDER = [
    "zip_codes", "customers", "product_categories", "products", "sellers",
    "orders", "order_items", "order_payments", "reviews", "order_reviews",
]


def read_csv(folder, name):
    """Baca CSV berdasarkan akhiran nama file; semua kolom sebagai teks."""
    hits = glob.glob(os.path.join(folder, "*" + name))
    if not hits:
        sys.exit(f"File tidak ditemukan di folder: *{name}")
    return pd.read_csv(hits[0], dtype=str, encoding="utf-8-sig",
                       keep_default_na=False, na_values=[""])


def tidy_city(series):
    """Rapikan spasi di tepi dan spasi ganda pada nama kota."""
    return series.str.strip().str.replace(r"\s+", " ", regex=True)


def rows(df, cols):
    """DataFrame -> list of tuple dengan NaN diganti None (menjadi NULL)."""
    d = df[cols].astype(object).where(df[cols].notna(), None)
    return list(d.itertuples(index=False, name=None))


def build_tables(folder):
    cust = read_csv(folder, "olist_customers_dataset.csv")
    orders = read_csv(folder, "olist_orders_dataset.csv")
    items = read_csv(folder, "olist_order_items_dataset.csv")
    pays = read_csv(folder, "olist_order_payments_dataset.csv")
    revs = read_csv(folder, "olist_order_reviews_dataset.csv")
    prods = read_csv(folder, "olist_products_dataset.csv")
    sells = read_csv(folder, "olist_sellers_dataset.csv")
    cats = read_csv(folder, "product_category_name_translation.csv")

    cust["customer_city"] = tidy_city(cust["customer_city"])
    sells["seller_city"] = tidy_city(sells["seller_city"])

    t = {}
    t["zip_codes"] = (cust[["customer_zip_code_prefix", "customer_state"]]
                      .drop_duplicates()
                      .rename(columns={"customer_zip_code_prefix": "zip_code_prefix",
                                       "customer_state": "state"}))
    t["customers"] = cust[["customer_unique_id"]].drop_duplicates()

    extra = pd.DataFrame(EXTRA_CATEGORIES, columns=cats.columns)
    t["product_categories"] = pd.concat([cats, extra], ignore_index=True)

    t["products"] = prods.rename(columns={
        "product_name_lenght": "product_name_length",
        "product_description_lenght": "product_description_length"})
    t["sellers"] = sells

    t["orders"] = orders.merge(cust, on="customer_id", how="left", validate="one_to_one")
    t["order_items"] = items
    t["order_payments"] = pays

    t["reviews"] = (revs.drop_duplicates("review_id")
                    [["review_id", "review_score", "review_comment_title",
                      "review_comment_message", "review_creation_date",
                      "review_answer_timestamp"]])
    t["order_reviews"] = revs[["order_id", "review_id"]].drop_duplicates()
    return t


COLUMNS = {
    "zip_codes": ["zip_code_prefix", "state"],
    "customers": ["customer_unique_id"],
    "product_categories": ["product_category_name", "product_category_name_english"],
    "products": ["product_id", "product_category_name", "product_name_length",
                 "product_description_length", "product_photos_qty",
                 "product_weight_g", "product_length_cm", "product_height_cm",
                 "product_width_cm"],
    "sellers": ["seller_id", "seller_zip_code_prefix", "seller_city", "seller_state"],
    "orders": ["order_id", "customer_id", "customer_unique_id",
               "customer_zip_code_prefix", "customer_city", "order_status",
               "order_purchase_timestamp", "order_approved_at",
               "order_delivered_carrier_date", "order_delivered_customer_date",
               "order_estimated_delivery_date"],
    "order_items": ["order_id", "order_item_id", "product_id", "seller_id",
                    "shipping_limit_date", "price", "freight_value"],
    "order_payments": ["order_id", "payment_sequential", "payment_type",
                       "payment_installments", "payment_value"],
    "reviews": ["review_id", "review_score", "review_comment_title",
                "review_comment_message", "review_creation_date",
                "review_answer_timestamp"],
    "order_reviews": ["order_id", "review_id"],
}


def main():
    ap = argparse.ArgumentParser(description="Impor CSV Olist ke MySQL")
    ap.add_argument("--dir", required=True, help="folder berisi CSV Olist")
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=3306)
    ap.add_argument("--user", required=True)
    ap.add_argument("--password", default="")
    ap.add_argument("--db", default="olist_ecommerce")
    ap.add_argument("--truncate", action="store_true",
                    help="kosongkan tabel terlebih dahulu jika sudah berisi data")
    ap.add_argument("--batch", type=int, default=5000)
    a = ap.parse_args()

    tables = build_tables(a.dir)
    conn = pymysql.connect(host=a.host, port=a.port, user=a.user, password=a.password,
                           database=a.db, charset="utf8mb4", autocommit=False)
    cur = conn.cursor()

    cur.execute("SELECT COUNT(*) FROM orders")
    if cur.fetchone()[0] > 0:
        if not a.truncate:
            sys.exit("Tabel sudah berisi data. Jalankan ulang dengan --truncate.")
        cur.execute("SET FOREIGN_KEY_CHECKS = 0")
        for name in reversed(IMPORT_ORDER):
            cur.execute(f"TRUNCATE TABLE {name}")
        cur.execute("SET FOREIGN_KEY_CHECKS = 1")
        conn.commit()

    try:
        for name in IMPORT_ORDER:
            cols = COLUMNS[name]
            data = rows(tables[name], cols)
            sql = (f"INSERT INTO {name} ({', '.join(cols)}) "
                   f"VALUES ({', '.join(['%s'] * len(cols))})")
            for i in range(0, len(data), a.batch):
                cur.executemany(sql, data[i:i + a.batch])
            conn.commit()
            print(f"{name:20s} {len(data):>8,d} baris diimpor")
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()
    print("Selesai. Lanjutkan dengan 03_validasi.sql")


if __name__ == "__main__":
    main()
