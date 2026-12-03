-- =====================================================================
-- 04_dml_query.sql  |  DML (INSERT, UPDATE, DELETE) dan query SELECT/JOIN
-- Bagian A memakai transaksi lalu ROLLBACK, sehingga data asli tidak berubah.
-- Jalankan bagian per bagian (blok yang dipilih, Ctrl+Shift+Enter).
-- =====================================================================
USE olist_ecommerce;

-- =====================================================================
-- A. DML
-- =====================================================================
START TRANSACTION;

-- A1. INSERT: pelanggan baru, pesanan baru, item, pembayaran, dan ulasan
INSERT INTO customers (customer_unique_id) VALUES ('uji00000000000000000000000000001');

INSERT INTO orders (order_id, customer_id, customer_unique_id, customer_zip_code_prefix,
                    customer_city, order_status, order_purchase_timestamp,
                    order_estimated_delivery_date)
SELECT 'uji00000000000000000000000000002', 'uji00000000000000000000000000003',
       'uji00000000000000000000000000001', z.zip_code_prefix, 'sao paulo', 'created',
       '2026-11-22 10:00:00', '2026-12-05 00:00:00'
FROM zip_codes z WHERE z.state = 'SP' LIMIT 1;

INSERT INTO order_items (order_id, order_item_id, product_id, seller_id,
                         shipping_limit_date, price, freight_value)
SELECT 'uji00000000000000000000000000002', 1, p.product_id, s.seller_id,
       '2026-11-25 10:00:00', 150.00, 20.00
FROM products p, sellers s LIMIT 1;

INSERT INTO order_payments (order_id, payment_sequential, payment_type,
                            payment_installments, payment_value)
VALUES ('uji00000000000000000000000000002', 1, 'credit_card', 2, 170.00);

INSERT INTO reviews (review_id, review_score, review_comment_title, review_comment_message,
                     review_creation_date, review_answer_timestamp)
VALUES ('uji00000000000000000000000000004', 5, NULL, 'Barang sesuai pesanan',
        '2026-11-30 00:00:00', '2026-11-30 12:00:00');
INSERT INTO order_reviews (order_id, review_id)
VALUES ('uji00000000000000000000000000002', 'uji00000000000000000000000000004');

SELECT o.order_id, o.order_status, i.price, p.payment_value, v.review_score
FROM orders o
JOIN order_items i     ON i.order_id = o.order_id
JOIN order_payments p  ON p.order_id = o.order_id
JOIN order_reviews r   ON r.order_id = o.order_id
JOIN reviews v         ON v.review_id = r.review_id
WHERE o.order_id = 'uji00000000000000000000000000002';

-- A2. UPDATE: ubah status pesanan, lalu ubah skor ulasan (cukup 1 baris di reviews)
UPDATE orders SET order_status = 'approved',
                  order_approved_at = '2026-11-22 11:00:00'
WHERE order_id = 'uji00000000000000000000000000002';

UPDATE reviews SET review_score = 4
WHERE review_id = 'uji00000000000000000000000000004';

-- A3. UPDATE pada ulasan yang dipakai beberapa pesanan:
--     satu baris reviews berubah, semua pesanan terkait otomatis ikut (tidak ada anomali update)
SELECT review_id, COUNT(*) AS jumlah_pesanan
FROM order_reviews GROUP BY review_id HAVING COUNT(*) > 1 LIMIT 3;

-- A4. DELETE: menghapus pesanan ikut menghapus item, pembayaran, dan tautan ulasan (CASCADE)
DELETE FROM orders WHERE order_id = 'uji00000000000000000000000000002';

SELECT (SELECT COUNT(*) FROM order_items    WHERE order_id = 'uji00000000000000000000000000002') AS sisa_item,
       (SELECT COUNT(*) FROM order_payments WHERE order_id = 'uji00000000000000000000000000002') AS sisa_pembayaran,
       (SELECT COUNT(*) FROM order_reviews  WHERE order_id = 'uji00000000000000000000000000002') AS sisa_tautan_ulasan;

ROLLBACK;  -- batalkan semua perubahan di atas

-- =====================================================================
-- B. QUERY SELECT / JOIN
-- =====================================================================

