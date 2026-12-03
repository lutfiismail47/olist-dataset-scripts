-- =====================================================================
-- 03_validasi.sql  |  Validasi hasil impor dan integritas referensial
-- Jalankan setelah 02_import_olist.py selesai.
-- Kolom "status" harus bernilai OK pada semua baris.
-- =====================================================================
USE olist_ecommerce;

-- ---------------------------------------------------------------------
-- V1. Jumlah baris tiap tabel dibandingkan dengan hasil audit (Tahap 1-3)
-- ---------------------------------------------------------------------
SELECT t.nama_tabel, t.jumlah_baris, t.jumlah_diharapkan,
       IF(t.jumlah_baris = t.jumlah_diharapkan, 'OK', 'SALAH') AS status
FROM (
    SELECT 'zip_codes'          AS nama_tabel, COUNT(*) AS jumlah_baris, 14994  AS jumlah_diharapkan FROM zip_codes
    UNION ALL SELECT 'customers',          COUNT(*), 96096  FROM customers
    UNION ALL SELECT 'product_categories', COUNT(*), 73     FROM product_categories
    UNION ALL SELECT 'products',           COUNT(*), 32951  FROM products
    UNION ALL SELECT 'sellers',            COUNT(*), 3095   FROM sellers
    UNION ALL SELECT 'orders',             COUNT(*), 99441  FROM orders
    UNION ALL SELECT 'order_items',        COUNT(*), 112650 FROM order_items
    UNION ALL SELECT 'order_payments',     COUNT(*), 103886 FROM order_payments
    UNION ALL SELECT 'reviews',            COUNT(*), 98410  FROM reviews
    UNION ALL SELECT 'order_reviews',      COUNT(*), 99224  FROM order_reviews
) AS t;

-- ---------------------------------------------------------------------
-- V2. Orphan foreign key (baris anak tanpa induk); semua harus 0
-- ---------------------------------------------------------------------
SELECT 'orders.customer_unique_id -> customers' AS relasi, COUNT(*) AS orphan,
       IF(COUNT(*) = 0, 'OK', 'SALAH') AS status
FROM orders o LEFT JOIN customers c ON c.customer_unique_id = o.customer_unique_id
WHERE c.customer_unique_id IS NULL
UNION ALL
SELECT 'orders.customer_zip_code_prefix -> zip_codes', COUNT(*), IF(COUNT(*) = 0, 'OK', 'SALAH')
FROM orders o LEFT JOIN zip_codes z ON z.zip_code_prefix = o.customer_zip_code_prefix
WHERE z.zip_code_prefix IS NULL
UNION ALL
SELECT 'order_items.order_id -> orders', COUNT(*), IF(COUNT(*) = 0, 'OK', 'SALAH')
FROM order_items i LEFT JOIN orders o ON o.order_id = i.order_id
WHERE o.order_id IS NULL
UNION ALL
SELECT 'order_items.product_id -> products', COUNT(*), IF(COUNT(*) = 0, 'OK', 'SALAH')
FROM order_items i LEFT JOIN products p ON p.product_id = i.product_id
WHERE p.product_id IS NULL
UNION ALL
SELECT 'order_items.seller_id -> sellers', COUNT(*), IF(COUNT(*) = 0, 'OK', 'SALAH')
FROM order_items i LEFT JOIN sellers s ON s.seller_id = i.seller_id
WHERE s.seller_id IS NULL
UNION ALL
SELECT 'order_payments.order_id -> orders', COUNT(*), IF(COUNT(*) = 0, 'OK', 'SALAH')
FROM order_payments p LEFT JOIN orders o ON o.order_id = p.order_id
WHERE o.order_id IS NULL
UNION ALL
SELECT 'order_reviews.order_id -> orders', COUNT(*), IF(COUNT(*) = 0, 'OK', 'SALAH')
FROM order_reviews r LEFT JOIN orders o ON o.order_id = r.order_id
WHERE o.order_id IS NULL
UNION ALL
SELECT 'order_reviews.review_id -> reviews', COUNT(*), IF(COUNT(*) = 0, 'OK', 'SALAH')
FROM order_reviews r LEFT JOIN reviews v ON v.review_id = r.review_id
WHERE v.review_id IS NULL
UNION ALL
SELECT 'products.product_category_name -> product_categories', COUNT(*), IF(COUNT(*) = 0, 'OK', 'SALAH')
FROM products p LEFT JOIN product_categories c ON c.product_category_name = p.product_category_name
WHERE p.product_category_name IS NOT NULL AND c.product_category_name IS NULL;

