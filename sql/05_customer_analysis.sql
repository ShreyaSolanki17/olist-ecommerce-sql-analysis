-- Business question: How many customers made one delivered purchase versus
-- multiple delivered purchases? customer_unique_id represents the customer.
WITH customer_order_counts AS (
    SELECT
        c.customer_unique_id,
        COUNT(DISTINCT o.order_id) AS delivered_order_count
    FROM customers AS c
    JOIN orders AS o
        ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),
customer_purchase_groups AS (
    SELECT
        CASE
            WHEN delivered_order_count > 1 THEN 'Repeat'
            ELSE 'One-time'
        END AS purchase_group
    FROM customer_order_counts
)
SELECT
    purchase_group,
    COUNT(*) AS customer_count,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS customer_share_pct
FROM customer_purchase_groups
GROUP BY purchase_group
ORDER BY purchase_group;

-- Business interpretation: 97% of customers with delivered purchases ordered
-- once, while 3% ordered more than once.

-- Business question: What percentage of customers with a delivered purchase
-- placed more than one delivered order?
WITH customer_order_counts AS (
    SELECT
        c.customer_unique_id,
        COUNT(DISTINCT o.order_id) AS delivered_order_count
    FROM customers AS c
    JOIN orders AS o
        ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
)
SELECT
    COUNT(*) AS customers_with_delivered_orders,
    COUNT(*) FILTER (WHERE delivered_order_count > 1) AS repeat_customers,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE delivered_order_count > 1)
        / NULLIF(COUNT(*), 0),
        2
    ) AS repeat_purchase_rate_pct
FROM customer_order_counts;

-- Business interpretation: 2,801 of 93,358 customers made repeat delivered
-- purchases, a repeat purchase rate of 3%; customer retention is a potential
-- area for further analysis.

-- Business question: Which customers have the highest observed spend on delivered
-- orders? Spend is based on item prices and excludes freight.
SELECT
    c.customer_unique_id,
    COUNT(DISTINCT o.order_id) AS delivered_order_count,
    SUM(item.price) AS customer_lifetime_value
FROM customers AS c
JOIN orders AS o
    ON o.customer_id = c.customer_id
JOIN order_items AS item
    ON item.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_unique_id
ORDER BY customer_lifetime_value DESC
LIMIT 10;

-- Business interpretation: The highest observed customer spend in this dataset
-- is 13,440.00; this is historical spend in the available data, not a forecast
-- of future customer value.

-- Business question: How is observed customer spend distributed across four
-- quartiles? Quartile 1 contains the highest-spending customers.
WITH customer_spend AS (
    SELECT
        c.customer_unique_id,
        SUM(item.price) AS total_spend
    FROM customers AS c
    JOIN orders AS o
        ON o.customer_id = c.customer_id
    JOIN order_items AS item
        ON item.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),
segmented_customers AS (
    SELECT
        customer_unique_id,
        total_spend,
        NTILE(4) OVER (
            ORDER BY total_spend DESC, customer_unique_id
        ) AS spend_quartile
    FROM customer_spend
)
SELECT
    spend_quartile,
    COUNT(*) AS customer_count,
    ROUND(MIN(total_spend), 2) AS minimum_spend,
    ROUND(AVG(total_spend), 2) AS average_spend,
    ROUND(MAX(total_spend), 2) AS maximum_spend
FROM segmented_customers
GROUP BY spend_quartile
ORDER BY spend_quartile;

-- Business interpretation: The top-spend quartile averages 354.22 per customer,
-- compared with 29.10 in the lowest quartile, indicating substantial variation
-- in observed customer spend.

-- Business question: Which ten cities have the most distinct customers with
-- delivered orders?
SELECT
    customer.customer_state,
    customer.customer_city,
    COUNT(DISTINCT customer.customer_unique_id) AS customer_count
FROM customers AS customer
JOIN orders AS o
    ON o.customer_id = customer.customer_id
WHERE o.order_status = 'delivered'
GROUP BY customer.customer_state, customer.customer_city
ORDER BY customer_count DESC, customer.customer_state, customer.customer_city
LIMIT 10;

-- Business interpretation: Sao Paulo leads with 14,528 distinct customers with
-- delivered orders, more than twice the next city, Rio de Janeiro (6,361).
