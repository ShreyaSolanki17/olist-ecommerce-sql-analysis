-- Business question: What are the item price and freight totals for each order,
-- including orders without item rows?
CREATE OR REPLACE VIEW vw_order_revenue AS
WITH order_item_totals AS (
    SELECT
        order_id,
        COUNT(*) AS order_item_count,
        SUM(price) AS item_price_total,
        SUM(freight_value) AS freight_total
    FROM order_items
    GROUP BY order_id
)
SELECT
    o.order_id,
    o.customer_id,
    c.customer_unique_id,
    o.order_status,
    o.order_purchase_timestamp,
    totals.order_item_count,
    totals.item_price_total,
    totals.freight_total
FROM orders AS o
JOIN customers AS c
    ON c.customer_id = o.customer_id
LEFT JOIN order_item_totals AS totals
    ON totals.order_id = o.order_id;

-- Business question: How long did delivered orders take, and were they late
-- relative to the estimated delivery timestamp?
CREATE OR REPLACE VIEW vw_delivery_metrics AS
SELECT
    o.order_id,
    o.customer_id,
    c.customer_state,
    o.order_status,
    o.order_purchase_timestamp,
    o.order_delivered_carrier_date,
    o.order_delivered_customer_date,
    o.order_estimated_delivery_date,
    CASE
        WHEN o.order_status <> 'delivered' THEN NULL
        WHEN o.order_delivered_customer_date IS NULL THEN NULL
        WHEN o.order_delivered_customer_date < o.order_purchase_timestamp THEN NULL
        ELSE ROUND(
            (
                EXTRACT(
                    EPOCH FROM (
                        o.order_delivered_customer_date
                        - o.order_purchase_timestamp
                    )
                ) / 86400.0
            )::NUMERIC,
            2
        )
    END AS delivery_time_days,
    CASE
        WHEN o.order_status <> 'delivered' THEN NULL
        WHEN o.order_delivered_customer_date IS NULL THEN NULL
        WHEN o.order_delivered_customer_date < o.order_purchase_timestamp THEN NULL
        ELSE ROUND(
            (
                EXTRACT(
                    EPOCH FROM (
                        o.order_delivered_customer_date
                        - o.order_estimated_delivery_date
                    )
                ) / 86400.0
            )::NUMERIC,
            2
        )
    END AS delivery_delay_days,
    CASE
        WHEN o.order_status <> 'delivered' THEN 'not_delivered'
        WHEN o.order_delivered_customer_date IS NULL THEN 'missing_timestamp'
        WHEN o.order_delivered_customer_date < o.order_purchase_timestamp
            THEN 'invalid_timestamp'
        WHEN o.order_delivered_customer_date > o.order_estimated_delivery_date
            THEN 'late'
        ELSE 'on_time'
    END AS delivery_result
FROM orders AS o
JOIN customers AS c
    ON c.customer_id = o.customer_id;

-- Business question: What are each customer's delivered-order spend and order
-- count, identifying customers by customer_unique_id?
CREATE OR REPLACE VIEW vw_customer_lifetime_value AS
SELECT
    c.customer_unique_id,
    COUNT(DISTINCT o.order_id) AS delivered_order_count_with_items,
    SUM(item.price) AS delivered_item_price_total
FROM customers AS c
JOIN orders AS o
    ON o.customer_id = c.customer_id
JOIN order_items AS item
    ON item.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_unique_id;

-- Indexes support common joins and delivered-order time filters used in analyses.
CREATE INDEX IF NOT EXISTS idx_orders_customer_id
    ON orders (customer_id);

CREATE INDEX IF NOT EXISTS idx_orders_status_purchase_timestamp
    ON orders (order_status, order_purchase_timestamp);

CREATE INDEX IF NOT EXISTS idx_order_items_product_id
    ON order_items (product_id);

CREATE INDEX IF NOT EXISTS idx_order_items_seller_id
    ON order_items (seller_id);

CREATE INDEX IF NOT EXISTS idx_products_category_name
    ON products (product_category_name);

CREATE INDEX IF NOT EXISTS idx_order_reviews_order_id
    ON order_reviews (order_id);

-- Business question: What is delivered product-price revenue for May 2018, and
-- how does the order status/purchase timestamp index affect this query plan?
-- The first EXPLAIN temporarily removes the index in a transaction; ROLLBACK
-- restores it before the second EXPLAIN. The query itself does not change data.
BEGIN;

DROP INDEX idx_orders_status_purchase_timestamp;

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS revenue_month,
    SUM(item.price) AS revenue
FROM orders AS o
JOIN order_items AS item
    ON item.order_id = o.order_id
WHERE o.order_status = 'delivered'
  AND o.order_purchase_timestamp >= TIMESTAMP '2018-05-01'
  AND o.order_purchase_timestamp < TIMESTAMP '2018-06-01'
GROUP BY DATE_TRUNC('month', o.order_purchase_timestamp)::DATE;

ROLLBACK;

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS revenue_month,
    SUM(item.price) AS revenue
FROM orders AS o
JOIN order_items AS item
    ON item.order_id = o.order_id
WHERE o.order_status = 'delivered'
  AND o.order_purchase_timestamp >= TIMESTAMP '2018-05-01'
  AND o.order_purchase_timestamp < TIMESTAMP '2018-06-01'
GROUP BY DATE_TRUNC('month', o.order_purchase_timestamp)::DATE;

-- Recorded test: without the index, PostgreSQL used a sequential scan on orders
-- (33.331 ms). With the index, it used a bitmap index/heap scan (13.550 ms).
-- This one-run timing is illustrative and can vary with cache and system load.
