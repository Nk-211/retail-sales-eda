-- 03_analysis.sql
-- Business questions answered against the star schema.
-- Each query reproduces a figure from the notebook, so the SQL and Python
-- results cross-check each other.
--
-- Run:  psql -d superstore -f sql/03_analysis.sql

SET search_path TO retail;
\pset footer off

-- Q1. Headline KPIs -------------------------------------------------------
\echo '\nQ1. Headline KPIs'
SELECT
    ROUND(SUM(sales))                           AS total_sales,
    ROUND(SUM(profit))                          AS total_profit,
    ROUND(100 * SUM(profit) / SUM(sales), 1)    AS margin_pct,
    COUNT(DISTINCT order_id)                    AS orders,
    COUNT(DISTINCT customer_key)                AS customers
FROM fact_sales;

-- Q2. Year-on-year growth (window function: LAG) --------------------------
\echo '\nQ2. Sales, profit and year-on-year growth'
WITH yearly AS (
    SELECT d.year, SUM(f.sales) AS sales, SUM(f.profit) AS profit
    FROM fact_sales f
    JOIN dim_date d ON d.date_key = f.order_date_key
    GROUP BY d.year
)
SELECT
    year,
    ROUND(sales)                                                     AS sales,
    ROUND(profit)                                                    AS profit,
    ROUND(100 * profit / sales, 1)                                   AS margin_pct,
    ROUND(100 * (sales / LAG(sales) OVER (ORDER BY year) - 1), 1)    AS sales_growth_pct
FROM yearly
ORDER BY year;

-- Q3. Seasonality: average sales by calendar month ------------------------
\echo '\nQ3. Average sales per calendar month (across 4 years)'
SELECT
    d.month,
    d.month_name,
    ROUND(SUM(f.sales) / COUNT(DISTINCT d.year))                     AS avg_sales_per_year,
    RANK() OVER (ORDER BY SUM(f.sales) DESC)                         AS sales_rank
FROM fact_sales f
JOIN dim_date d ON d.date_key = f.order_date_key
GROUP BY d.month, d.month_name
ORDER BY d.month;

-- Q4. Category and sub-category profitability -----------------------------
\echo '\nQ4. Profit by sub-category, worst first'
SELECT
    p.category,
    p.sub_category,
    ROUND(SUM(f.sales))                          AS sales,
    ROUND(SUM(f.profit))                         AS profit,
    ROUND(100 * SUM(f.profit) / SUM(f.sales), 1) AS margin_pct,
    ROUND(100 * AVG(f.discount), 1)              AS avg_discount_pct
FROM fact_sales f
JOIN dim_product p ON p.product_key = f.product_key
GROUP BY p.category, p.sub_category
ORDER BY profit
LIMIT 8;

-- Q5. Profit by discount band (CASE) --------------------------------------
\echo '\nQ5. Profit by discount band'
SELECT
    CASE
        WHEN discount = 0    THEN '1. None'
        WHEN discount <= 0.2 THEN '2. 1-20%'
        WHEN discount < 0.5  THEN '3. 21-49%'
        ELSE                      '4. 50%+'
    END                                           AS discount_band,
    COUNT(*)                                      AS order_lines,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS share_of_lines_pct,
    ROUND(SUM(profit))                            AS profit,
    ROUND(100 * SUM(profit) / SUM(sales), 1)      AS margin_pct
FROM fact_sales
GROUP BY 1
ORDER BY 1;

-- Q6. Cost of deep discounting --------------------------------------------
\echo '\nQ6. Order lines at 30%+ discount'
SELECT
    COUNT(*)                                            AS order_lines,
    ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM fact_sales), 0) AS share_pct,
    ROUND(-SUM(profit))                                 AS profit_lost
FROM fact_sales
WHERE discount >= 0.3;

