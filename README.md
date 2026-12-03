This repository contains a collection of SQL and Python scripts for building and analyzing a relational database based on the Brazilian Olist e-commerce dataset. It covers database normalization, CSV data import, integrity validation, SQL queries, anomaly testing, and index performance benchmarking.

## Features

- Create a 10-table MySQL/MariaDB database
- Import and clean Olist CSV files with Pandas
- Apply primary keys, foreign keys, unique constraints, and check constraints
- Validate imported row counts and referential integrity
- Demonstrate INSERT, UPDATE, and DELETE operations
- Run analytical SQL queries using joins and aggregations
- Compare normalized and denormalized table storage
- Test update, insert, and delete anomalies
- Benchmark eight queries with and without secondary indexes
- Save benchmark measurements as CSV and Markdown

## Technology

- **Python:** 3.12+
- **Database:** MySQL 8.0+ or MariaDB 10.5+
- **Python packages:** Pandas, PyMySQL
- **Storage engine:** InnoDB
- **Source data:** Brazilian Olist e-commerce dataset

## Repository Structure

| File | Description |
|---|---|
| `01_ddl.sql` | Creates the `olist_ecommerce` database and 10 relational tables |
| `02_import_olist.py` | Cleans and imports the Olist CSV files |
| `03_validasi.sql` | Validates row counts, foreign keys, constraints, and audit totals |
| `04_dml_query.sql` | Demonstrates DML operations and analytical queries |
| `05_ukuran_tabel.sql` | Compares normalized and denormalized storage sizes |
| `06_uji_anomali.sql` | Tests database anomalies under denormalized and normalized schemas |
| `07_benchmark_indeks.py` | Benchmarks queries with and without secondary indexes |
| `hasil_validasi.txt` | Recorded validation results |
| `hasil_query.txt` | Recorded query results |
| `hasil_ukuran.txt` | Recorded table-size comparisons |
| `hasil_anomali.txt` | Recorded anomaly-test results |
| `hasil_benchmark.csv` | Raw benchmark measurements |
| `hasil_benchmark.md` | Formatted benchmark report |

## Database Schema

The `olist_ecommerce` database contains the following tables:

- `zip_codes`
- `customers`
- `product_categories`
- `products`
- `sellers`
- `orders`
- `order_items`
- `order_payments`
- `reviews`
- `order_reviews`

The schema separates reusable entities and introduces a separate `order_reviews` table to represent the relationship between orders and reviews.

## Dataset

The importer expects an eight-file Olist CSV dataset. Its supported filenames end with:

- `olist_customers_dataset.csv`
- `olist_orders_dataset.csv`
- `olist_order_items_dataset.csv`
- `olist_order_payments_dataset.csv`
- `olist_order_reviews_dataset.csv`
- `olist_products_dataset.csv`
- `olist_sellers_dataset.csv`
- `product_category_name_translation.csv`

The geolocation dataset is not used.

## Installation

Install Python dependencies:

```bash
pip install pandas pymysql
```

A running MySQL or MariaDB server is also required.

## Usage

### 1. Create the database

Open `01_ddl.sql` in MySQL Workbench or another SQL client and execute it. This recreates the `olist_ecommerce` database and creates all tables.

```sql
USE olist_ecommerce;
SHOW TABLES;
```

### 2. Import the CSV data

Place the Olist CSV files in one directory, then run:

```bash
python 02_import_olist.py \
  --dir "/path/to/olist-data" \
  --host 127.0.0.1 \
  --port 3306 \
  --user root \
  --password "your-password"
```

When reimporting into populated tables, use:

```bash
python 02_import_olist.py \
  --dir "/path/to/olist-data" \
  --user root \
  --password "your-password" \
  --truncate
```

### 3. Validate the imported data

Execute:

```sql
SOURCE 03_validasi.sql;
```

The script validates table row counts, foreign-key relationships, constraint counts, and audit findings.

### 4. Run the SQL demonstrations

Execute `04_dml_query.sql` to run transactional DML examples and analytical queries.

The DML blocks use transactions and `ROLLBACK`, so the original imported data remains unchanged.

### 5. Compare normalized storage

Execute:

```sql
SOURCE 05_ukuran_tabel.sql;
```

This creates temporary comparison tables and reports estimated data and index sizes for normalized and denormalized versions.

### 6. Test database anomalies

Execute:

```sql
SOURCE 06_uji_anomali.sql;
```

Each test is wrapped in a transaction and rolled back. The script demonstrates update, insert, and delete anomalies and removes its comparison tables afterward.

### 7. Benchmark secondary indexes

Run:

```bash
python 07_benchmark_indeks.py \
  --user root \
  --password "your-password"
```

By default, each of the eight queries is measured seven times after one warm-up run. The script:

1. Copies relevant tables into `olist_bench`
2. Removes secondary indexes from the copy
3. Measures the queries
4. Creates the secondary indexes
5. Rebuilds table statistics
6. Measures the queries again
7. Writes `hasil_benchmark.csv` and `hasil_benchmark.md`

To use more runs:

```bash
python 07_benchmark_indeks.py --user root --password "your-password" --runs 11
```

To retain the temporary benchmark database:

```bash
python 07_benchmark_indeks.py --user root --password "your-password" --keep
```

## Benchmark Notes

The benchmark compares median query duration and `EXPLAIN` plans before and after adding secondary indexes. Close other heavy applications and run the benchmark more than once when evaluating performance; timing may vary between machines.

## Data Cleaning

The Python importer:

- Reads CSV columns as strings to preserve leading zeros in ZIP codes
- Converts blank values to SQL `NULL`
- Removes duplicate customer identifiers
- Builds ZIP-code records from customer location data
- Merges order and customer records by `customer_id`
- Removes duplicate review data
- Repairs known misspelled product column names
- Adds two category translations missing from the source translation file
- Trims city names and removes repeated whitespace
- Imports tables in foreign-key dependency order

## Notes

- Seller ZIP codes are not linked to `zip_codes`, because some seller ZIP codes do not occur in the customer dataset.
- Product categories can be `NULL`, since some source products lack a category.
- The project documents an exception to strict 3NF in `order_items`; the table's current implementation and normalization limitations are discussed in the SQL comments.
