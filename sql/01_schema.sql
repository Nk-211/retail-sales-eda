-- 01_schema.sql
-- Star schema for the Superstore orders data (PostgreSQL 15+).
-- Grain of fact_sales: one row per order line (one product on one order).
--
-- Run:  psql -d superstore -f sql/01_schema.sql

DROP SCHEMA IF EXISTS retail CASCADE;
CREATE SCHEMA retail;
SET search_path TO retail;

-- Staging: the raw CSV loaded as text, exactly as it arrives -------------
CREATE TABLE stg_superstore (
    row_id         TEXT,
    order_id       TEXT,
    order_date     TEXT,
    ship_date      TEXT,
    ship_mode      TEXT,
    customer_id    TEXT,
    customer_name  TEXT,
    segment        TEXT,
    country        TEXT,
    city           TEXT,
    state          TEXT,
    postal_code    TEXT,
    region         TEXT,
    product_id     TEXT,
    category       TEXT,
    sub_category   TEXT,
    product_name   TEXT,
    sales          TEXT,
    quantity       TEXT,
    discount       TEXT,
    profit         TEXT
);

-- The source file also carries two small worksheets appended below the
-- orders: Returns (order IDs returned) and People (regional managers).
CREATE TABLE stg_returns (
    returned       TEXT,
    order_id       TEXT
);

CREATE TABLE stg_people (
    person         TEXT,
    region         TEXT
);

-- Dimensions --------------------------------------------------------------
CREATE TABLE dim_date (
    date_key       INTEGER PRIMARY KEY,          -- YYYYMMDD
    full_date      DATE    NOT NULL UNIQUE,
    year           SMALLINT NOT NULL,
    quarter        SMALLINT NOT NULL,
    month          SMALLINT NOT NULL,
    month_name     TEXT    NOT NULL,
    month_start    DATE    NOT NULL,
    day_of_week    TEXT    NOT NULL,
    is_weekend     BOOLEAN NOT NULL
);

CREATE TABLE dim_customer (
    customer_key   SERIAL PRIMARY KEY,
    customer_id    TEXT NOT NULL UNIQUE,
    customer_name  TEXT NOT NULL,
    segment        TEXT NOT NULL
);

-- Product ID is not unique in the source (a few IDs carry two product
-- names), so the dimension uses a surrogate key on the full product record.
CREATE TABLE dim_product (
    product_key    SERIAL PRIMARY KEY,
    product_id     TEXT NOT NULL,
    product_name   TEXT NOT NULL,
    category       TEXT NOT NULL,
    sub_category   TEXT NOT NULL,
    UNIQUE (product_id, product_name)
);

CREATE TABLE dim_geography (
    geography_key  SERIAL PRIMARY KEY,
    country        TEXT NOT NULL,
    region         TEXT NOT NULL,
    regional_manager TEXT,
    state          TEXT NOT NULL,
    city           TEXT NOT NULL,
    postal_code    TEXT,                          -- 11 source rows have none
    UNIQUE NULLS NOT DISTINCT (country, region, state, city, postal_code)
);

CREATE TABLE dim_ship_mode (
    ship_mode_key  SERIAL PRIMARY KEY,
    ship_mode      TEXT NOT NULL UNIQUE
);

-- Fact --------------------------------------------------------------------
CREATE TABLE fact_sales (
    row_id          INTEGER PRIMARY KEY,
    order_id        TEXT     NOT NULL,
    order_date_key  INTEGER  NOT NULL REFERENCES dim_date (date_key),
    ship_date_key   INTEGER  NOT NULL REFERENCES dim_date (date_key),
    customer_key    INTEGER  NOT NULL REFERENCES dim_customer (customer_key),
    product_key     INTEGER  NOT NULL REFERENCES dim_product (product_key),
    geography_key   INTEGER  NOT NULL REFERENCES dim_geography (geography_key),
    ship_mode_key   INTEGER  NOT NULL REFERENCES dim_ship_mode (ship_mode_key),
    sales           NUMERIC(12, 4) NOT NULL,
    quantity        INTEGER        NOT NULL,
    discount        NUMERIC(4, 2)  NOT NULL CHECK (discount BETWEEN 0 AND 1),
    profit          NUMERIC(12, 4) NOT NULL,
    ship_days       INTEGER        NOT NULL,
    is_returned     BOOLEAN        NOT NULL DEFAULT FALSE
);

CREATE INDEX ix_fact_order_date ON fact_sales (order_date_key);
CREATE INDEX ix_fact_product    ON fact_sales (product_key);
CREATE INDEX ix_fact_geography  ON fact_sales (geography_key);
CREATE INDEX ix_fact_customer   ON fact_sales (customer_key);
