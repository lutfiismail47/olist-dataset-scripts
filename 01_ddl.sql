-- =====================================================================
-- 01_ddl.sql  |  Olist E-Commerce  |  Basis Data Relasional (10 tabel, 3NF*)
-- DBMS        : MySQL 8.0+ (juga berjalan di MariaDB 10.5+)
-- Cara pakai  : jalankan seluruh file ini di MySQL Workbench (Ctrl+Shift+Enter)
-- Catatan     : *order_items memenuhi 2NF; dua dependensi non-kunci di tabel itu
--               didokumentasikan sebagai keterbatasan (lihat laporan Tahap 3).
-- =====================================================================

DROP DATABASE IF EXISTS olist_ecommerce;
CREATE DATABASE olist_ecommerce
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;
USE olist_ecommerce;

-- ---------------------------------------------------------------------
-- 1. zip_codes : hasil dekomposisi 3NF (zip_code_prefix -> state)
--    Kode zip memakai CHAR(5) agar angka 0 di depan tidak hilang.
-- ---------------------------------------------------------------------
CREATE TABLE zip_codes (
    zip_code_prefix CHAR(5)  NOT NULL,
    state           CHAR(2)  NOT NULL,
    PRIMARY KEY (zip_code_prefix)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- 2. customers : identitas pelanggan lintas pesanan
-- ---------------------------------------------------------------------
CREATE TABLE customers (
    customer_unique_id CHAR(32) NOT NULL,
    PRIMARY KEY (customer_unique_id)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- 3. product_categories
-- ---------------------------------------------------------------------
CREATE TABLE product_categories (
    product_category_name         VARCHAR(50) NOT NULL,
    product_category_name_english VARCHAR(50) NOT NULL,
    PRIMARY KEY (product_category_name),
    UNIQUE KEY uq_category_english (product_category_name_english)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- 4. products (kategori boleh NULL: 610 produk di data sumber)
-- ---------------------------------------------------------------------
CREATE TABLE products (
    product_id                 CHAR(32)          NOT NULL,
    product_category_name      VARCHAR(50)       NULL,
    product_name_length        SMALLINT UNSIGNED NULL,
    product_description_length SMALLINT UNSIGNED NULL,
    product_photos_qty         TINYINT UNSIGNED  NULL,
    product_weight_g           INT UNSIGNED      NULL,
    product_length_cm          SMALLINT UNSIGNED NULL,
    product_height_cm          SMALLINT UNSIGNED NULL,
    product_width_cm           SMALLINT UNSIGNED NULL,
    PRIMARY KEY (product_id),
    CONSTRAINT fk_products_category
        FOREIGN KEY (product_category_name)
        REFERENCES product_categories (product_category_name)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- 5. sellers (zip tidak dihubungkan ke zip_codes: 91 penjual punya zip
--    yang tidak ada pada data pelanggan, dan state penjual tidak konsisten)
-- ---------------------------------------------------------------------
CREATE TABLE sellers (
    seller_id              CHAR(32)    NOT NULL,
    seller_zip_code_prefix CHAR(5)     NOT NULL,
    seller_city            VARCHAR(40) NOT NULL,
    seller_state           CHAR(2)     NOT NULL,
    PRIMARY KEY (seller_id),
    KEY idx_sellers_state (seller_state)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- 6. orders : lokasi pelanggan disimpan per pesanan
--    customer_id (sumber) unik per pesanan -> kunci alternatif
-- ---------------------------------------------------------------------
CREATE TABLE orders (
    order_id                      CHAR(32)    NOT NULL,
    customer_id                   CHAR(32)    NOT NULL,
    customer_unique_id            CHAR(32)    NOT NULL,
    customer_zip_code_prefix      CHAR(5)     NOT NULL,
    customer_city                 VARCHAR(40) NOT NULL,
    order_status                  VARCHAR(20) NOT NULL,
    order_purchase_timestamp      DATETIME    NOT NULL,
    order_approved_at             DATETIME    NULL,
    order_delivered_carrier_date  DATETIME    NULL,
    order_delivered_customer_date DATETIME    NULL,
    order_estimated_delivery_date DATETIME    NOT NULL,
    PRIMARY KEY (order_id),
    UNIQUE KEY uq_orders_customer_id (customer_id),
    KEY idx_orders_customer_unique (customer_unique_id),
    KEY idx_orders_zip (customer_zip_code_prefix),
    KEY idx_orders_status (order_status),
    KEY idx_orders_purchase (order_purchase_timestamp),
    CONSTRAINT fk_orders_customer
        FOREIGN KEY (customer_unique_id)
        REFERENCES customers (customer_unique_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_orders_zip
        FOREIGN KEY (customer_zip_code_prefix)
        REFERENCES zip_codes (zip_code_prefix)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- 7. order_items : entitas lemah (PK komposit)
-- ---------------------------------------------------------------------
CREATE TABLE order_items (
    order_id            CHAR(32)         NOT NULL,
    order_item_id       TINYINT UNSIGNED NOT NULL,
    product_id          CHAR(32)         NOT NULL,
    seller_id           CHAR(32)         NOT NULL,
    shipping_limit_date DATETIME         NOT NULL,
    price               DECIMAL(10,2)    NOT NULL,
    freight_value       DECIMAL(10,2)    NOT NULL,
    PRIMARY KEY (order_id, order_item_id),
    KEY idx_items_product (product_id),
    KEY idx_items_seller (seller_id),
    CONSTRAINT fk_items_order
        FOREIGN KEY (order_id) REFERENCES orders (order_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_items_product
        FOREIGN KEY (product_id) REFERENCES products (product_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_items_seller
        FOREIGN KEY (seller_id) REFERENCES sellers (seller_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_items_price   CHECK (price >= 0),
    CONSTRAINT ck_items_freight CHECK (freight_value >= 0)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- 8. order_payments : entitas lemah (PK komposit)
-- ---------------------------------------------------------------------
CREATE TABLE order_payments (
    order_id             CHAR(32)         NOT NULL,
    payment_sequential   TINYINT UNSIGNED NOT NULL,
    payment_type         VARCHAR(20)      NOT NULL,
    payment_installments TINYINT UNSIGNED NOT NULL,
    payment_value        DECIMAL(10,2)    NOT NULL,
    PRIMARY KEY (order_id, payment_sequential),
    CONSTRAINT fk_payments_order
        FOREIGN KEY (order_id) REFERENCES orders (order_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT ck_payments_value CHECK (payment_value >= 0)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- 9. reviews : hasil dekomposisi 2NF (review_id -> atribut ulasan)
-- ---------------------------------------------------------------------
CREATE TABLE reviews (
    review_id               CHAR(32)         NOT NULL,
    review_score            TINYINT UNSIGNED NOT NULL,
    review_comment_title    VARCHAR(50)      NULL,
    review_comment_message  TEXT             NULL,
    review_creation_date    DATETIME         NOT NULL,
    review_answer_timestamp DATETIME         NOT NULL,
    PRIMARY KEY (review_id),
    CONSTRAINT ck_reviews_score CHECK (review_score BETWEEN 1 AND 5)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- 10. order_reviews : tabel penghubung N:M antara orders dan reviews
-- ---------------------------------------------------------------------
CREATE TABLE order_reviews (
    order_id  CHAR(32) NOT NULL,
    review_id CHAR(32) NOT NULL,
    PRIMARY KEY (order_id, review_id),
    KEY idx_orev_review (review_id),
    CONSTRAINT fk_orev_order
        FOREIGN KEY (order_id) REFERENCES orders (order_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_orev_review
        FOREIGN KEY (review_id) REFERENCES reviews (review_id)
        ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE = InnoDB;

-- Cek hasil: harus tampil 10 tabel
SHOW TABLES;