-- ---------------------------------------------------------------------
-- V3. Jumlah foreign key dan primary key yang terdaftar di skema
--     (diharapkan 9 foreign key dan 10 primary key)
-- ---------------------------------------------------------------------
SELECT 'foreign key' AS jenis, COUNT(*) AS jumlah, 9 AS diharapkan,
       IF(COUNT(*) = 9, 'OK', 'SALAH') AS status
FROM information_schema.TABLE_CONSTRAINTS
WHERE TABLE_SCHEMA = 'olist_ecommerce' AND CONSTRAINT_TYPE = 'FOREIGN KEY'
UNION ALL
SELECT 'primary key', COUNT(*), 10, IF(COUNT(*) = 10, 'OK', 'SALAH')
FROM information_schema.TABLE_CONSTRAINTS
WHERE TABLE_SCHEMA = 'olist_ecommerce' AND CONSTRAINT_TYPE = 'PRIMARY KEY';

-- ---------------------------------------------------------------------
-- V4. Kecocokan dengan temuan audit Tahap 1 (nilai harus sama persis)
-- ---------------------------------------------------------------------
SELECT 'pesanan tanpa item (audit: 775)' AS pemeriksaan, COUNT(*) AS hasil,
       IF(COUNT(*) = 775, 'OK', 'SALAH') AS status
FROM orders o WHERE NOT EXISTS (SELECT 1 FROM order_items i WHERE i.order_id = o.order_id)
UNION ALL
SELECT 'pesanan tanpa pembayaran (audit: 1)', COUNT(*), IF(COUNT(*) = 1, 'OK', 'SALAH')
FROM orders o WHERE NOT EXISTS (SELECT 1 FROM order_payments p WHERE p.order_id = o.order_id)
UNION ALL
SELECT 'pesanan tanpa ulasan (audit: 768)', COUNT(*), IF(COUNT(*) = 768, 'OK', 'SALAH')
FROM orders o WHERE NOT EXISTS (SELECT 1 FROM order_reviews r WHERE r.order_id = o.order_id)
UNION ALL
SELECT 'produk tanpa kategori (audit: 610)', COUNT(*), IF(COUNT(*) = 610, 'OK', 'SALAH')
FROM products WHERE product_category_name IS NULL
UNION ALL
SELECT 'review_id dipakai >1 pesanan (audit: 789)', COUNT(*), IF(COUNT(*) = 789, 'OK', 'SALAH')
FROM (SELECT review_id FROM order_reviews GROUP BY review_id HAVING COUNT(*) > 1) AS x
UNION ALL
SELECT 'pesanan delivered tanpa tgl terima (audit: 8)', COUNT(*), IF(COUNT(*) = 8, 'OK', 'SALAH')
FROM orders WHERE order_status = 'delivered' AND order_delivered_customer_date IS NULL;

-- ---------------------------------------------------------------------
-- V5. Uji constraint: setiap perintah di bawah HARUS GAGAL dengan error.
--     Jalankan satu per satu (blok dikomentari agar skrip tidak berhenti).
--     Salin tanda -- dihapus lalu eksekusi, catat pesan error untuk laporan.
-- ---------------------------------------------------------------------
-- (a) PK ganda            : INSERT INTO customers SELECT customer_unique_id FROM customers LIMIT 1;
--                           -> Error 1062 Duplicate entry
-- (b) FK tidak valid      : INSERT INTO order_items VALUES ('x', 1, 'x', 'x', NOW(), 10, 1);
--                           -> Error 1452 Cannot add or update a child row
-- (c) CHECK skor ulasan   : INSERT INTO reviews VALUES ('uji', 9, NULL, NULL, NOW(), NOW());
--                           -> Error 3819 (MySQL 8) / 4025 (MariaDB) CHECK constraint failed
-- (d) hapus induk dipakai : DELETE FROM sellers LIMIT 1;
--                           -> Error 1451 Cannot delete or update a parent row
-- (e) kategori tidak ada  : INSERT INTO products (product_id, product_category_name) VALUES ('uji', 'kategori_tidak_ada');
--                           -> Error 1452 Cannot add or update a child row
