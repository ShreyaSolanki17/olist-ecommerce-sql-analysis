-- Business question: What is the cumulative product-price revenue from delivered
-- orders by purchase month? Freight is excluded.
WITH monthly_revenue AS (
    SELECT
        DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS revenue_month,
        SUM(item.price) AS revenue
    FROM orders AS o
    JOIN order_items AS item
        ON item.order_id = o.order_id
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
        months.revenue_month,
        COALESCE(revenue.revenue, 0) AS revenue
    FROM month_series AS months
    LEFT JOIN monthly_revenue AS revenue
        ON revenue.revenue_month = months.revenue_month
)
SELECT
    revenue_month,
    revenue,
    SUM(revenue) OVER (
        ORDER BY revenue_month
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS running_total_revenue
FROM monthly_revenue_with_zero_months
ORDER BY revenue_month;

-- Business interpretation: Cumulative delivered-order product-price revenue
-- reached 13,221,498.11 by August 2018; the running total shows accumulation,
-- while monthly changes are shown in the revenue analysis query.

-- Business question: For each first-purchase month cohort, how many customers
-- make delivered purchases in each later month?
WITH delivered_customer_orders AS (
    SELECT DISTINCT
        customer.customer_unique_id,
        DATE_TRUNC('month', orders.order_purchase_timestamp)::DATE AS order_month
    FROM customers AS customer
    JOIN orders
        ON orders.customer_id = customer.customer_id
    WHERE orders.order_status = 'delivered'
),
customer_cohorts AS (
    SELECT
        customer_unique_id,
        MIN(order_month) AS cohort_month
    FROM delivered_customer_orders
    GROUP BY customer_unique_id
),
cohort_sizes AS (
    SELECT
        cohort_month,
        COUNT(*) AS cohort_size
    FROM customer_cohorts
    GROUP BY cohort_month
),
cohort_activity AS (
    SELECT
        cohorts.cohort_month,
        orders.order_month,
        (
            (EXTRACT(YEAR FROM orders.order_month)
                - EXTRACT(YEAR FROM cohorts.cohort_month)) * 12
            + EXTRACT(MONTH FROM orders.order_month)
                - EXTRACT(MONTH FROM cohorts.cohort_month)
        )::INTEGER AS month_offset,
        COUNT(DISTINCT orders.customer_unique_id) AS active_customers
    FROM delivered_customer_orders AS orders
    JOIN customer_cohorts AS cohorts
        ON cohorts.customer_unique_id = orders.customer_unique_id
    GROUP BY cohorts.cohort_month, orders.order_month
)
SELECT
    activity.cohort_month,
    activity.month_offset,
    sizes.cohort_size,
    activity.active_customers,
    ROUND(
        100.0 * activity.active_customers / NULLIF(sizes.cohort_size, 0),
        2
    ) AS retention_pct
FROM cohort_activity AS activity
JOIN cohort_sizes AS sizes
    ON sizes.cohort_month = activity.cohort_month
ORDER BY activity.cohort_month, activity.month_offset;

-- Business interpretation: Cohort activity shows how many customers return in
-- later months; compare cohorts at similar month offsets because newer cohorts
-- have less time available for repeat purchases.

-- Business question: How do sellers compare on delivered product-price revenue,
-- average review score, and average delivery delay?
WITH delivered_seller_orders AS (
    SELECT DISTINCT
        item.seller_id,
        item.order_id
    FROM order_items AS item
    JOIN orders AS o
        ON o.order_id = item.order_id
    WHERE o.order_status = 'delivered'
),
seller_revenue AS (
    SELECT
        item.seller_id,
        SUM(item.price) AS delivered_revenue,
        COUNT(DISTINCT item.order_id) AS delivered_order_count
    FROM order_items AS item
    JOIN orders AS o
        ON o.order_id = item.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY item.seller_id
),
review_scores_by_order AS (
    SELECT
        order_id,
        AVG(review_score)::NUMERIC AS average_review_score
    FROM order_reviews
    GROUP BY order_id
),
seller_ratings AS (
    SELECT
        seller_orders.seller_id,
        COUNT(review.average_review_score) AS reviewed_order_count,
        AVG(review.average_review_score) AS average_review_score
    FROM delivered_seller_orders AS seller_orders
    LEFT JOIN review_scores_by_order AS review
        ON review.order_id = seller_orders.order_id
    GROUP BY seller_orders.seller_id
),
seller_delivery_delays AS (
    SELECT
        item.seller_id,
        COUNT(DISTINCT o.order_id) AS orders_with_valid_delivery_timestamps,
        AVG(
            EXTRACT(
                EPOCH FROM (
                    o.order_delivered_customer_date
                    - o.order_estimated_delivery_date
                )
            ) / 86400.0
        ) AS average_delivery_delay_days
    FROM order_items AS item
    JOIN orders AS o
        ON o.order_id = item.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_delivered_customer_date >= o.order_purchase_timestamp
      AND (
          o.order_delivered_carrier_date IS NULL
          OR o.order_delivered_customer_date >= o.order_delivered_carrier_date
      )
    GROUP BY item.seller_id
)
SELECT
    seller.seller_id,
    revenue.delivered_order_count,
    revenue.delivered_revenue,
    ratings.reviewed_order_count,
    ROUND(ratings.average_review_score, 2) AS average_review_score,
    delays.orders_with_valid_delivery_timestamps,
    ROUND(delays.average_delivery_delay_days::NUMERIC, 2)
        AS average_delivery_delay_days
FROM sellers AS seller
LEFT JOIN seller_revenue AS revenue
    ON revenue.seller_id = seller.seller_id
LEFT JOIN seller_ratings AS ratings
    ON ratings.seller_id = seller.seller_id
LEFT JOIN seller_delivery_delays AS delays
    ON delays.seller_id = seller.seller_id
ORDER BY revenue.delivered_revenue DESC NULLS LAST, seller.seller_id;

-- Business interpretation: The leading seller generated 226,987.93 in delivered
-- item-price revenue, with a 4.15 average review score and delivery about 10.45
-- days earlier than estimated; consider all three measures when assessing sellers.

-- Business question: When do orders occur by weekday and hour of purchase?
SELECT
    EXTRACT(ISODOW FROM order_purchase_timestamp)::INTEGER AS weekday_number,
    TO_CHAR(order_purchase_timestamp, 'FMDay') AS weekday_name,
    EXTRACT(HOUR FROM order_purchase_timestamp)::INTEGER AS purchase_hour,
    COUNT(*) AS order_count
FROM orders
GROUP BY weekday_number, weekday_name, purchase_hour
ORDER BY weekday_number, purchase_hour;

-- Business interpretation: The busiest weekday-hour combination was Tuesday at
-- 14:00, with 1,124 orders; this pattern can inform staffing and service planning.

-- Business question: Which three products generate the most product-price
-- revenue in each category from delivered orders? Freight is excluded.
WITH product_revenue AS (
    SELECT
        product.product_id,
        product.product_category_name,
        COALESCE(
            translation.product_category_name_english,
            product.product_category_name,
            'Uncategorized'
        ) AS category_name,
        SUM(item.price) AS revenue
    FROM orders AS o
    JOIN order_items AS item
        ON item.order_id = o.order_id
    JOIN products AS product
        ON product.product_id = item.product_id
    LEFT JOIN product_category_translation AS translation
        ON translation.product_category_name = product.product_category_name
    WHERE o.order_status = 'delivered'
    GROUP BY
        product.product_id,
        product.product_category_name,
        translation.product_category_name_english
),
ranked_products AS (
    SELECT
        product_id,
        category_name,
        revenue,
        ROW_NUMBER() OVER (
            PARTITION BY category_name
            ORDER BY revenue DESC, product_id
        ) AS product_rank
    FROM product_revenue
)
SELECT
    category_name,
    product_rank,
    product_id,
    revenue
FROM ranked_products
WHERE product_rank <= 3
ORDER BY category_name, product_rank;
