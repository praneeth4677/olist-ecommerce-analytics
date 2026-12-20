USE olist;

-- ============================================================
-- Business queries (MySQL 8.0 version, TESTED). Rules used everywhere:
--   * Revenue = SUM(price) on fact_order_items WHERE is_valid_order = 1
--   * Count orders with COUNT(DISTINCT order_id), never COUNT(*) on items
--   * Count people with customer_unique_id, never customer_id
--   * Trends use dim_date.in_analysis_window = 1 (Jan 2017 - Aug 2018)
-- ============================================================

-- Q1. Headline KPIs
SELECT ROUND(SUM(i.price), 2)                         AS revenue,
       COUNT(DISTINCT i.order_id)                     AS orders_with_items,
       ROUND(SUM(i.price) / COUNT(DISTINCT i.order_id), 2) AS avg_order_value,
       ROUND(SUM(i.freight_value) * 100.0 / SUM(i.price), 1) AS freight_pct_of_revenue
FROM fact_order_items i
WHERE i.is_valid_order = 1;

-- Q2. Monthly revenue, orders and month-over-month growth
WITH monthly AS (
    SELECT d.`year_month`,
           SUM(i.price)                AS revenue,
           COUNT(DISTINCT i.order_id)  AS orders
    FROM fact_order_items i
    JOIN dim_date d ON d.date = i.purchase_date
    WHERE i.is_valid_order = 1 AND d.in_analysis_window = 1
    GROUP BY d.`year_month`
)
SELECT `year_month`,
       ROUND(revenue, 0) AS revenue,
       orders,
       ROUND((revenue - LAG(revenue) OVER (ORDER BY `year_month`)) * 100.0
             / LAG(revenue) OVER (ORDER BY `year_month`), 1) AS mom_growth_pct
FROM monthly
ORDER BY `year_month`;

-- Q3. Top 10 categories by revenue with share of total
WITH cat AS (
    SELECT p.category,
           SUM(i.price)  AS revenue,
           COUNT(*)      AS items_sold
    FROM fact_order_items i
    JOIN dim_products p ON p.product_id = i.product_id
    WHERE i.is_valid_order = 1
    GROUP BY p.category
)
SELECT category,
       ROUND(revenue, 0) AS revenue,
       items_sold,
       ROUND(revenue * 100.0 / SUM(revenue) OVER (), 1) AS share_pct,
       RANK() OVER (ORDER BY revenue DESC) AS revenue_rank,
       RANK() OVER (ORDER BY items_sold DESC) AS volume_rank
FROM cat
ORDER BY revenue DESC
LIMIT 10;

-- Q4. Revenue by customer state
SELECT c.state,
       ROUND(SUM(i.price), 0) AS revenue,
       COUNT(DISTINCT i.order_id) AS orders,
       ROUND(SUM(i.price) * 100.0 / SUM(SUM(i.price)) OVER (), 1) AS share_pct
FROM fact_order_items i
JOIN dim_customers c ON c.customer_id = i.customer_id
WHERE i.is_valid_order = 1
GROUP BY c.state
ORDER BY revenue DESC
LIMIT 10;

-- Q5. Delivery performance by state (states with 500+ delivered orders)
SELECT c.state,
       COUNT(*)                              AS delivered_orders,
       ROUND(AVG(o.delivery_days), 1)        AS avg_delivery_days,
       ROUND(AVG(o.is_late) * 100, 1)        AS late_pct
FROM fact_orders o
JOIN dim_customers c ON c.customer_id = o.customer_id
WHERE o.is_delivered = 1 AND o.delivery_days IS NOT NULL
GROUP BY c.state
HAVING COUNT(*) >= 500
ORDER BY late_pct DESC, state;

-- Q6. Does lateness hurt reviews? Average score by delay bucket
SELECT CASE WHEN delay_days <= -1 THEN '1 Early'
            WHEN delay_days = 0   THEN '2 On estimate day'
            WHEN delay_days <= 3  THEN '3 1-3 days late'
            WHEN delay_days <= 7  THEN '4 4-7 days late'
            ELSE                       '5 8+ days late' END AS timing,
       COUNT(*)                       AS orders,
       ROUND(AVG(review_score), 2)    AS avg_review_score
