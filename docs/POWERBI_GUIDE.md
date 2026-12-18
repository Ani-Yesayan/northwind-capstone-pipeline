# Power BI build guide (Step 4) — about 2–3 hours

The `.pbix` cannot be generated from code, so build it in Power BI Desktop with this guide.
Everything below (measures, M function, DAX function, theme) is copy-paste ready.

## 0. Prerequisites
* Install **MySQL Connector/NET** (Oracle, 8.x) – Power BI's MySQL connector needs it. Restart Power BI Desktop afterwards.
* Run `python run_pipeline.py` first so the `dw` schema is populated.

## 1. Connect (Get Data → MySQL database)
* Server `127.0.0.1:3306` (or your host), database **dw**, **Import** mode (recommended; see the date note below).
* Load: `dim_customer, dim_product, dim_employee, dim_shipper, dim_date, fact_sales`.
* Set decimal columns to **Fixed decimal number**.

### dim_date has 2.9 M rows (1990 → 9999) – trim it in Power Query
Transform data → `dim_date` → filter `year` ≤ 2030 (the filter folds into the SQL query). The warehouse keeps the full range; the report only needs the used window.

## 2. Model (Model view) – 1-to-many, single direction, dimension → fact
| From (one) | To (many) | State |
|---|---|---|
| dim_customer[customer_key] | fact_sales[customer_key] | active |
| dim_product[product_key] | fact_sales[product_key] | active |
| dim_employee[employee_key] | fact_sales[employee_key] | active |
| dim_shipper[shipper_key] | fact_sales[shipper_key] | active |
| dim_date[date_key] | fact_sales[order_date_key] | **active** |
| dim_date[date_key] | fact_sales[shipped_date_key] | inactive (use `USERELATIONSHIP`) |
| dim_date[date_key] | fact_sales[required_date_key] | inactive |

Right-click `dim_date` → **Mark as date table** (column `full_date`). Sort `month_name` by `month_number` and `day_name` by `day_of_week`.
Hide the key columns in the fact table.

## 3. M user-defined function (Power Query) – requirement "at least one M UDF"
Home → New Source → Blank Query → Advanced Editor, name the query **`fnPriceBand`**:
```m
(unitPrice as number) as text =>
    if unitPrice = null then "Unknown"
    else if unitPrice < 20 then "Budget (<20)"
    else if unitPrice < 50 then "Standard (20-50)"
    else "Premium (50+)"
```
Use it: open `fact_sales` in Power Query → Add Column → Invoke Custom Function (or Advanced Editor):
```m
= Table.AddColumn(Source, "Price Band", each fnPriceBand([unit_price]), type text)
```

## 4. DAX user-defined function – requirement "at least one DAX UDF"
DAX UDFs are created in **DAX query view** (then "Update model with changes"). If the feature is not visible, enable it under *File → Options → Preview features → DAX user-defined functions* (it was a preview feature when written – check your Desktop version).
```dax
DEFINE
    FUNCTION Northwind.SafeDiv = ( num : NUMERIC, den : NUMERIC ) => IF ( den = 0, BLANK (), num / den )
```
Use it in the measures below, e.g. `Northwind.SafeDiv ( [Net Revenue], [Orders] )`.

## 5. Calculated table, calculated columns, measures
Create a `_Measures` table (Enter data → empty) to hold measures.

