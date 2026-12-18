-- Loads the Olist CSV files into the tables created by 01_schema.sql.
-- Run from the project root with: psql -d olist_analysis -f sql/02_load_data.sql
-- Geolocation is optional and is intentionally not loaded.
\set ON_ERROR_STOP on

BEGIN;

\copy customers FROM 'data/raw/archive/olist_customers_dataset.csv' WITH (FORMAT csv, HEADER true)
\copy products FROM 'data/raw/archive/olist_products_dataset.csv' WITH (FORMAT csv, HEADER true)
\copy sellers FROM 'data/raw/archive/olist_sellers_dataset.csv' WITH (FORMAT csv, HEADER true)
\copy product_category_translation FROM 'data/raw/archive/product_category_name_translation.csv' WITH (FORMAT csv, HEADER true)

\copy orders FROM 'data/raw/archive/olist_orders_dataset.csv' WITH (FORMAT csv, HEADER true)

\copy order_items FROM 'data/raw/archive/olist_order_items_dataset.csv' WITH (FORMAT csv, HEADER true)
\copy order_payments FROM 'data/raw/archive/olist_order_payments_dataset.csv' WITH (FORMAT csv, HEADER true)
\copy order_reviews FROM 'data/raw/archive/olist_order_reviews_dataset.csv' WITH (FORMAT csv, HEADER true)

SELECT 'customers' AS table_name, COUNT(*) AS row_count FROM customers
UNION ALL
SELECT 'products', COUNT(*) FROM products
UNION ALL
SELECT 'sellers', COUNT(*) FROM sellers
UNION ALL
SELECT 'product_category_translation', COUNT(*) FROM product_category_translation
UNION ALL
SELECT 'orders', COUNT(*) FROM orders
UNION ALL
SELECT 'order_items', COUNT(*) FROM order_items
UNION ALL
SELECT 'order_payments', COUNT(*) FROM order_payments
UNION ALL
SELECT 'order_reviews', COUNT(*) FROM order_reviews
ORDER BY table_name;

COMMIT;
