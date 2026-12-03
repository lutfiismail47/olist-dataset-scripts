"""
07_benchmark_indeks.py  |  Benchmark waktu query sebelum dan sesudah indeks sekunder

Skrip bekerja di database terpisah bernama olist_bench (salinan tabel dari olist_ecommerce),
jadi database utama tidak berubah. olist_bench dihapus di akhir kecuali memakai --keep.

Alur:
  1. Salin orders, order_items, order_reviews, sellers ke olist_bench TANPA indeks sekunder
     (hanya primary key dan unique key bawaan).
  2. Ukur 8 query: 1 kali pemanasan + N kali pengukuran, catat median/min/maks (ms) dan EXPLAIN.
  3. Buat indeks sekunder (waktu pembuatan dicatat), jalankan ANALYZE, ukur ulang query yang sama.
  4. Simpan hasil ke hasil_benchmark.csv dan hasil_benchmark.md.

Prasyarat: 01_ddl.sql dan 02_import_olist.py sudah dijalankan.
Contoh:
    python3 07_benchmark_indeks.py --user root --password ""
    python3 07_benchmark_indeks.py --user root --password "" --runs 11
Saran: tutup aplikasi berat lain dan colok charger saat mengukur; jalankan dua kali dan
bandingkan agar terlihat variasi antar-proses.
"""
import argparse
import csv
import datetime
import platform
import statistics
import sys
import time

import pymysql

SRC = "olist_ecommerce"
DST = "olist_bench"

# Indeks sekunder yang diuji: (tabel, nama indeks, kolom)
INDEXES = [
    ("orders", "idx_orders_status", "order_status"),
    ("orders", "idx_orders_purchase", "order_purchase_timestamp"),
    ("orders", "idx_orders_customer_unique", "customer_unique_id"),
    ("order_items", "idx_items_product", "product_id"),
    ("order_items", "idx_items_seller", "seller_id"),
    ("order_reviews", "idx_orev_review", "review_id"),
    ("sellers", "idx_sellers_state", "seller_state"),
]
# Indeks bawaan hasil CREATE ... LIKE yang harus dibuang agar kondisi awal tanpa indeks sekunder
DROP_BEFORE = [
    ("orders", "idx_orders_customer_unique"), ("orders", "idx_orders_zip"),
    ("orders", "idx_orders_status"), ("orders", "idx_orders_purchase"),
    ("order_items", "idx_items_product"), ("order_items", "idx_items_seller"),
    ("order_reviews", "idx_orev_review"), ("sellers", "idx_sellers_state"),
]
COPY_ORDER = [("sellers", "seller_id"), ("orders", "order_id"),
              ("order_items", "order_id, order_item_id"),
              ("order_reviews", "order_id, review_id")]


def build_queries(cur):
    """Daftar query; parameter dipilih dari data (nilai paling sering muncul)."""
    def one(sql):
        cur.execute(sql)
        return cur.fetchone()[0]
    cust = one("SELECT customer_unique_id FROM orders GROUP BY customer_unique_id "
               "ORDER BY COUNT(*) DESC, customer_unique_id LIMIT 1")
    prod = one("SELECT product_id FROM order_items GROUP BY product_id "
               "ORDER BY COUNT(*) DESC, product_id LIMIT 1")
    sell = one("SELECT seller_id FROM order_items GROUP BY seller_id "
               "ORDER BY COUNT(*) DESC, seller_id LIMIT 1")
    rev = one("SELECT review_id FROM order_reviews GROUP BY review_id "
              "ORDER BY COUNT(*) DESC, review_id LIMIT 1")
    return [
        ("Q1", "Jumlah pesanan berstatus canceled",
         "SELECT COUNT(*) FROM orders WHERE order_status = 'canceled'", ()),
        ("Q2", "Jumlah pesanan pada Januari 2018 (rentang tanggal)",
         "SELECT COUNT(*) FROM orders WHERE order_purchase_timestamp >= '2018-01-01' "
         "AND order_purchase_timestamp < '2018-02-01'", ()),
        ("Q3", "Pesanan milik pelanggan dengan pesanan terbanyak",
         "SELECT order_id, order_status FROM orders WHERE customer_unique_id = %s", (cust,)),
        ("Q4", "Total penjualan produk terlaris",
         "SELECT COUNT(*), SUM(price) FROM order_items WHERE product_id = %s", (prod,)),
        ("Q5", "Jumlah pesanan penjual dengan item terbanyak",
         "SELECT COUNT(DISTINCT order_id) FROM order_items WHERE seller_id = %s", (sell,)),
        ("Q6", "Pesanan yang memakai satu review_id",
         "SELECT order_id FROM order_reviews WHERE review_id = %s", (rev,)),
        ("Q7", "Penjual di negara bagian RJ (tabel kecil)",
         "SELECT seller_id FROM sellers WHERE seller_state = 'RJ'", ()),
        ("Q8", "Nilai item pada pesanan canceled (JOIN)",
         "SELECT COUNT(*), SUM(i.price) FROM order_items i "
         "JOIN orders o ON o.order_id = i.order_id WHERE o.order_status = 'canceled'", ()),
    ]


def explain(cur, sql, params):
    cur.execute("EXPLAIN " + sql, params)
    parts = []
    for r in cur.fetchall():
        # kolom EXPLAIN: id, select_type, table, [partitions], type, possible_keys, key, key_len, ref, rows, ...
        cols = [d[0].lower() for d in cur.description]
        row = dict(zip(cols, r))
        parts.append(f"{row['table']}:{row['type']}:{row['key'] or '-'}:{row['rows']}")
    return " | ".join(parts)


