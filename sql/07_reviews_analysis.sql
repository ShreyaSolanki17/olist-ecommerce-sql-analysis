-- Business question: How are review scores distributed across all submitted reviews?
SELECT
    review_score,
    COUNT(*) AS review_count,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS review_share_pct
FROM order_reviews
GROUP BY review_score
ORDER BY review_score;

-- Business interpretation: 57.78% of reviews are five-star, while 11.51% are
-- one-star; most reviews are positive, but a meaningful minority report poor experiences.

-- Business question: Which product categories have the highest average review
-- score, considering categories with at least 50 reviewed orders?
WITH review_scores_by_order AS (
    SELECT
        order_id,
        AVG(review_score)::NUMERIC AS average_review_score
    FROM order_reviews
    GROUP BY order_id
),
order_categories AS (
    SELECT DISTINCT
        item.order_id,
        product.product_category_name
    FROM order_items AS item
    JOIN products AS product
        ON product.product_id = item.product_id
)
SELECT
    COALESCE(
        translation.product_category_name_english,
        category.product_category_name,
        'Uncategorized'
    ) AS product_category,
    COUNT(*) AS reviewed_order_count,
    ROUND(AVG(review.average_review_score), 2) AS average_review_score
FROM order_categories AS category
JOIN review_scores_by_order AS review
    ON review.order_id = category.order_id
LEFT JOIN product_category_translation AS translation
    ON translation.product_category_name = category.product_category_name
GROUP BY product_category
HAVING COUNT(*) >= 50
ORDER BY average_review_score DESC, reviewed_order_count DESC;

-- Business interpretation: Books general interest has the highest average score
-- (4.46 across 508 reviewed orders), while office furniture is lowest (3.62 across
-- 1,263); investigate the lower-rated category for possible experience issues.

-- Business question: Which sellers rank in the top and bottom 10 by delivered
-- product-price revenue and by average order review score?
WITH seller_revenue AS (
    SELECT
        seller.seller_id,
        COALESCE(
            SUM(
                CASE
                    WHEN o.order_status = 'delivered' THEN item.price
                    ELSE 0
                END
            ),
            0
        ) AS delivered_revenue,
        COUNT(DISTINCT o.order_id) AS delivered_order_count
    FROM sellers AS seller
    LEFT JOIN order_items AS item
        ON item.seller_id = seller.seller_id
    LEFT JOIN orders AS o
        ON o.order_id = item.order_id
       AND o.order_status = 'delivered'
    GROUP BY seller.seller_id
),
review_scores_by_order AS (
    SELECT
        order_id,
        AVG(review_score)::NUMERIC AS average_review_score
    FROM order_reviews
    GROUP BY order_id
),
seller_reviewed_orders AS (
    SELECT DISTINCT
        item.seller_id,
        item.order_id
    FROM order_items AS item
),
seller_ratings AS (
    SELECT
        seller.seller_id,
        COUNT(review.average_review_score) AS reviewed_order_count,
        AVG(review.average_review_score) AS average_review_score
    FROM sellers AS seller
    JOIN seller_reviewed_orders AS seller_order
        ON seller_order.seller_id = seller.seller_id
    LEFT JOIN review_scores_by_order AS review
        ON review.order_id = seller_order.order_id
    GROUP BY seller.seller_id
),
revenue_ranks AS (
    SELECT
        seller_id,
        delivered_revenue AS metric_value,
        delivered_order_count AS supporting_count,
        ROW_NUMBER() OVER (
            ORDER BY delivered_revenue DESC, seller_id
        ) AS top_rank,
        ROW_NUMBER() OVER (
            ORDER BY delivered_revenue, seller_id
        ) AS bottom_rank
    FROM seller_revenue
    WHERE delivered_order_count > 0
),
rating_ranks AS (
    SELECT
        seller_id,
        average_review_score AS metric_value,
        reviewed_order_count AS supporting_count,
        ROW_NUMBER() OVER (
            ORDER BY average_review_score DESC, seller_id
        ) AS top_rank,
        ROW_NUMBER() OVER (
            ORDER BY average_review_score, seller_id
        ) AS bottom_rank
    FROM seller_ratings
    WHERE reviewed_order_count >= 50
),
ranked_sellers AS (
    SELECT
        'Top 10 by revenue' AS ranking,
        seller_id,
        metric_value,
        supporting_count,
        top_rank AS rank_position
    FROM revenue_ranks
    WHERE top_rank <= 10
    UNION ALL
    SELECT
        'Bottom 10 by revenue',
        seller_id,
        metric_value,
        supporting_count,
        bottom_rank
    FROM revenue_ranks
    WHERE bottom_rank <= 10
    UNION ALL
    SELECT
        'Top 10 by average rating (min 50 reviewed orders)',
        seller_id,
        metric_value,
        supporting_count,
        top_rank
    FROM rating_ranks
    WHERE top_rank <= 10
    UNION ALL
    SELECT
        'Bottom 10 by average rating (min 50 reviewed orders)',
        seller_id,
        metric_value,
        supporting_count,
        bottom_rank
    FROM rating_ranks
    WHERE bottom_rank <= 10
)
SELECT
    ranking,
    rank_position,
    seller_id,
    ROUND(metric_value, 2) AS metric_value,
    supporting_count
FROM ranked_sellers
ORDER BY ranking, rank_position;

-- Business interpretation: The leading seller generated 226,987.93 in delivered
-- item-price revenue. Seller ratings range from 2.33 to 4.82 among sellers with at
-- least 50 reviewed orders; use these rankings to target closer seller review.

-- Business question: What share of reviews are one-star reviews for each order
-- status?
SELECT
    o.order_status,
    COUNT(*) AS review_count,
    COUNT(*) FILTER (WHERE review.review_score = 1) AS one_star_review_count,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE review.review_score = 1)
        / NULLIF(COUNT(*), 0),
        2
    ) AS one_star_review_share_pct
FROM order_reviews AS review
JOIN orders AS o
    ON o.order_id = review.order_id
GROUP BY o.order_status
ORDER BY o.order_status;

-- Business interpretation: 9.76% of reviews for delivered orders are one-star,
-- compared with 69.29% for canceled orders; statuses with very few reviews should
-- be interpreted cautiously.
