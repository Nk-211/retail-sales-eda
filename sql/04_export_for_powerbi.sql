-- 04_export_for_powerbi.sql
-- Export the star schema to CSV so the Power BI model can be built without
-- a database connection. Booleans are written as TRUE/FALSE so Power BI
-- types them correctly. Run from the repository root:
--   psql -d superstore -f sql/04_export_for_powerbi.sql

SET search_path TO retail;

\copy (SELECT date_key, full_date, year, quarter, month, month_name, month_start, day_of_week, CASE WHEN is_weekend THEN 'TRUE' ELSE 'FALSE' END AS is_weekend FROM dim_date ORDER BY date_key) TO 'data/processed/dim_date.csv'      WITH (FORMAT csv, HEADER)
\copy dim_customer  TO 'data/processed/dim_customer.csv'  WITH (FORMAT csv, HEADER)
\copy dim_product   TO 'data/processed/dim_product.csv'   WITH (FORMAT csv, HEADER)
\copy dim_geography TO 'data/processed/dim_geography.csv' WITH (FORMAT csv, HEADER)
\copy dim_ship_mode TO 'data/processed/dim_ship_mode.csv' WITH (FORMAT csv, HEADER)
\copy (SELECT row_id, order_id, order_date_key, ship_date_key, customer_key, product_key, geography_key, ship_mode_key, sales, quantity, discount, profit, ship_days, CASE WHEN is_returned THEN 'TRUE' ELSE 'FALSE' END AS is_returned FROM fact_sales ORDER BY row_id) TO 'data/processed/fact_sales.csv'    WITH (FORMAT csv, HEADER)