**Calculated tables**
```dax
Top Customers = TOPN ( 10, SUMMARIZE ( dim_customer, dim_customer[company_name], "Rev", [Net Revenue] ), [Rev], DESC )

Discount Band Sort = DATATABLE ( "Band", STRING, "Sort", INTEGER,
    { { "No discount", 1 }, { "5-10%", 2 }, { "15-25%", 3 } } )
```
**Calculated columns (fact_sales)**
```dax
Discount Band = SWITCH ( TRUE (), fact_sales[discount] = 0, "No discount", fact_sales[discount] <= 0.10, "5-10%", "15-25%" )
Order Size = IF ( fact_sales[net_amount] >= 1000, "Large line (>=1000)", "Regular line" )
```
**Measures**
```dax
Net Revenue      = SUM ( fact_sales[net_amount] )
Gross Revenue    = SUM ( fact_sales[gross_amount] )
Discount Given   = SUM ( fact_sales[discount_amount] )
Discount %       = DIVIDE ( [Discount Given], [Gross Revenue] )
Orders           = DISTINCTCOUNT ( fact_sales[order_id] )
Units Sold       = SUM ( fact_sales[quantity] )
Avg Order Value  = DIVIDE ( [Net Revenue], [Orders] )
Freight Cost     = SUM ( fact_sales[freight_allocated] )
Freight % of Rev = DIVIDE ( [Freight Cost], [Net Revenue] )
Late Shipment %  = DIVIDE ( CALCULATE ( DISTINCTCOUNT ( fact_sales[order_id] ), fact_sales[is_late] = 1 ),
                            CALCULATE ( DISTINCTCOUNT ( fact_sales[order_id] ), NOT ISBLANK ( fact_sales[shipped_date_key] ) ) )
Avg Days to Ship = AVERAGE ( fact_sales[days_to_ship] )

Revenue PY       = CALCULATE ( [Net Revenue], SAMEPERIODLASTYEAR ( dim_date[full_date] ) )
Revenue YoY %    = DIVIDE ( [Net Revenue] - [Revenue PY], [Revenue PY] )
Revenue MTD-1M   = CALCULATE ( [Net Revenue], DATEADD ( dim_date[full_date], -1, MONTH ) )
Revenue MoM %    = DIVIDE ( [Net Revenue] - [Revenue MTD-1M], [Revenue MTD-1M] )
Revenue Running  = CALCULATE ( [Net Revenue], FILTER ( ALLSELECTED ( dim_date ), dim_date[full_date] <= MAX ( dim_date[full_date] ) ) )
Shipped Revenue  = CALCULATE ( [Net Revenue], USERELATIONSHIP ( fact_sales[shipped_date_key], dim_date[date_key] ) )
Revenue Rank     = RANKX ( ALLSELECTED ( dim_customer[company_name] ), [Net Revenue] )

-- outlier highlighting: > mean + 2 SD of monthly revenue
Monthly Mean = AVERAGEX ( ALLSELECTED ( dim_date[year_month_label] ), [Net Revenue] )
Monthly SD   = STDEVX.P ( ALLSELECTED ( dim_date[year_month_label] ), [Net Revenue] )
Outlier Color = IF ( [Net Revenue] > [Monthly Mean] + 2 * [Monthly SD], "#C1121F", "#1F4E79" )

-- dynamic title
Title Revenue = "Net revenue " & IF ( ISFILTERED ( dim_date[year] ), "in " & SELECTEDVALUE ( dim_date[year], "selected years" ), "- all years" )
                & " | " & FORMAT ( [Net Revenue], "$#,##0" )
```
Outlier highlighting: format the column/line visual → Columns → Colors → fx → *Field value* → `Outlier Color`.
Dynamic title: visual → Title → fx → *Field value* → `Title Revenue`.

## 6. Field parameter + toggles (dynamic parameters)
* Modeling → New parameter → **Fields**: name `Metric`, add `Net Revenue`, `Orders`, `Units Sold`, `Avg Order Value`, `Freight Cost` → "Add slicer". Use `Metric` as the Y-axis of the trend chart and the bar charts.
* Modeling → New parameter → **Numeric range** `Top N` (3–15, step 1) and use it in a Top-N visual filter, or a `Discount What-If` (0–30 %) for a scenario measure:
```dax
Revenue @ Discount = [Gross Revenue] * ( 1 - 'Discount What-If'[Discount What-If Value] )
```

## 7. Report pages
1. **Executive Summary** – KPI cards (Net Revenue, Orders, Avg Order Value, Late Shipment %, Discount %) with YoY, line chart *Revenue by month* (field parameter), bar *Revenue by category*, map/bar *Revenue by ship country*, slicers: Year, Category, Shipper. Add a text-box **annotation** next to the peak month.
2. **Sales & Products** – top 10 products (Top N), category × year matrix with conditional formatting, scatter *price vs units*.
3. **Customers & Geography** – `Top Customers` table, revenue by country, customer count.
4. **Operations & Shipping** – Late Shipment % by shipper, Avg Days to Ship trend, freight % of revenue, histogram of days to ship.
5. **Order Detail** (drill-through page) – drill-through field `dim_customer[company_name]`; table of orders and lines.
6. **Tooltip page** – Page settings → *Allow use as tooltip*, size *Tooltip*; mini line chart of revenue + Orders + Avg Order Value; assign under the main charts' *Tooltips* → Type: Report page.

Interactive checklist for the grader: tooltip ✔ drill-through ✔ field parameter ✔ dynamic titles ✔ outlier highlight ✔ annotation ✔ bookmarks/toggle (optional: a bookmark button that swaps chart ↔ table).

## 8. Theme
View → Themes → Browse for themes → `reports/custom_theme_northwind_dashboard.json`.

## 9. Save
1. Save as `reports/northwind_executive_dashboard.pbix`.
2. File → Save as → type **Power BI project files (*.pbip)** → into `/reports/` (creates the `.pbip`, `*.SemanticModel` (TMDL) and `*.Report` (PBIR) folders; enable *Preview features → TMDL / PBIR* if prompted).
3. Commit the `.pbix`, the `.pbip` and both folders.
