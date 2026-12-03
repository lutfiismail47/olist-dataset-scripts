-- =====================================================================
-- 06_uji_anomali.sql  |  Uji anomali update, insert, delete: sebelum vs sesudah normalisasi
-- Prasyarat: 05_ukuran_tabel.sql sudah dijalankan (membuat tabel cmp_*).
-- Setiap uji berjalan di dalam transaksi lalu ROLLBACK, jadi data asli tidak berubah.
-- "Denormalisasi" = tabel cmp_*; "Ternormalisasi" = tabel skema final.
-- =====================================================================
USE olist_ecommerce;

-- =====================================================================
-- U1. ANOMALI UPDATE (ulasan): skor ulasan yang dipakai 2 pesanan
-- =====================================================================
START TRANSACTION;

SET @rv = (SELECT review_id FROM order_reviews GROUP BY review_id
           HAVING COUNT(*) > 1 ORDER BY review_id LIMIT 1);
SET @od = (SELECT MIN(order_id) FROM order_reviews WHERE review_id = @rv);

-- Denormalisasi: mengubah skor untuk SATU pesanan saja (kesalahan yang mudah terjadi)
UPDATE cmp_order_reviews_denorm
SET review_score = IF(review_score = 1, 2, 1)
WHERE review_id = @rv AND order_id = @od;

SELECT 'denormalisasi' AS skema, review_id, COUNT(*) AS jumlah_baris,
       COUNT(DISTINCT review_score) AS nilai_skor_berbeda,
       IF(COUNT(DISTINCT review_score) > 1, 'TIDAK KONSISTEN', 'konsisten') AS status
FROM cmp_order_reviews_denorm WHERE review_id = @rv GROUP BY review_id;

-- Ternormalisasi: skor hanya ada di reviews, jadi cukup 1 baris dan semua pesanan ikut
UPDATE reviews SET review_score = IF(review_score = 1, 2, 1) WHERE review_id = @rv;

SELECT 'ternormalisasi' AS skema, v.review_id, COUNT(*) AS jumlah_baris,
       COUNT(DISTINCT v.review_score) AS nilai_skor_berbeda,
       IF(COUNT(DISTINCT v.review_score) > 1, 'TIDAK KONSISTEN', 'konsisten') AS status
FROM order_reviews r JOIN reviews v ON v.review_id = r.review_id
WHERE r.review_id = @rv GROUP BY v.review_id;

ROLLBACK;

-- =====================================================================
-- U2. ANOMALI UPDATE (state): satu zip bisa punya dua state berbeda?
-- =====================================================================
START TRANSACTION;

SET @z2 = (SELECT customer_zip_code_prefix FROM orders
           GROUP BY customer_zip_code_prefix HAVING COUNT(*) >= 2
           ORDER BY customer_zip_code_prefix LIMIT 1);
SET @o2 = (SELECT MIN(order_id) FROM orders WHERE customer_zip_code_prefix = @z2);

SELECT 'denormalisasi (sebelum)' AS keadaan, COUNT(*) AS zip_dengan_state_ganda
FROM (SELECT customer_zip_code_prefix FROM cmp_orders_denorm
      GROUP BY customer_zip_code_prefix HAVING COUNT(DISTINCT customer_state) > 1) t;

UPDATE cmp_orders_denorm SET customer_state = 'XX' WHERE order_id = @o2;

SELECT 'denormalisasi (sesudah update satu baris)' AS keadaan, COUNT(*) AS zip_dengan_state_ganda
FROM (SELECT customer_zip_code_prefix FROM cmp_orders_denorm
      GROUP BY customer_zip_code_prefix HAVING COUNT(DISTINCT customer_state) > 1) t;

-- Ternormalisasi: state hanya ada di zip_codes (1 baris per zip), ketergantungan zip -> state
-- dijamin oleh PK. Pengecekan: setiap zip tepat satu baris.
SELECT 'ternormalisasi' AS keadaan,
       COUNT(*) - COUNT(DISTINCT zip_code_prefix) AS zip_dengan_state_ganda
FROM zip_codes;

ROLLBACK;

-- =====================================================================
-- U3. ANOMALI INSERT: mencatat fakta zip -> state tanpa pesanan
-- =====================================================================
START TRANSACTION;

-- Denormalisasi: fakta ini hanya bisa disimpan lewat baris pesanan. Jumlah kolom wajib
-- (NOT NULL tanpa nilai bawaan) yang harus diisi dengan data pesanan fiktif:
SELECT 'denormalisasi' AS skema, COUNT(*) AS kolom_wajib_diisi
FROM information_schema.COLUMNS
WHERE table_schema = 'olist_ecommerce' AND table_name = 'cmp_orders_denorm'
  AND is_nullable = 'NO' AND column_default IS NULL;

-- Ternormalisasi: cukup 1 baris di zip_codes, tanpa pesanan
INSERT INTO zip_codes (zip_code_prefix, state) VALUES ('99999', 'SP');
SELECT 'ternormalisasi' AS skema, COUNT(*) AS baris_berhasil_dimasukkan
FROM zip_codes WHERE zip_code_prefix = '99999';

ROLLBACK;

-- =====================================================================
-- U4. ANOMALI DELETE: menghapus pesanan terakhir suatu zip
-- =====================================================================
START TRANSACTION;

SET @z4 = (SELECT customer_zip_code_prefix FROM orders
           GROUP BY customer_zip_code_prefix HAVING COUNT(*) = 1
           ORDER BY customer_zip_code_prefix LIMIT 1);
SET @o4 = (SELECT order_id FROM orders WHERE customer_zip_code_prefix = @z4);

SELECT COUNT(*) AS jumlah_zip_dengan_satu_pesanan
FROM (SELECT customer_zip_code_prefix FROM orders
      GROUP BY customer_zip_code_prefix HAVING COUNT(*) = 1) t;

DELETE FROM cmp_orders_denorm WHERE order_id = @o4;
SELECT 'denormalisasi' AS skema,
       COUNT(*) AS fakta_zip_state_tersisa,
       IF(COUNT(*) = 0, 'FAKTA HILANG', 'fakta tetap ada') AS status
FROM cmp_orders_denorm WHERE customer_zip_code_prefix = @z4;

DELETE FROM orders WHERE order_id = @o4;
SELECT 'ternormalisasi' AS skema,
       COUNT(*) AS fakta_zip_state_tersisa,
       IF(COUNT(*) = 0, 'FAKTA HILANG', 'fakta tetap ada') AS status
FROM zip_codes WHERE zip_code_prefix = @z4;

ROLLBACK;

-- =====================================================================
-- Bersihkan tabel pembanding
-- =====================================================================
DROP TABLE IF EXISTS cmp_orders_denorm;
DROP TABLE IF EXISTS cmp_order_reviews_denorm;
DROP TABLE IF EXISTS cmp_orders_n;
DROP TABLE IF EXISTS cmp_zip_codes_n;
DROP TABLE IF EXISTS cmp_reviews_n;
DROP TABLE IF EXISTS cmp_order_reviews_n;
