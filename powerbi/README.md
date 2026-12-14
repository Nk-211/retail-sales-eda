# Power BI dashboard: build guide

Everything needed to build the Superstore dashboard in Power BI Desktop (Windows) from the star schema in this repo. When it is built, save it here as `powerbi/superstore_dashboard.pbix` and add screenshots to `outputs/figures/`.

## 1. Load the data

**Option A, CSV (no database needed).** *Get data > Text/CSV* and load the six files in `data/processed/`:

| Table | Role | Key |
|---|---|---|
| `fact_sales` | Fact, one row per order line | `row_id` |
| `dim_date` | Calendar | `date_key` (YYYYMMDD) |
| `dim_customer` | Customer and segment | `customer_key` |
| `dim_product` | Product, sub-category, category | `product_key` |
| `dim_geography` | Region, regional manager, state, city | `geography_key` |
| `dim_ship_mode` | Ship mode | `ship_mode_key` |

**Option B, PostgreSQL.** Run `python src/etl_load.py`, then *Get data > PostgreSQL database*, server `localhost`, database `superstore`, and pick the tables in schema `retail`.

In Power Query, check the types: `full_date` and `month_start` as Date, `sales` and `profit` as Fixed decimal, `discount` as Decimal, `is_returned` and `is_weekend` as True/False.

## 2. Model (star schema)

Create these relationships in Model view, all **many-to-one, single direction** from the fact to the dimension:

| From (many) | To (one) | Active |
|---|---|---|
| `fact_sales[order_date_key]` | `dim_date[date_key]` | Yes |
| `fact_sales[ship_date_key]` | `dim_date[date_key]` | No (use with `USERELATIONSHIP`) |
| `fact_sales[customer_key]` | `dim_customer[customer_key]` | Yes |
| `fact_sales[product_key]` | `dim_product[product_key]` | Yes |
| `fact_sales[geography_key]` | `dim_geography[geography_key]` | Yes |
| `fact_sales[ship_mode_key]` | `dim_ship_mode[ship_mode_key]` | Yes |

Then:

- Mark `dim_date` as a date table (*Table tools > Mark as date table*, column `full_date`).
- Sort `dim_date[month_name]` by `dim_date[month]`.
- Set `dim_geography[state]` data category to *State or Province* and `country` to *Country* so the map works.
- Hide the key columns in report view.
- Create an empty table called `_Measures` to hold the measures below.

Add one calculated column to `fact_sales` for the discount bands:

```dax
Discount Band =
SWITCH (
    TRUE (),
    fact_sales[discount] = 0, "1. None",
    fact_sales[discount] <= 0.2, "2. 1–20%",
    fact_sales[discount] < 0.5, "3. 21–49%",
    "4. 50%+"
)
```

## 3. DAX measures

```dax
Total Sales = SUM ( fact_sales[sales] )

Total Profit = SUM ( fact_sales[profit] )

Profit Margin % = DIVIDE ( [Total Profit], [Total Sales] )

Orders = DISTINCTCOUNT ( fact_sales[order_id] )

Customers = DISTINCTCOUNT ( fact_sales[customer_key] )

Average Order Value = DIVIDE ( [Total Sales], [Orders] )

Average Discount % = AVERAGE ( fact_sales[discount] )

Sales PY =
CALCULATE ( [Total Sales], SAMEPERIODLASTYEAR ( dim_date[full_date] ) )

Sales YoY % = DIVIDE ( [Total Sales] - [Sales PY], [Sales PY] )

Sales YTD = TOTALYTD ( [Total Sales], dim_date[full_date] )

Profit YTD = TOTALYTD ( [Total Profit], dim_date[full_date] )

Deep Discount Lines =
CALCULATE ( COUNTROWS ( fact_sales ), fact_sales[discount] >= 0.3 )

Deep Discount Share % = DIVIDE ( [Deep Discount Lines], COUNTROWS ( fact_sales ) )

Profit Lost to Deep Discounts =
- CALCULATE ( [Total Profit], fact_sales[discount] >= 0.3 )

Return Rate % =
DIVIDE (
    CALCULATE ( COUNTROWS ( fact_sales ), fact_sales[is_returned] = TRUE () ),
    COUNTROWS ( fact_sales )
)

Sales by Ship Date =
CALCULATE (
    [Total Sales],
    USERELATIONSHIP ( fact_sales[ship_date_key], dim_date[date_key] )
)

Top 20% Customer Share % =
VAR CustomerSales =
    ADDCOLUMNS ( VALUES ( dim_customer[customer_key] ), "@sales", [Total Sales] )
VAR TopN = ROUNDUP ( COUNTROWS ( CustomerSales ) * 0.2, 0 )
VAR TopSales = SUMX ( TOPN ( TopN, CustomerSales, [@sales], DESC ), [@sales] )
RETURN DIVIDE ( TopSales, [Total Sales] )
```

Format `Total Sales`, `Total Profit`, `Sales YTD`, `Profit Lost to Deep Discounts` as currency with no decimals, and the `%` measures as percentages with one decimal.

### Values to check against

With no filters applied, the measures should match the SQL in `sql/03_analysis.sql`:

| Measure | Expected |
|---|---|
| Total Sales | $2,297,201 |
| Total Profit | $286,397 |
| Profit Margin % | 12.5% |
| Orders | 5,009 |
| Customers | 793 |
| Deep Discount Lines | 1,393 |
| Profit Lost to Deep Discounts | $135,376 |
| Top 20% Customer Share % | 48.1% |
| Sales YoY % (2018) | 20.4% |

## 4. Report pages

Keep one colour for profit (blue) and one for loss (red) across every page, and put the slicers in one row along the top.

### Page 1: Executive overview

- **Slicers:** Year, Region, Segment, Category.
- **KPI cards:** Total Sales, Total Profit, Profit Margin %, Orders, Sales YoY %.
- **Line chart:** Total Sales by `dim_date[month_start]`.
- **Bar chart:** Total Profit by `sub_category`, sorted ascending, with conditional formatting red below zero.
- **Matrix:** Region > State with Total Sales, Total Profit, Profit Margin %.

### Page 2: Discounts and margin

- **KPI cards:** Average Discount %, Deep Discount Share %, Profit Lost to Deep Discounts.
- **Column chart:** Total Profit by `Discount Band`.
- **Scatter chart:** one dot per `state`, x = Average Discount %, y = Total Profit, size = Total Sales.
- **Filled map:** Total Profit by `state`, diverging colours (red to blue, centre at 0).
- **Table:** sub-category with Total Profit, Profit Margin %, Average Discount %.

### Page 3 (optional): Customers and returns

- **Card:** Top 20% Customer Share %, Return Rate %.
- **Bar chart:** top 10 customers by Total Sales.
- **Column chart:** Return Rate % by category.

## 5. Publish

1. Save as `powerbi/superstore_dashboard.pbix` and commit it.
2. Export a PNG of each page (*File > Export > Export to PDF*, or a screenshot) into `outputs/figures/` as `powerbi_overview.png` and `powerbi_discounts.png`, then add them to the main README.
3. Optional: publish to the Power BI Service and add the link to the README. Only use *Publish to web* if you are happy for the report to be fully public.
