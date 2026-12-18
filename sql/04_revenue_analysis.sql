-- Business question: How does monthly product-price revenue from delivered orders
-- change month over month? Freight is excluded from revenue.
WITH monthly_revenue AS (
    SELECT
        DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS revenue_month,
        SUM(oi.price) AS revenue
    FROM orders AS o
    JOIN order_items AS oi
        ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY DATE_TRUNC('month', o.order_purchase_timestamp)::DATE
),
month_series AS (
    SELECT GENERATE_SERIES(
        (SELECT MIN(revenue_month)::TIMESTAMP FROM monthly_revenue),
        (SELECT MAX(revenue_month)::TIMESTAMP FROM monthly_revenue),
        INTERVAL '1 month'
    )::DATE AS revenue_month
),
monthly_revenue_with_zero_months AS (
    SELECT
        ms.revenue_month,
        COALESCE(mr.revenue, 0) AS revenue
    FROM month_series AS ms
    LEFT JOIN monthly_revenue AS mr
        ON mr.revenue_month = ms.revenue_month
),
revenue_with_previous_month AS (
    SELECT
        revenue_month,
        revenue,
        LAG(revenue) OVER (ORDER BY revenue_month) AS previous_month_revenue
    FROM monthly_revenue_with_zero_months
)
SELECT
    revenue_month,
    revenue,
    previous_month_revenue,
    ROUND(
        (revenue - previous_month_revenue)
        / NULLIF(previous_month_revenue, 0) * 100,
        2
    ) AS month_over_month_growth_pct
FROM revenue_with_previous_month
ORDER BY revenue_month;

-- Business interpretation: Revenue peaked in November 2017, fell in December,
-- then rose again before declining in June 2018; investigate these changes before
-- drawing conclusions about their causes.

-- Business question: What are total product-price revenue, delivered orders with
-- item data, and average order value? Freight is excluded from revenue.
WITH order_revenue AS (
    SELECT
        o.order_id,
        SUM(oi.price) AS revenue
    FROM orders AS o
    JOIN order_items AS oi
        ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY o.order_id
)
SELECT
    SUM(revenue) AS total_revenue,
    COUNT(*) AS delivered_orders_with_items,
    ROUND(AVG(revenue), 2) AS average_order_value
FROM order_revenue;

-- Business interpretation: Delivered orders with item data generated 13,221,498.11
-- in product-price revenue, averaging 137.04 per order; freight is excluded.

-- Business question: Which product categories generate the most revenue from
-- delivered orders? Freight is excluded; untranslated categories retain source names.
SELECT
    COALESCE(
        translation.product_category_name_english,
        product.product_category_name,
        'Uncategorized'
    ) AS product_category,
    SUM(item.price) AS revenue
FROM orders AS o
JOIN order_items AS item
    ON item.order_id = o.order_id
JOIN products AS product
    ON product.product_id = item.product_id
LEFT JOIN product_category_translation AS translation
    ON translation.product_category_name = product.product_category_name
WHERE o.order_status = 'delivered'
GROUP BY product_category
ORDER BY revenue DESC
LIMIT 10;

-- Business interpretation: Health and beauty led category revenue at 1,233,131.72,
-- followed by watches and gifts at 1,166,176.98; prioritize these categories for
-- closer inventory and sales review.

-- Business question: What share of revenue-generating products accounts for at
-- least 80% of delivered-order product-price revenue?
WITH product_revenue AS (
    SELECT
        item.product_id,
        SUM(item.price) AS revenue
    FROM orders AS o
    JOIN order_items AS item
        ON item.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY item.product_id
),
ranked_products AS (
    SELECT
        product_id,
        revenue,
        SUM(revenue) OVER (
            ORDER BY revenue DESC, product_id
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS cumulative_revenue,
        SUM(revenue) OVER () AS total_revenue,
        ROW_NUMBER() OVER (ORDER BY revenue DESC, product_id) AS product_rank,
        COUNT(*) OVER () AS revenue_generating_product_count
    FROM product_revenue
),
threshold AS (
    SELECT
        MIN(product_rank) AS products_to_reach_80_percent,
        MAX(revenue_generating_product_count) AS revenue_generating_product_count
    FROM ranked_products
    WHERE cumulative_revenue >= total_revenue * 0.80
)
SELECT
    products_to_reach_80_percent,
    revenue_generating_product_count,
    ROUND(
        100.0 * products_to_reach_80_percent
        / NULLIF(revenue_generating_product_count, 0),
        2
    ) AS percent_of_revenue_generating_products
FROM threshold;

-- Business interpretation: 8,352 of 32,216 revenue-generating products (25.93%)
-- account for at least 80% of product-price revenue, so revenue is concentrated
-- among a subset of products.

-- Business question: Which customer states generate the most product-price
-- revenue from delivered orders? Freight is excluded.
SELECT
    COALESCE(customer.customer_state, 'Unknown') AS customer_state,
    SUM(item.price) AS revenue
FROM orders AS o
JOIN customers AS customer
    ON customer.customer_id = o.customer_id
JOIN order_items AS item
    ON item.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY customer_state
ORDER BY revenue DESC;

-- Business interpretation: São Paulo customers generated the most revenue
-- (5,067,633.16), so customer demand is concentrated in that state.

-- Business question: Which seller states generate the most product-price revenue
-- from delivered orders? Freight is excluded.
SELECT
    COALESCE(seller.seller_state, 'Unknown') AS seller_state,
    SUM(item.price) AS revenue
FROM orders AS o
JOIN order_items AS item
    ON item.order_id = o.order_id
JOIN sellers AS seller
    ON seller.seller_id = item.seller_id
WHERE o.order_status = 'delivered'
GROUP BY seller_state
ORDER BY revenue DESC;

-- Business interpretation: São Paulo sellers generated the most revenue
-- (8,509,511.46), indicating seller-side revenue is also concentrated in that state.

-- Business question: How do payment types compare by payment value and average
-- installments for delivered orders?
SELECT
    payment.payment_type,
    COUNT(*) AS payment_count,
    SUM(payment.payment_value) AS total_payment_value,
    ROUND(
        100.0 * SUM(payment.payment_value)
        / NULLIF(SUM(SUM(payment.payment_value)) OVER (), 0),
        2
    ) AS payment_value_share_pct,
    ROUND(AVG(payment.payment_installments), 2) AS average_installments
FROM orders AS o
JOIN order_payments AS payment
    ON payment.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY payment.payment_type
ORDER BY total_payment_value DESC;

-- Business interpretation: Credit cards contributed 78.46% of delivered-order
-- payment value and averaged 3.50 installments, making them the dominant payment type.
