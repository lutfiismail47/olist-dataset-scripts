-- =====================================================================
-- 05_ukuran_tabel.sql  |  Perbandingan ukuran penyimpanan sebelum dan sesudah normalisasi
--
-- Semua tabel pembanding dibangun dengan cara yang sama (CREATE ... LIKE lalu INSERT ... SELECT),
-- agar ukuran tidak dipengaruhi cara impor bertahap pada tabel asli:
--   Denormalisasi : cmp_orders_denorm        = orders + kolom customer_state
--                   cmp_order_reviews_denorm = order_reviews + atribut ulasan (satu baris per pesanan-ulasan)
--   Ternormalisasi: cmp_orders_n + cmp_zip_codes_n   dan   cmp_order_reviews_n + cmp_reviews_n
-- Seluruhnya InnoDB dengan PK dan indeks sekunder yang setara.
-- Tabel cmp_* dihapus di akhir 06_uji_anomali.sql.
-- =====================================================================
USE olist_ecommerce;

DROP TABLE IF EXISTS cmp_orders_denorm;
DROP TABLE IF EXISTS cmp_order_reviews_denorm;
DROP TABLE IF EXISTS cmp_orders_n;
DROP TABLE IF EXISTS cmp_zip_codes_n;
DROP TABLE IF EXISTS cmp_reviews_n;
DROP TABLE IF EXISTS cmp_order_reviews_n;

-- LIKE menyalin kolom, PK, dan indeks (foreign key tidak ikut disalin)
CREATE TABLE cmp_orders_denorm LIKE orders;
ALTER TABLE cmp_orders_denorm ADD COLUMN customer_state CHAR(2) NOT NULL;

INSERT INTO cmp_orders_denorm
SELECT o.*, z.state
FROM orders o
JOIN zip_codes z ON z.zip_code_prefix = o.customer_zip_code_prefix
ORDER BY o.order_id;

CREATE TABLE cmp_order_reviews_denorm (
    order_id                CHAR(32)         NOT NULL,
    review_id               CHAR(32)         NOT NULL,
    review_score            TINYINT UNSIGNED NOT NULL,
    review_comment_title    VARCHAR(50)      NULL,
    review_comment_message  TEXT             NULL,
    review_creation_date    DATETIME         NOT NULL,
    review_answer_timestamp DATETIME         NOT NULL,
    PRIMARY KEY (order_id, review_id),
    KEY idx_cmp_review (review_id)
) ENGINE = InnoDB;

INSERT INTO cmp_order_reviews_denorm
SELECT r.order_id, r.review_id, v.review_score, v.review_comment_title,
       v.review_comment_message, v.review_creation_date, v.review_answer_timestamp
FROM order_reviews r
JOIN reviews v ON v.review_id = r.review_id
ORDER BY r.order_id, r.review_id;

-- Salinan ternormalisasi, dibangun dengan cara yang sama
CREATE TABLE cmp_orders_n LIKE orders;
INSERT INTO cmp_orders_n SELECT * FROM orders ORDER BY order_id;
CREATE TABLE cmp_zip_codes_n LIKE zip_codes;
INSERT INTO cmp_zip_codes_n SELECT * FROM zip_codes ORDER BY zip_code_prefix;
CREATE TABLE cmp_reviews_n LIKE reviews;
INSERT INTO cmp_reviews_n SELECT * FROM reviews ORDER BY review_id;
CREATE TABLE cmp_order_reviews_n LIKE order_reviews;
INSERT INTO cmp_order_reviews_n SELECT * FROM order_reviews ORDER BY order_id, review_id;

-- Susun ulang semua tabel pembanding (rebuild terurut) agar ukuran tidak dipengaruhi
-- urutan penyisipan data, lalu perbarui statistik. Pesan "Table does not support optimize,
-- doing recreate + analyze instead" pada InnoDB adalah normal.
OPTIMIZE TABLE cmp_orders_denorm, cmp_orders_n, cmp_zip_codes_n,
               cmp_order_reviews_denorm, cmp_order_reviews_n, cmp_reviews_n;

-- ---------------------------------------------------------------------
-- Ukuran per tabel (MiB)
-- ---------------------------------------------------------------------
SELECT table_name AS tabel,
       table_rows AS perkiraan_baris,
       ROUND(data_length  / 1024 / 1024, 2) AS data_mib,
       ROUND(index_length / 1024 / 1024, 2) AS indeks_mib,
       ROUND((data_length + index_length) / 1024 / 1024, 2) AS total_mib
FROM information_schema.TABLES
WHERE table_schema = 'olist_ecommerce'
  AND table_name IN ('cmp_orders_denorm', 'cmp_orders_n', 'cmp_zip_codes_n',
                     'cmp_order_reviews_denorm', 'cmp_order_reviews_n', 'cmp_reviews_n')
ORDER BY FIELD(table_name, 'cmp_orders_denorm', 'cmp_orders_n', 'cmp_zip_codes_n',
               'cmp_order_reviews_denorm', 'cmp_order_reviews_n', 'cmp_reviews_n');

-- ---------------------------------------------------------------------
-- Ringkasan perbandingan (MiB). selisih positif = versi ternormalisasi lebih kecil
-- ---------------------------------------------------------------------
SELECT 'state pelanggan (orders + zip_codes)' AS perbandingan,
       ROUND(d.total, 2) AS denormalisasi_mib,
       ROUND(n.total, 2) AS ternormalisasi_mib,
       ROUND(d.total - n.total, 2) AS selisih_mib,
       ROUND(100 * (d.total - n.total) / d.total, 1) AS selisih_persen
FROM (SELECT SUM(data_length + index_length) / 1048576 AS total
      FROM information_schema.TABLES
      WHERE table_schema = 'olist_ecommerce' AND table_name = 'cmp_orders_denorm') d,
     (SELECT SUM(data_length + index_length) / 1048576 AS total
      FROM information_schema.TABLES
      WHERE table_schema = 'olist_ecommerce' AND table_name IN ('cmp_orders_n', 'cmp_zip_codes_n')) n
UNION ALL
SELECT 'ulasan (order_reviews + reviews)',
       ROUND(d.total, 2), ROUND(n.total, 2), ROUND(d.total - n.total, 2),
       ROUND(100 * (d.total - n.total) / d.total, 1)
FROM (SELECT SUM(data_length + index_length) / 1048576 AS total
      FROM information_schema.TABLES
      WHERE table_schema = 'olist_ecommerce' AND table_name = 'cmp_order_reviews_denorm') d,
     (SELECT SUM(data_length + index_length) / 1048576 AS total
      FROM information_schema.TABLES
      WHERE table_schema = 'olist_ecommerce' AND table_name IN ('cmp_order_reviews_n', 'cmp_reviews_n')) n;
