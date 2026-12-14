# Retail Profitability Analysis: Where Discounting Destroys Margin

**Business question:** a US office-supplies retailer grew sales by about 50% in four years, but kept only 12.5 cents of profit per dollar. Where is it losing money, and what should it change?

**Answer:** discounts above 20%. Order lines discounted 30% or more lost **$135K**, enough to cut total profit by almost a third. The four states that lose money (Texas, Ohio, Pennsylvania, Illinois) sell the same product mix as everywhere else, but discount five times harder. Capping discounts at about 20%, starting in those states, is the single biggest profit lever.

**Tools:** Python (Pandas, Matplotlib, Seaborn) · SQL (PostgreSQL: CTEs, window functions) · star schema data model · ETL · Power BI / DAX

![Profit by discount band](outputs/figures/01_profit_by_discount.png)

## Key insights and recommendations

| # | Insight | Recommendation |
|---|---|---|
| 1 | **Deep discounts lose money.** Lines with no discount earn a 29.5% margin, 1–20% still earns 11.9%, but 21–49% runs at −16% and 50%+ at −79%. Lines at 30%+ discount are 14% of the business and lost $135,376. | Cap discounts at about 20% and require approval above it. |
| 2 | **Loss-making states are the heavy discounters.** Texas (−$25.7K), Ohio, Pennsylvania and Illinois average 33–39% discount, against 6–7% in California and New York. Their product mix is the same as other states (about 21% Furniture in both). | Review discount policy in the Central and East regions first. |
| 3 | **Three sub-categories lose money.** Tables (−$17.7K) and Bookcases lose money under heavy discounting (26% and 21% average). Supplies loses money at only 8% average discount, which points to pricing or cost instead. | Reprice Tables and Bookcases; review supplier cost on Supplies. |
| 4 | **Sales are seasonal.** November and December are the peak months, with a second peak in September and a trough in January and February. | Plan stock and staffing ahead of Q4. |
| 5 | **Revenue is concentrated.** The top 20% of customers generate 48% of sales, and 98% of customers order more than once. | Protect top accounts with a retention programme. |

![The states that lose money are the heaviest discounters](outputs/figures/02_state_discount_vs_profit.png)

<details>
<summary>More charts</summary>

![Profit by sub-category](outputs/figures/03_subcategory_profit.png)

![Monthly sales](outputs/figures/04_monthly_sales.png)

</details>

## How the analysis was done

1. **Data cleaning (Python).** The raw file stacks three worksheets (Orders, People, Returns), so 806 non-order rows were removed, leaving 9,994 order lines. Dates were parsed, duplicates and missing values checked (only 11 missing postal codes, not used), and margin and shipping-time features added.
2. **Exploratory analysis (Python).** Trend and seasonality, category and product performance, region and state, discount impact, correlation and outliers, customer concentration and shipping. See the [notebook](notebooks/retail_sales_eda.ipynb).
3. **Data model and ETL (SQL).** [`src/etl_load.py`](src/etl_load.py) splits the raw file, loads it into PostgreSQL staging tables, and [`sql/02_transform.sql`](sql/02_transform.sql) builds a star schema and reconciles row counts and sales totals against the source.
4. **Business questions in SQL.** [`sql/03_analysis.sql`](sql/03_analysis.sql) answers 12 questions with CTEs, `CASE` bands and window functions (`LAG`, `RANK`, `NTILE`, running totals). Every figure matches the Python results.
5. **Dashboard (Power BI).** [`powerbi/README.md`](powerbi/README.md) holds the data model, DAX measures and page layout for a two-page dashboard built on the same star schema.

### Star schema

```mermaid
erDiagram
    fact_sales }o--|| dim_date : "order_date_key"
    fact_sales }o--|| dim_customer : "customer_key"
    fact_sales }o--|| dim_product : "product_key"
    fact_sales }o--|| dim_geography : "geography_key"
    fact_sales }o--|| dim_ship_mode : "ship_mode_key"
    fact_sales {
        int row_id PK
        text order_id
        int order_date_key FK
        int ship_date_key FK
        numeric sales
        int quantity
        numeric discount
        numeric profit
        int ship_days
        bool is_returned
    }
    dim_date {
        int date_key PK
        date full_date
        int year
        int quarter
        int month
    }
    dim_customer {
        int customer_key PK
        text customer_id
        text customer_name
        text segment
    }
    dim_product {
        int product_key PK
        text product_id
        text product_name
        text category
        text sub_category
    }
    dim_geography {
        int geography_key PK
        text region
        text regional_manager
        text state
        text city
    }
    dim_ship_mode {
        int ship_mode_key PK
        text ship_mode
    }
```

Grain: one row per order line. `ship_date_key` is a second, inactive link to `dim_date`.

### Sample query: are the loss-making states the heavy discounters?

```sql
WITH state_perf AS (
    SELECT g.state,
           SUM(f.profit)                                         AS profit,
           AVG(f.discount)                                       AS avg_discount,
           AVG(CASE WHEN f.discount >= 0.3 THEN 1.0 ELSE 0 END)  AS deep_discount_share
    FROM retail.fact_sales f
    JOIN retail.dim_geography g ON g.geography_key = f.geography_key
    GROUP BY g.state
)
SELECT state,
       ROUND(profit)                        AS profit,
       ROUND(100 * avg_discount)            AS avg_discount_pct,
       ROUND(100 * deep_discount_share)     AS lines_at_30pct_plus_pct
FROM state_perf
WHERE profit < -10000 OR profit > 30000
ORDER BY profit;
```

| state | profit | avg_discount_pct | lines_at_30pct_plus_pct |
|---|---|---|---|
| Texas | −25,729 | 37 | 42 |
| Ohio | −16,971 | 32 | 38 |
| Pennsylvania | −15,560 | 33 | 40 |
| Illinois | −12,608 | 39 | 46 |
| Washington | 33,403 | 6 | 0 |
| New York | 74,039 | 6 | 2 |
| California | 76,381 | 7 | 0 |

## Run it yourself

```bash
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt

# Python analysis and charts
jupyter lab notebooks/retail_sales_eda.ipynb
python src/make_figures.py

# SQL (needs PostgreSQL 15+)
createdb superstore
python src/etl_load.py                       # or pass a connection string
psql -d superstore -f sql/03_analysis.sql
psql -d superstore -f sql/04_export_for_powerbi.sql   # refresh data/processed/*.csv
```

## Repository structure

```
data/raw/superstore.csv        source data (Orders, People and Returns worksheets stacked)
data/processed/*.csv           star schema tables exported for Power BI
notebooks/retail_sales_eda.ipynb   full analysis: load > clean > engineer > analyse > recommend
src/etl_load.py                extract, load to PostgreSQL staging, build star schema
src/make_figures.py            README charts
sql/01_schema.sql              staging, dimension and fact tables
sql/02_transform.sql           staging to star schema, with reconciliation check
sql/03_analysis.sql            12 business questions
sql/04_export_for_powerbi.sql  CSV export of the model
powerbi/README.md              Power BI model, DAX measures and page layout
outputs/figures/               charts used in this README
```

## Data and limitations

- **Source:** the Superstore sample dataset published by Tableau and widely mirrored on Kaggle. Fictional US retail orders, 2015–2018; amounts in US dollars.
- Four years of one retailer, with no cost-of-goods, marketing or stock data.
- The discount findings are associations, not proof of cause: some deep discounts may be clearance of items that were already unprofitable.
