# Olist relational database scripts
 
SQL and Python scripts for designing, loading, validating, and evaluating a normalized 10-table relational database for the Brazilian E-Commerce Public Dataset by Olist (about 100,000 orders). The scripts accompany a study of how a data quality audit drives schema design, with a storage comparison, anomaly tests, and an index benchmark.
 
The audit that motivated the schema (functional dependency tests, duplicate and missing-value checks) is in a separate repository: <https://github.com/lutfiismail47/olist-dataset-audit>.
 
## Tested environment
 
| Item | Version used for the reported results |
|---|---|
| DBMS | MariaDB 10.4.32 (XAMPP), InnoDB, utf8mb4 |
| Python | 3.12.3 |
| Python packages | pandas 3.1.2, PyMySQL 1.2.4 |
| Operating system | Linux (x86_64) |
| `innodb_buffer_pool_size` | 16 MiB (printed by the benchmark script) |
 
**Only MariaDB 10.4.32 was tested.** The DDL uses standard SQL (foreign keys, CHECK constraints), so it may run on MySQL 8.0+ or newer MariaDB versions, but this has not been verified. A failed CHECK constraint raises error 4025 on MariaDB and error 3819 on MySQL 8.
 
## Dataset and license
 
The dataset is not included in this repository. Download it from Kaggle: [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) (Olist and A. Sionek), which is distributed under **CC BY-NC-SA 4.0**. Use it for non-commercial purposes and credit the source. Do not commit the CSV files here. The result files in this repository (`hasil_*`) are outputs of the scripts on that dataset.
 
Expected CSV file names (matched by suffix):
 
- `olist_customers_dataset.csv`
- `olist_orders_dataset.csv`
- `olist_order_items_dataset.csv`
- `olist_order_payments_dataset.csv`
- `olist_order_reviews_dataset.csv`
- `olist_products_dataset.csv`
- `olist_sellers_dataset.csv`
- `product_category_name_translation.csv`
 
The geolocation file is not loaded into the database (see "Design notes").
 
## Repository contents
 
| File | Purpose | Recorded output |
|---|---|---|
| `01_ddl.sql` | Creates `olist_ecommerce` with 10 tables, 10 primary keys, 9 foreign keys, and 4 CHECK constraints | - |
| `02_import_olist.py` | Cleans and loads the CSV files in foreign-key order | - |
| `03_validasi.sql` | Compares row counts, orphan rows, key counts, and six audit counts with the loaded database; section V5 lists five constraint tests to run by hand | `hasil_validasi.txt`, `hasil_constraint.txt` |
| `04_dml_query.sql` | INSERT/UPDATE/DELETE examples (inside transactions that are rolled back) and eight report queries | `hasil_query.txt` |
| `05_ukuran_tabel.sql` | Builds `cmp_*` comparison tables and compares storage size of normalized and denormalized variants | `hasil_ukuran.txt` |
| `06_uji_anomali.sql` | Four update/insert/delete anomaly tests, each rolled back; drops the `cmp_*` tables at the end | `hasil_anomali.txt` |
| `07_benchmark_indeks.py` | Times eight queries (Q1 to Q8) without and with seven secondary indexes | `hasil_benchmark*.md`, `hasil_benchmark.csv` |
| `agregasi_geolocation.py` | Profiles the raw geolocation file and aggregates it to one row per zip prefix; used by the audit repository, not by the database | - |
 
## How to run
 
Install the dependencies and make sure a MariaDB/MySQL server is running.
 
```bash
pip install pandas pymysql
```
 
