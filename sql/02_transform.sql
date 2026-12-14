-- 02_transform.sql
-- Staging -> star schema. Run after the staging tables are loaded
-- (src/etl_load.py does both steps).

SET search_path TO retail;

-- Typed, cleaned view of the orders worksheet
CREATE OR REPLACE VIEW v_orders_clean AS
SELECT
    row_id::INTEGER                         AS row_id,
    TRIM(order_id)                          AS order_id,
    TO_DATE(order_date, 'MM/DD/YYYY')       AS order_date,
    TO_DATE(ship_date,  'MM/DD/YYYY')       AS ship_date,
    TRIM(ship_mode)                         AS ship_mode,
    TRIM(customer_id)                       AS customer_id,
    TRIM(customer_name)                     AS customer_name,
    TRIM(segment)                           AS segment,
    TRIM(country)                           AS country,
    TRIM(city)                              AS city,
    TRIM(state)                             AS state,
    -- postal codes arrive as e.g. "42420" or "42420.0"; keep 5-digit text
    NULLIF(LPAD(SPLIT_PART(postal_code, '.', 1), 5, '0'), '00000') AS postal_code,
    TRIM(region)                            AS region,
    TRIM(product_id)                        AS product_id,
    TRIM(category)                          AS category,
    TRIM(sub_category)                      AS sub_category,
    TRIM(product_name)                      AS product_name,
    sales::NUMERIC                          AS sales,
    quantity::NUMERIC::INTEGER              AS quantity,
    discount::NUMERIC                       AS discount,
    profit::NUMERIC                         AS profit
FROM stg_superstore
WHERE NULLIF(sales, '') IS NOT NULL;

-- dim_date: one row per calendar day across the order and ship date range
INSERT INTO dim_date
SELECT
    TO_CHAR(d, 'YYYYMMDD')::INTEGER,
    d::DATE,
    EXTRACT(YEAR    FROM d),
    EXTRACT(QUARTER FROM d),
    EXTRACT(MONTH   FROM d),
    TO_CHAR(d, 'FMMonth'),
    DATE_TRUNC('month', d)::DATE,
    TO_CHAR(d, 'FMDay'),
    EXTRACT(ISODOW FROM d) IN (6, 7)
FROM GENERATE_SERIES(
        (SELECT DATE_TRUNC('year', MIN(order_date)) FROM v_orders_clean),
        (SELECT MAX(ship_date) FROM v_orders_clean),
        INTERVAL '1 day') AS d;

INSERT INTO dim_customer (customer_id, customer_name, segment)
SELECT DISTINCT customer_id, customer_name, segment
FROM v_orders_clean
ORDER BY customer_id;

INSERT INTO dim_product (product_id, product_name, category, sub_category)
SELECT DISTINCT product_id, product_name, category, sub_category
FROM v_orders_clean
ORDER BY product_id, product_name;

INSERT INTO dim_geography (country, region, regional_manager, state, city, postal_code)
SELECT DISTINCT o.country, o.region, p.person, o.state, o.city, o.postal_code
FROM v_orders_clean o
LEFT JOIN stg_people p ON p.region = o.region
ORDER BY o.region, o.state, o.city;

INSERT INTO dim_ship_mode (ship_mode)
SELECT DISTINCT ship_mode FROM v_orders_clean ORDER BY ship_mode;

INSERT INTO fact_sales
SELECT
    o.row_id,
    o.order_id,
    TO_CHAR(o.order_date, 'YYYYMMDD')::INTEGER,
    TO_CHAR(o.ship_date,  'YYYYMMDD')::INTEGER,
    c.customer_key,
    p.product_key,
    g.geography_key,
    s.ship_mode_key,
    o.sales,
    o.quantity,
    o.discount,
    o.profit,
    o.ship_date - o.order_date,
    o.order_id IN (SELECT order_id FROM stg_returns)
FROM v_orders_clean o
JOIN dim_customer  c ON c.customer_id = o.customer_id
JOIN dim_product   p ON p.product_id = o.product_id AND p.product_name = o.product_name
JOIN dim_geography g ON g.region = o.region AND g.state = o.state AND g.city = o.city
                    AND g.postal_code IS NOT DISTINCT FROM o.postal_code
JOIN dim_ship_mode s ON s.ship_mode = o.ship_mode;

-- Reconciliation: fact totals must match the cleaned source exactly
DO $$
DECLARE
    src_rows INTEGER; fact_rows INTEGER; src_sales NUMERIC; fact_sales_total NUMERIC;
BEGIN
    SELECT COUNT(*), SUM(sales) INTO src_rows, src_sales FROM v_orders_clean;
    SELECT COUNT(*), SUM(sales) INTO fact_rows, fact_sales_total FROM fact_sales;
    IF src_rows <> fact_rows OR src_sales <> fact_sales_total THEN
        RAISE EXCEPTION 'Reconciliation failed: % source rows vs % fact rows', src_rows, fact_rows;
    END IF;
    RAISE NOTICE 'Reconciled % rows, sales total %', fact_rows, ROUND(fact_sales_total, 2);
END $$;