-- B1. 10 kategori produk dengan pendapatan tertinggi (JOIN 3 tabel)
SELECT COALESCE(c.product_category_name_english, 'tanpa kategori') AS kategori,
       COUNT(*)                         AS jumlah_item,
       ROUND(SUM(i.price), 2)           AS total_pendapatan
FROM order_items i
JOIN products p                   ON p.product_id = i.product_id
LEFT JOIN product_categories c    ON c.product_category_name = p.product_category_name
GROUP BY kategori
ORDER BY total_pendapatan DESC
LIMIT 10;

-- B2. Jumlah pesanan per negara bagian pelanggan (JOIN orders dan zip_codes)
SELECT z.state, COUNT(*) AS jumlah_pesanan
FROM orders o
JOIN zip_codes z ON z.zip_code_prefix = o.customer_zip_code_prefix
GROUP BY z.state
ORDER BY jumlah_pesanan DESC
LIMIT 10;

-- B3. Distribusi metode pembayaran
SELECT payment_type, COUNT(*) AS jumlah_transaksi,
       ROUND(SUM(payment_value), 2) AS total_nilai,
       ROUND(AVG(payment_installments), 2) AS rata_cicilan
FROM order_payments
GROUP BY payment_type
ORDER BY jumlah_transaksi DESC;

-- B4. 10 penjual dengan pendapatan tertinggi (JOIN order_items dan sellers)
SELECT s.seller_id, s.seller_state, COUNT(DISTINCT i.order_id) AS jumlah_pesanan,
       ROUND(SUM(i.price), 2) AS total_pendapatan
FROM order_items i
JOIN sellers s ON s.seller_id = i.seller_id
GROUP BY s.seller_id, s.seller_state
ORDER BY total_pendapatan DESC
LIMIT 10;

-- B5. Pelanggan yang membeli lebih dari sekali (dasar identitas customer_unique_id)
SELECT jumlah_pesanan, COUNT(*) AS jumlah_pelanggan
FROM (SELECT customer_unique_id, COUNT(*) AS jumlah_pesanan
      FROM orders GROUP BY customer_unique_id) t
GROUP BY jumlah_pesanan
ORDER BY jumlah_pesanan
LIMIT 5;

-- B6. Persentase pesanan terkirim yang terlambat per negara bagian pelanggan
SELECT z.state,
       COUNT(*) AS pesanan_terkirim,
       SUM(o.order_delivered_customer_date > o.order_estimated_delivery_date) AS terlambat,
       ROUND(100 * SUM(o.order_delivered_customer_date > o.order_estimated_delivery_date) / COUNT(*), 2) AS persen_terlambat
FROM orders o
JOIN zip_codes z ON z.zip_code_prefix = o.customer_zip_code_prefix
WHERE o.order_status = 'delivered' AND o.order_delivered_customer_date IS NOT NULL
GROUP BY z.state
ORDER BY pesanan_terkirim DESC
LIMIT 10;

-- B7. Rata-rata skor ulasan per kategori (JOIN melalui tabel penghubung N:M).
--     DISTINCT mencegah satu ulasan terhitung berkali-kali bila pesanan punya banyak item.
SELECT kategori, COUNT(*) AS jumlah_ulasan, ROUND(AVG(review_score), 2) AS rata_skor
FROM (SELECT DISTINCT c.product_category_name_english AS kategori,
             r.order_id, r.review_id, v.review_score
      FROM order_items i
      JOIN products p           ON p.product_id = i.product_id
      JOIN product_categories c ON c.product_category_name = p.product_category_name
      JOIN order_reviews r      ON r.order_id = i.order_id
      JOIN reviews v            ON v.review_id = r.review_id) t
GROUP BY kategori
HAVING jumlah_ulasan >= 500
ORDER BY rata_skor DESC, jumlah_ulasan DESC, kategori
LIMIT 10;

-- B8. Pesanan yang belum punya ulasan (LEFT JOIN + IS NULL)
SELECT o.order_status, COUNT(*) AS pesanan_tanpa_ulasan
FROM orders o
LEFT JOIN order_reviews r ON r.order_id = o.order_id
WHERE r.order_id IS NULL
GROUP BY o.order_status
ORDER BY pesanan_tanpa_ulasan DESC;