1. **Create the schema.** Run `01_ddl.sql` in a SQL client. It drops and recreates the `olist_ecommerce` database.
2. **Import the data.**
```bash
python 02_import_olist.py --dir /path/to/olist-csv --user root --password "..."
# add --truncate to reload into tables that already contain data
```
3. **Validate.** Run `03_validasi.sql`. Every `status` column should read `OK`. The constraint tests in section V5 of the file are commented out and must be run one at a time; each is expected to fail with the error noted beside it. The five tests were run one by one on MariaDB 10.4.32, and the error messages are recorded in `hasil_constraint.txt` (errors 1062, 1452, 4025, 1451, and 1452).
4. **DML and queries.** Run `04_dml_query.sql` block by block. The DML part ends with `ROLLBACK`, so the imported data stays unchanged.
5. **Storage comparison.** Run `05_ukuran_tabel.sql`. Size is `data_length + index_length` from `information_schema.TABLES`, in MiB, after `OPTIMIZE TABLE` on tables loaded in primary-key order.
6. **Anomaly tests.** Run `06_uji_anomali.sql` after step 5, because it uses the `cmp_*` tables and removes them at the end.
7. **Index benchmark.**
```bash
python 07_benchmark_indeks.py --user root --password "..."            # 7 runs per query
python 07_benchmark_indeks.py --user root --password "..." --runs 11  # more runs
python 07_benchmark_indeks.py --user root --password "..." --keep     # keep olist_bench
```
 
## Schema summary
 
`zip_codes`, `customers`, `product_categories`, `products`, `sellers`, `orders`, `order_items` (weak), `order_payments` (weak), `reviews`, and `order_reviews` (junction table for the many-to-many relation between orders and reviews).
 
Foreign keys from `order_items`, `order_payments`, and `order_reviews` to `orders`, and from `order_reviews` to `reviews`, use `ON DELETE CASCADE`; the other foreign keys use `ON DELETE RESTRICT`. All use `ON UPDATE CASCADE`.
 
## Data cleaning done by the importer
 
- Reads every column as text so zip prefixes such as `01046` keep their leading zero.
- Converts empty cells to `NULL`; the text `NA` is left unchanged.
- Removes leading, trailing, and repeated whitespace in city names (customers and sellers).
- Keeps one row per `customer_unique_id` in `customers` and one row per `review_id` in `reviews`.
- Builds `zip_codes` from customer zip and state pairs, and `orders` by joining orders with customers on `customer_id`.
- Corrects the misspelled product columns `lenght` to `length`.
- Adds two categories that are missing from the translation file. Their English names are the authors' own translation, not part of the dataset.
 
## Design notes
 
- The geolocation file is excluded: it has 1,000,163 rows, 261,831 exact duplicates, and no clean natural key.
- Seller zip codes are not linked to `zip_codes`: 91 of 3,095 sellers use a zip prefix that does not occur in the customer data, and the zip-to-state dependency does not hold for sellers.
- A product's category is optional because 610 products have none.
- `order_items` is not in formal third normal form: `(order_id, seller_id) -> shipping_limit_date` and `(order_id, product_id, seller_id) -> price` hold in the data. This is documented as a known limitation.
 
## Benchmark notes and limitations
 
- The script copies `orders`, `order_items`, `order_reviews`, and `sellers` into a separate database, `olist_bench`, ordered by primary key. `CREATE TABLE ... LIKE` does not copy foreign keys. All eight secondary indexes of the schema are dropped for the baseline, leaving primary and unique keys. Seven indexes are then created (`idx_orders_zip`, which supports a foreign key, is not recreated), `ANALYZE TABLE` is run, and the queries are timed again.
- Each query is run once for warm-up and then 7 times; the median is recorded. The reported study ran the whole script twice (`hasil_benchmark_1.md`, `hasil_benchmark_2.md`) and reports the range of the two medians. Index speed-ups were 10.6 to 172 times for seven queries and 2.7 to 2.8 times for the query on the small `sellers` table.
- Limits: two runs started 27 seconds apart (so they capture only process-to-process variation, not variation across time or hardware), no statistical test, one laptop, a 16 MiB buffer pool that is smaller than the `orders` table, mostly highly selective queries (after indexing, Q2 examines about 13.7% of `orders` and Q7 about 5.5% of `sellers`, according to `EXPLAIN`), and **no measurement of the write cost of the indexes**. The ratios should not be extended beyond this setup.
- The storage and anomaly tests use comparison tables built from the same data. They illustrate what normalization prevents; they do not measure how often anomalies would occur in practice.
