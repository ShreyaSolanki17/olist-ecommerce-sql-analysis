-- These checks report data-quality findings only; they do not modify any rows.
-- Review NULL and anomaly results before applying metric-specific filters.
-- Cleaning decision: retain orders without items in the database, but exclude them
-- from product and item-based revenue analyses; define their inclusion for order counts.
-- Exclude canceled and unavailable orders from revenue and completed-order
-- performance analyses; retain them for status analysis and define order-count scope.
-- Treat orders with status 'delivered' as delivered even when the customer-delivery
-- timestamp is NULL; exclude them from delivery-time metrics that require that timestamp.
-- Treat carrier handoff before purchase as anomalous; retain source timestamps and
-- exclude those handoff timestamps from metrics that depend on them.
-- Treat customer delivery before carrier handoff as anomalous; retain source
-- timestamps and exclude affected rows from metrics requiring that event sequence.
-- Keep other source NULLs in product metadata, review comments, and lifecycle
-- timestamps; do not impute them, and handle them according to each metric's needs.

-- Business question: How many values are missing from columns that allow NULLs?
SELECT 'customers' AS table_name, 'customer_zip_code_prefix' AS column_name,
       COUNT(*) FILTER (WHERE customer_zip_code_prefix IS NULL) AS null_count
FROM customers
UNION ALL
SELECT 'customers', 'customer_city',
       COUNT(*) FILTER (WHERE customer_city IS NULL)
FROM customers
UNION ALL
SELECT 'customers', 'customer_state',
       COUNT(*) FILTER (WHERE customer_state IS NULL)
FROM customers
UNION ALL
SELECT 'orders', 'order_approved_at',
       COUNT(*) FILTER (WHERE order_approved_at IS NULL)
FROM orders
UNION ALL
SELECT 'orders', 'order_delivered_carrier_date',
       COUNT(*) FILTER (WHERE order_delivered_carrier_date IS NULL)
FROM orders
UNION ALL
SELECT 'orders', 'order_delivered_customer_date',
       COUNT(*) FILTER (WHERE order_delivered_customer_date IS NULL)
FROM orders
UNION ALL
SELECT 'products', 'product_category_name',
       COUNT(*) FILTER (WHERE product_category_name IS NULL)
FROM products
UNION ALL
SELECT 'products', 'product_name_length',
       COUNT(*) FILTER (WHERE product_name_length IS NULL)
FROM products
UNION ALL
SELECT 'products', 'product_description_length',
       COUNT(*) FILTER (WHERE product_description_length IS NULL)
FROM products
UNION ALL
SELECT 'products', 'product_photos_qty',
       COUNT(*) FILTER (WHERE product_photos_qty IS NULL)
FROM products
UNION ALL
SELECT 'products', 'product_weight_g',
       COUNT(*) FILTER (WHERE product_weight_g IS NULL)
FROM products
UNION ALL
SELECT 'products', 'product_length_cm',
       COUNT(*) FILTER (WHERE product_length_cm IS NULL)
FROM products
UNION ALL
SELECT 'products', 'product_height_cm',
       COUNT(*) FILTER (WHERE product_height_cm IS NULL)
FROM products
UNION ALL
SELECT 'products', 'product_width_cm',
       COUNT(*) FILTER (WHERE product_width_cm IS NULL)
FROM products
UNION ALL
SELECT 'order_reviews', 'review_comment_title',
       COUNT(*) FILTER (WHERE review_comment_title IS NULL)
FROM order_reviews
UNION ALL
SELECT 'order_reviews', 'review_comment_message',
       COUNT(*) FILTER (WHERE review_comment_message IS NULL)
FROM order_reviews
ORDER BY table_name, column_name;

