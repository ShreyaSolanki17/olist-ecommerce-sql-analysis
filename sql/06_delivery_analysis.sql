-- Business question: What is the average time from purchase to customer delivery
-- for delivered orders with valid purchase and delivery timestamps?
SELECT
    ROUND(
        AVG(
            EXTRACT(
                EPOCH FROM (
                    o.order_delivered_customer_date - o.order_purchase_timestamp
                )
            ) / 86400.0
        )::NUMERIC,
        2
    ) AS average_delivery_days,
    COUNT(*) AS orders_included
FROM orders AS o
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
  AND o.order_delivered_customer_date >= o.order_purchase_timestamp;

-- Business question: How does average purchase-to-delivery time vary by product
-- category for delivered orders with valid delivery timestamps?
WITH order_category_delivery AS (
    SELECT DISTINCT
        item.order_id,
        product.product_category_name,
        o.order_purchase_timestamp,
        o.order_delivered_customer_date
    FROM orders AS o
    JOIN order_items AS item
        ON item.order_id = o.order_id
    JOIN products AS product
        ON product.product_id = item.product_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_delivered_customer_date >= o.order_purchase_timestamp
)
SELECT
    COALESCE(
        translation.product_category_name_english,
        delivery.product_category_name,
        'Uncategorized'
    ) AS product_category,
    ROUND(
        AVG(
            EXTRACT(
                EPOCH FROM (
                    delivery.order_delivered_customer_date
                    - delivery.order_purchase_timestamp
                )
            ) / 86400.0
        )::NUMERIC,
        2
    ) AS average_delivery_days,
    COUNT(*) AS order_category_count
FROM order_category_delivery AS delivery
LEFT JOIN product_category_translation AS translation
    ON translation.product_category_name = delivery.product_category_name
GROUP BY product_category
ORDER BY average_delivery_days DESC;

-- Business question: How do review scores differ for late versus on-time delivered
-- orders? Each order contributes its average review score once.
WITH order_review_scores AS (
    SELECT
        order_id,
        AVG(review_score)::NUMERIC AS average_review_score
    FROM order_reviews
    GROUP BY order_id
),
delivery_review AS (
    SELECT
        o.order_id,
        CASE
            WHEN o.order_delivered_customer_date
                 > o.order_estimated_delivery_date THEN 'Late'
            ELSE 'On time'
        END AS delivery_result,
        review.average_review_score
    FROM orders AS o
    JOIN order_review_scores AS review
        ON review.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_delivered_customer_date >= o.order_purchase_timestamp
)
SELECT
    delivery_result,
    COUNT(*) AS orders_with_reviews,
    ROUND(AVG(average_review_score), 2) AS average_review_score
FROM delivery_review
GROUP BY delivery_result
ORDER BY delivery_result;