FROM fact_orders
WHERE is_delivered = 1 AND delay_days IS NOT NULL AND review_score IS NOT NULL
GROUP BY 1
ORDER BY 1;

-- Q7. Seller concentration: share of revenue from the top 10% of sellers
WITH seller_rev AS (
    SELECT seller_id, SUM(price) AS revenue
    FROM fact_order_items
    WHERE is_valid_order = 1
    GROUP BY seller_id
),
ranked AS (
    SELECT revenue,
           ROW_NUMBER() OVER (ORDER BY revenue DESC) AS rn,
           COUNT(*) OVER ()                          AS n
    FROM seller_rev
)
SELECT COUNT(*)                                                    AS top_sellers,
       ROUND(SUM(revenue) * 100.0 / (SELECT SUM(revenue) FROM seller_rev), 1) AS pct_of_revenue
FROM ranked
WHERE rn <= n * 0.10;

-- Q8. Repeat customers (use customer_unique_id, not customer_id)
WITH per_customer AS (
    SELECT customer_unique_id, COUNT(*) AS orders
    FROM fact_orders
    WHERE is_valid_order = 1
    GROUP BY customer_unique_id
)
SELECT COUNT(*)                                          AS customers,
       SUM(CASE WHEN orders > 1 THEN 1 ELSE 0 END)       AS repeat_customers,
       ROUND(AVG(CASE WHEN orders > 1 THEN 1.0 ELSE 0 END) * 100, 2) AS repeat_rate_pct
FROM per_customer;

-- Q9. Payment methods (main method per order) and installments
SELECT main_payment_type,
       COUNT(*)                                        AS orders,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 1) AS share_pct,
       ROUND(AVG(max_installments), 2)                 AS avg_installments,
       ROUND(AVG(total_payment), 0)                    AS avg_payment
FROM fact_orders
WHERE main_payment_type IS NOT NULL
GROUP BY main_payment_type
ORDER BY orders DESC;

-- Q10. Seller scorecard: high-revenue sellers with weak review scores (min 100 orders)
WITH seller_orders AS (
    SELECT i.seller_id,
           COUNT(DISTINCT i.order_id) AS orders,
           SUM(i.price)               AS revenue
    FROM fact_order_items i
    WHERE i.is_valid_order = 1
    GROUP BY i.seller_id
),
seller_quality AS (
    SELECT DISTINCT i.seller_id, o.order_id, o.review_score, o.is_late
    FROM fact_order_items i
    JOIN fact_orders o ON o.order_id = i.order_id
    WHERE o.is_delivered = 1
)
SELECT so.seller_id, s.state, so.orders,
       ROUND(so.revenue, 0)                 AS revenue,
       ROUND(AVG(q.review_score), 2)        AS avg_review_score,
       ROUND(AVG(q.is_late) * 100, 1)       AS late_pct
FROM seller_orders so
JOIN dim_sellers s     ON s.seller_id = so.seller_id
JOIN seller_quality q  ON q.seller_id = so.seller_id
WHERE so.orders >= 100
GROUP BY so.seller_id, s.state, so.orders, so.revenue
ORDER BY avg_review_score ASC, so.revenue DESC
LIMIT 10;

-- Q11. Cohort-style: first-order month vs whether the customer ever reordered
WITH first_order AS (
    SELECT o.customer_unique_id, d.`year_month` AS cohort_month
    FROM fact_orders o
    JOIN dim_date d ON d.date = o.purchase_date
    WHERE o.is_valid_order = 1 AND o.customer_order_number = 1
      AND d.in_analysis_window = 1
),
reorders AS (
    SELECT DISTINCT customer_unique_id FROM fact_orders WHERE customer_order_number = 2
)
SELECT f.cohort_month,
       COUNT(*) AS new_customers,
       SUM(CASE WHEN r.customer_unique_id IS NOT NULL THEN 1 ELSE 0 END) AS reordered,
       ROUND(AVG(CASE WHEN r.customer_unique_id IS NOT NULL THEN 1.0 ELSE 0 END) * 100, 2) AS reorder_pct
FROM first_order f
LEFT JOIN reorders r ON r.customer_unique_id = f.customer_unique_id
GROUP BY f.cohort_month
ORDER BY f.cohort_month;
