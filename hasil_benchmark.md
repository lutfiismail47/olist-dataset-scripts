# Hasil benchmark indeks

- Waktu: 2026-11-24 18:20:27
- DBMS: 10.4.32-MariaDB
- innodb_buffer_pool_size: 16 MiB
- Python: 3.12.3, OS: Linux-7.0.0-38-generic-x86_64-with-glibc2.39
- Pengukuran per query: 7 (setelah 1 kali pemanasan)

| Query | Deskripsi | Median tanpa indeks (ms) | Median dengan indeks (ms) | Rasio |
| --- | --- | ---: | ---: | ---: |
| Q1 | Jumlah pesanan berstatus canceled | 60.283 | 0.536 | 112.5x |
| Q2 | Jumlah pesanan pada Januari 2018 (rentang tanggal) | 58.407 | 3.485 | 16.8x |
| Q3 | Pesanan milik pelanggan dengan pesanan terbanyak | 59.614 | 0.515 | 115.7x |
| Q4 | Total penjualan produk terlaris | 69.281 | 4.255 | 16.3x |
| Q5 | Jumlah pesanan penjual dengan item terbanyak | 68.683 | 3.403 | 20.2x |
| Q6 | Pesanan yang memakai satu review_id | 48.800 | 0.284 | 171.8x |
| Q7 | Penjual di negara bagian RJ (tabel kecil) | 2.482 | 0.892 | 2.8x |
| Q8 | Nilai item pada pesanan canceled (JOIN) | 69.790 | 6.016 | 11.6x |

## Rencana eksekusi (tabel:type:key:rows)

- Q1 sebelum: orders:ALL:-:98336
- Q1 sesudah: orders:ref:idx_orders_status:625
- Q2 sebelum: orders:ALL:-:98336
- Q2 sesudah: orders:range:idx_orders_purchase:13440
- Q3 sebelum: orders:ALL:-:98336
- Q3 sesudah: orders:ref:idx_orders_customer_unique:17
- Q4 sebelum: order_items:ALL:-:111757
- Q4 sesudah: order_items:ref:idx_items_product:527
- Q5 sebelum: order_items:ALL:-:111757
- Q5 sesudah: order_items:ref:idx_items_seller:2033
- Q6 sebelum: order_reviews:index:PRIMARY:98808
- Q6 sesudah: order_reviews:ref:idx_orev_review:3
- Q7 sebelum: sellers:ALL:-:3095
- Q7 sesudah: sellers:ref:idx_sellers_state:171
- Q8 sebelum: o:ALL:-:98336 | i:ref:PRIMARY:1
- Q8 sesudah: o:ref:idx_orders_status:625 | i:ref:PRIMARY:1

## Waktu pembuatan indeks (ms)

- idx_orders_status: 299
- idx_orders_purchase: 162
- idx_orders_customer_unique: 268
- idx_items_product: 318
- idx_items_seller: 372
- idx_orev_review: 224
- idx_sellers_state: 24