def measure(cur, queries, runs):
    out = {}
    for qid, _, sql, params in queries:
        cur.execute(sql, params)
        cur.fetchall()                       # pemanasan, tidak dihitung
        times = []
        for _ in range(runs):
            t0 = time.perf_counter()
            cur.execute(sql, params)
            cur.fetchall()
            times.append((time.perf_counter() - t0) * 1000)
        out[qid] = (statistics.median(times), min(times), max(times),
                    explain(cur, sql, params))
    return out


def main():
    ap = argparse.ArgumentParser(description="Benchmark indeks Olist")
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=3306)
    ap.add_argument("--user", required=True)
    ap.add_argument("--password", default="")
    ap.add_argument("--runs", type=int, default=7, help="jumlah pengukuran per query")
    ap.add_argument("--keep", action="store_true", help="jangan hapus olist_bench")
    a = ap.parse_args()

    conn = pymysql.connect(host=a.host, port=a.port, user=a.user, password=a.password,
                           charset="utf8mb4", autocommit=True)
    cur = conn.cursor()
    cur.execute("SELECT VERSION(), @@innodb_buffer_pool_size")
    version, bp = cur.fetchone()
    cur.execute(f"SELECT COUNT(*) FROM {SRC}.orders")
    if cur.fetchone()[0] == 0:
        sys.exit("olist_ecommerce kosong. Jalankan 02_import_olist.py terlebih dahulu.")

    print(f"DBMS {version}, innodb_buffer_pool_size = {int(bp) / 1048576:.0f} MiB")
    cur.execute(f"DROP DATABASE IF EXISTS {DST}")
    cur.execute(f"CREATE DATABASE {DST} CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci")
    cur.execute(f"USE {DST}")

    print("Menyalin tabel ke olist_bench ...")
    for t, order_by in COPY_ORDER:
        cur.execute(f"CREATE TABLE {t} LIKE {SRC}.{t}")
        for tbl, idx in DROP_BEFORE:
            if tbl == t:
                cur.execute(f"ALTER TABLE {t} DROP INDEX {idx}")
        cur.execute(f"INSERT INTO {t} SELECT * FROM {SRC}.{t} ORDER BY {order_by}")
    for t, _ in COPY_ORDER:
        cur.execute(f"ANALYZE TABLE {t}")
        cur.fetchall()

    queries = build_queries(cur)
    print(f"Mengukur {len(queries)} query tanpa indeks sekunder ({a.runs} kali) ...")
    before = measure(cur, queries, a.runs)

    build_ms = {}
    print("Membuat indeks sekunder ...")
    for t, name, col in INDEXES:
        t0 = time.perf_counter()
        cur.execute(f"ALTER TABLE {t} ADD INDEX {name} ({col})")
        build_ms[name] = (time.perf_counter() - t0) * 1000
    for t, _ in COPY_ORDER:
        cur.execute(f"ANALYZE TABLE {t}")
        cur.fetchall()

    print(f"Mengukur ulang query dengan indeks ({a.runs} kali) ...")
    after = measure(cur, queries, a.runs)

    stamp = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    meta = [f"Waktu: {stamp}", f"DBMS: {version}",
            f"innodb_buffer_pool_size: {int(bp) / 1048576:.0f} MiB",
            f"Python: {platform.python_version()}, OS: {platform.platform()}",
            f"Pengukuran per query: {a.runs} (setelah 1 kali pemanasan)"]

    with open("hasil_benchmark.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["query", "deskripsi", "median_sebelum_ms", "min_sebelum_ms",
                    "maks_sebelum_ms", "median_sesudah_ms", "min_sesudah_ms",
                    "maks_sesudah_ms", "rasio_sebelum_per_sesudah",
                    "explain_sebelum", "explain_sesudah"])
        for qid, desc, _, _ in queries:
            b, s = before[qid], after[qid]
            ratio = b[0] / s[0] if s[0] > 0 else float("inf")
            w.writerow([qid, desc, f"{b[0]:.3f}", f"{b[1]:.3f}", f"{b[2]:.3f}",
                        f"{s[0]:.3f}", f"{s[1]:.3f}", f"{s[2]:.3f}", f"{ratio:.2f}",
                        b[3], s[3]])

    lines = ["# Hasil benchmark indeks", ""] + [f"- {m}" for m in meta] + [""]
    lines += ["| Query | Deskripsi | Median tanpa indeks (ms) | Median dengan indeks (ms) | Rasio |",
              "| --- | --- | ---: | ---: | ---: |"]
    for qid, desc, _, _ in queries:
        b, s = before[qid], after[qid]
        ratio = b[0] / s[0] if s[0] > 0 else float("inf")
        lines.append(f"| {qid} | {desc} | {b[0]:.3f} | {s[0]:.3f} | {ratio:.1f}x |")
    lines += ["", "## Rencana eksekusi (tabel:type:key:rows)", ""]
    for qid, _, _, _ in queries:
        lines.append(f"- {qid} sebelum: {before[qid][3]}")
        lines.append(f"- {qid} sesudah: {after[qid][3]}")
    lines += ["", "## Waktu pembuatan indeks (ms)", ""]
    for name, ms in build_ms.items():
        lines.append(f"- {name}: {ms:.0f}")
    with open("hasil_benchmark.md", "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")

    print("\n".join(lines))
    if not a.keep:
        cur.execute(f"DROP DATABASE {DST}")
    conn.close()
    print("\nSelesai. Kirim isi hasil_benchmark.md (dan hasil_benchmark.csv) ke Claude.")


if __name__ == "__main__":
    main()