-- Q7. Are loss-making states the heavy discounters? -----------------------
\echo '\nQ7. States ranked by profit, with discount behaviour'
WITH state_perf AS (
    SELECT
        g.region,
        g.state,
        SUM(f.sales)                                          AS sales,
        SUM(f.profit)                                         AS profit,
        AVG(f.discount)                                       AS avg_discount,
        AVG(CASE WHEN f.discount >= 0.3 THEN 1.0 ELSE 0 END)  AS deep_discount_share
    FROM fact_sales f
    JOIN dim_geography g ON g.geography_key = f.geography_key
    GROUP BY g.region, g.state
)
SELECT
    region,
    state,
    ROUND(profit)                           AS profit,
    ROUND(100 * avg_discount, 0)            AS avg_discount_pct,
    ROUND(100 * deep_discount_share, 0)     AS lines_at_30pct_plus_pct
FROM state_perf
WHERE profit < -10000 OR profit > 30000
ORDER BY profit;

-- Q8. Regional performance and managers -----------------------------------
\echo '\nQ8. Region performance'
SELECT
    g.region,
    g.regional_manager,
    ROUND(SUM(f.sales))                          AS sales,
    ROUND(SUM(f.profit))                         AS profit,
    ROUND(100 * SUM(f.profit) / SUM(f.sales), 1) AS margin_pct
FROM fact_sales f
JOIN dim_geography g ON g.geography_key = f.geography_key
GROUP BY g.region, g.regional_manager
ORDER BY profit DESC;

-- Q9. Customer concentration: share of sales from the top 20% -------------
\echo '\nQ9. Customer concentration (NTILE)'
WITH customer_sales AS (
    SELECT customer_key, SUM(sales) AS sales
    FROM fact_sales
    GROUP BY customer_key
), ranked AS (
    SELECT sales, NTILE(5) OVER (ORDER BY sales DESC) AS quintile
    FROM customer_sales
)
SELECT
    quintile,
    COUNT(*)                                             AS customers,
    ROUND(SUM(sales))                                    AS sales,
    ROUND(100 * SUM(sales) / SUM(SUM(sales)) OVER (), 1) AS share_of_sales_pct
FROM ranked
GROUP BY quintile
ORDER BY quintile;

-- Q10. Top 3 products by profit inside each category (RANK + PARTITION) ---
\echo '\nQ10. Top 3 products by profit in each category'
WITH product_profit AS (
    SELECT
        p.category,
        p.product_name,
        SUM(f.profit) AS profit,
        RANK() OVER (PARTITION BY p.category ORDER BY SUM(f.profit) DESC) AS rnk
    FROM fact_sales f
    JOIN dim_product p ON p.product_key = f.product_key
    GROUP BY p.category, p.product_name
)
SELECT category, rnk, LEFT(product_name, 60) AS product_name, ROUND(profit) AS profit
FROM product_profit
WHERE rnk <= 3
ORDER BY category, rnk;

-- Q11. Monthly running total of sales within each year --------------------
\echo '\nQ11. Year-to-date sales by month, 2018'
SELECT
    d.month_start,
    ROUND(SUM(f.sales))                                                  AS month_sales,
    ROUND(SUM(SUM(f.sales)) OVER (PARTITION BY d.year ORDER BY d.month_start)) AS ytd_sales
FROM fact_sales f
JOIN dim_date d ON d.date_key = f.order_date_key
WHERE d.year = 2018
GROUP BY d.year, d.month_start
ORDER BY d.month_start;

-- Q12. Returns by category -------------------------------------------------
\echo '\nQ12. Returned order lines by category'
SELECT
    p.category,
    COUNT(*) FILTER (WHERE f.is_returned)                           AS returned_lines,
    ROUND(100.0 * COUNT(*) FILTER (WHERE f.is_returned) / COUNT(*), 1) AS return_rate_pct,
    ROUND(SUM(f.sales) FILTER (WHERE f.is_returned))               AS returned_sales
FROM fact_sales f
JOIN dim_product p ON p.product_key = f.product_key
GROUP BY p.category
ORDER BY return_rate_pct DESC;
