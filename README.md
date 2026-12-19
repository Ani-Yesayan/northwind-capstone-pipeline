# Northwind End-to-End Enterprise Analytics Pipeline

Python ETL → MySQL staging (`stg`) → idempotent star-schema warehouse (`dw`) → statistical analysis → Power BI executive dashboard.

**Stack:** Python 3.10+, pandas, SQLAlchemy/PyMySQL, MySQL 8, SciPy/statsmodels, Jupyter, Power BI Desktop.

## Architecture
```
GitHub CSVs (11 files) ──extract──▶ data/raw/raw_*.csv ──load 1:1──▶ stg.* (11 tables)
                                                                      │  04_upsert_dimensions.sql
                                                                      │  05_upsert_fact_sales.sql   (INSERT … ON DUPLICATE KEY UPDATE)
                                                                      ▼
                          dw.dim_customer · dim_product · dim_employee · dim_shipper · dim_date ──▶ dw.fact_sales
                                                                      │
                              notebooks/statistical_analysis.ipynb ◀──┴──▶ reports/northwind_executive_dashboard.pbix
```
> In MySQL a *schema* and a *database* are the same thing, so `stg` and `dw` are two physically separate MySQL schemas on the same server.

### Star schema
```mermaid
erDiagram
  dim_customer ||--o{ fact_sales : customer_key
  dim_product  ||--o{ fact_sales : product_key
  dim_employee ||--o{ fact_sales : employee_key
  dim_shipper  ||--o{ fact_sales : shipper_key
  dim_date     ||--o{ fact_sales : "order / required / shipped date_key"
```
* **Grain of `fact_sales`:** one row per order line (`order_id`, `product_id` – unique key).
* **Measures:** `quantity, unit_price, discount, gross_amount, discount_amount, net_amount, freight_allocated` (order freight split by each line's share of order value), `days_to_ship, days_late, is_late`.
* **`dim_product`** flattens products + categories + suppliers; **`dim_employee`** adds manager and sales region (from territories/regions).
* **`dim_date`** is generated inside the database (no source data) from **1990-01-01 to 9999-12-31** (2.9 M rows) with year, quarter, month, ISO week, day name, weekend/month-end/leap flags and fiscal year/quarter/period (fiscal year starts 1 July).

### Idempotency
* Staging is `TRUNCATE` + reload; dimensions and fact use `INSERT … SELECT … ON DUPLICATE KEY UPDATE` on the business key (`customer_id`, `product_id`, …, `(order_id, product_id)`), so surrogate keys are stable and re-runs never create duplicates.
* Fact rows are built with `INNER JOIN`s to the dimensions and FK constraints enforce no orphans.
* `python run_pipeline.py --verify-idempotency` re-loads and compares `CHECKSUM TABLE` before/after (passes), and validation checks row-count and revenue reconciliation with staging.

## Setup
```bash
git clone https://github.com/Ani-Yesayan/northwind-capstone-pipeline.git
cd northwind-capstone-pipeline
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt
copy .env.example .env
python run_pipeline.py --verify-idempotency
jupyter notebook notebooks/statistical_analysis.ipynb
```
Open `.env` and set `DB_PASSWORD` to your MySQL password (MySQL 8 must be running). On Mac/Linux use `source .venv/bin/activate` and `cp .env.example .env`. The first run takes about 45 seconds because of the date dimension; later runs take about 1 second.

`--refresh-raw` re-downloads the CSVs. Raw CSVs are already committed in `data/raw/`.

## Repository layout
```
sql/01..05_*.sql   DDL + upserts          src/   config, db_connector, stage_raw_data, transform_warehouse
run_pipeline.py    master entry point     notebooks/statistical_analysis.ipynb
reports/           .pbix, .pbip, theme    docs/POWERBI_GUIDE.md
```

## Statistical insights & business recommendations (α = 0.05)
| Question | Result | Recommendation |
|---|---|---|
| Do discounts increase quantity? | Discounted lines sell 27.1 vs 21.7 units (+5.4, 95% CI 3.7–7.1; Welch p≈6e-10, Cohen's d 0.29) | Keep discounting as a volume lever |
| Does a deeper discount sell more? | No – tiers 5–25 % show no difference (Kruskal-Wallis p=0.29) | Standardise on the 5 % tier; pilot to protect margin |
| Does line value differ by category? | Yes (ANOVA p≈2e-8, Kruskal p≈1e-15) but small (η²=0.023); Meat/Poultry & Produce high, Seafood low | Prioritise stock of high-value categories; bundle Seafood/Beverages |
| Is lateness a shipper problem? | No – late rate 3.6–5.1 %, χ² p=0.68 (overall 4.6 %) | Look at internal order-to-ship lead time, not carriers |
| What drives freight? | Order value: log-log elasticity 0.94 (CI 0.89–1.00), R²=0.58; shipper not significant | Negotiate volume-based freight rates / free-shipping threshold |

Caveats: observational data; 1998 covers only Jan–May; no cost/margin data; few late orders (9–16 per shipper) limit power.

## Power BI
See `docs/POWERBI_GUIDE.md` for connection, model, DAX/M functions, pages and theme. Files: `reports/northwind_executive_dashboard.pbix`, `.pbip` project (TMDL + PBIR), `custom_theme_northwind_dashboard.json`.

### Dashboard preview

**Executive Summary**: KPI cards, monthly revenue with outlier highlight and dynamic title, metric switcher (field parameter), year and shipper slicers.

![Executive Summary](docs/dashboard_executive_summary.png)

**Customers**: Top 10 customers with drill-through to the Customer Detail page.

![Customers](docs/dashboard_customers.png)

**Interactivity**: filtering by year updates the title and cards, and hovering shows a tooltip page.

![Tooltip and year filter](docs/dashboard_tooltip_1997.png)

### Limitations and notes

- The data is observational (Northwind sample data, July 1996 to May 1998), so the tests show association, not cause. 1998 covers only January to May, so it must not be compared with full years.
- There is no cost or margin data, so the discount recommendation should be tested with a pilot before it is adopted.
- Only 9 to 16 orders per shipper were late, so the shipper test has limited statistical power.
- `dim_date` is generated up to 9999-12-31 in the database, but Power BI loads only years up to 2030 to keep the report fast.
- The staging tables keep the CSV column names and values; only the natural data types (int, decimal, datetime) are applied.
  
## Data source
Northwind sample data (CSV export) from the `graphql-compose-examples` GitHub repository.