-- Business question: Are any primary-key values duplicated in the loaded tables?
WITH duplicate_keys AS (
    SELECT 'customers.customer_id' AS key_name, COUNT(*) AS duplicate_groups
    FROM (
        SELECT customer_id
        FROM customers
        GROUP BY customer_id
        HAVING COUNT(*) > 1
    ) AS duplicates
    UNION ALL
    SELECT 'orders.order_id', COUNT(*)
    FROM (
        SELECT order_id
        FROM orders
        GROUP BY order_id
        HAVING COUNT(*) > 1
    ) AS duplicates
    UNION ALL
    SELECT 'products.product_id', COUNT(*)
    FROM (
        SELECT product_id
        FROM products
        GROUP BY product_id
        HAVING COUNT(*) > 1
    ) AS duplicates
    UNION ALL
    SELECT 'sellers.seller_id', COUNT(*)
    FROM (
        SELECT seller_id
        FROM sellers
        GROUP BY seller_id
        HAVING COUNT(*) > 1
    ) AS duplicates
    UNION ALL
    SELECT 'order_items(order_id, order_item_id)', COUNT(*)
    FROM (
        SELECT order_id, order_item_id
        FROM order_items
        GROUP BY order_id, order_item_id
        HAVING COUNT(*) > 1
    ) AS duplicates
    UNION ALL
    SELECT 'order_payments(order_id, payment_sequential)', COUNT(*)
    FROM (
        SELECT order_id, payment_sequential
        FROM order_payments
        GROUP BY order_id, payment_sequential
        HAVING COUNT(*) > 1
    ) AS duplicates
    UNION ALL
    SELECT 'order_reviews(review_id, order_id)', COUNT(*)
    FROM (
        SELECT review_id, order_id
        FROM order_reviews
        GROUP BY review_id, order_id
        HAVING COUNT(*) > 1
    ) AS duplicates
    UNION ALL
    SELECT 'product_category_translation.product_category_name', COUNT(*)
    FROM (
        SELECT product_category_name
        FROM product_category_translation
        GROUP BY product_category_name
        HAVING COUNT(*) > 1
    ) AS duplicates
)
SELECT key_name, duplicate_groups
FROM duplicate_keys
ORDER BY key_name;

-- Business question: Are orders missing items, or do order items lack a matching parent?
SELECT 'orders without order items' AS check_name, COUNT(*) AS affected_rows
FROM orders AS o
WHERE NOT EXISTS (
    SELECT 1
    FROM order_items AS oi
    WHERE oi.order_id = o.order_id
)
UNION ALL
SELECT 'order items without orders', COUNT(*)
FROM order_items AS oi
WHERE NOT EXISTS (
    SELECT 1
    FROM orders AS o
    WHERE o.order_id = oi.order_id
)
UNION ALL
SELECT 'order items without products', COUNT(*)
FROM order_items AS oi
WHERE NOT EXISTS (
    SELECT 1
    FROM products AS p
    WHERE p.product_id = oi.product_id
)
UNION ALL
SELECT 'order items without sellers', COUNT(*)
FROM order_items AS oi
WHERE NOT EXISTS (
    SELECT 1
    FROM sellers AS s
    WHERE s.seller_id = oi.seller_id
)
ORDER BY check_name;

-- Business question: How many orders are canceled or unavailable?
SELECT order_status, COUNT(*) AS order_count
FROM orders
WHERE order_status IN ('canceled', 'unavailable')
GROUP BY order_status
ORDER BY order_status;

-- Business question: Do any order timestamps contradict the expected lifecycle?
SELECT 'approval before purchase' AS issue, COUNT(*) AS affected_orders
FROM orders
WHERE order_approved_at < order_purchase_timestamp
UNION ALL
SELECT 'carrier handoff before purchase', COUNT(*)
FROM orders
WHERE order_delivered_carrier_date < order_purchase_timestamp
UNION ALL
SELECT 'customer delivery before purchase', COUNT(*)
FROM orders
WHERE order_delivered_customer_date < order_purchase_timestamp
UNION ALL
SELECT 'customer delivery before carrier handoff', COUNT(*)
FROM orders
WHERE order_delivered_customer_date < order_delivered_carrier_date
UNION ALL
SELECT 'estimated delivery before purchase', COUNT(*)
FROM orders
WHERE order_estimated_delivery_date < order_purchase_timestamp
UNION ALL
SELECT 'delivered order missing customer delivery timestamp', COUNT(*)
FROM orders
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NULL
ORDER BY issue;
