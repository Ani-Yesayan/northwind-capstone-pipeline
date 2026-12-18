-- 03_create_warehouse.sql
-- Star schema in dw + independent date dimension generator (1990-01-01 -> 9999-12-31).
-- Every statement is re-runnable (IF NOT EXISTS / INSERT IGNORE).

CREATE TABLE IF NOT EXISTS dw.dim_customer (
  customer_key   INT AUTO_INCREMENT PRIMARY KEY,
  customer_id    VARCHAR(10) NOT NULL,
  company_name   VARCHAR(100),
  contact_name   VARCHAR(100),
  contact_title  VARCHAR(100),
  address        VARCHAR(150),
  city           VARCHAR(50),
  region         VARCHAR(50),
  postal_code    VARCHAR(20),
  country        VARCHAR(50),
  phone          VARCHAR(30),
  UNIQUE KEY uq_dim_customer_bk (customer_id)
);

CREATE TABLE IF NOT EXISTS dw.dim_product (
  product_key          INT AUTO_INCREMENT PRIMARY KEY,
  product_id           INT NOT NULL,
  product_name         VARCHAR(100),
  category_id          INT,
  category_name        VARCHAR(50),
  category_description VARCHAR(255),
  supplier_id          INT,
  supplier_name        VARCHAR(100),
  supplier_city        VARCHAR(50),
  supplier_country     VARCHAR(50),
  quantity_per_unit    VARCHAR(50),
  list_unit_price      DECIMAL(10,2),
  units_in_stock       INT,
  units_on_order       INT,
  reorder_level        INT,
  is_discontinued      TINYINT(1),
  UNIQUE KEY uq_dim_product_bk (product_id)
);

CREATE TABLE IF NOT EXISTS dw.dim_employee (
  employee_key   INT AUTO_INCREMENT PRIMARY KEY,
  employee_id    INT NOT NULL,
  full_name      VARCHAR(101),
  title          VARCHAR(100),
  hire_date      DATE,
  city           VARCHAR(50),
  country        VARCHAR(50),
  manager_name   VARCHAR(101),
  region_name    VARCHAR(50),      -- sales region (via employee_territories -> territories -> regions)
  territory_count INT,
  UNIQUE KEY uq_dim_employee_bk (employee_id)
);

CREATE TABLE IF NOT EXISTS dw.dim_shipper (
  shipper_key  INT AUTO_INCREMENT PRIMARY KEY,
  shipper_id   INT NOT NULL,
  company_name VARCHAR(100),
  phone        VARCHAR(30),
  UNIQUE KEY uq_dim_shipper_bk (shipper_id)
);

-- ---------------------------------------------------------------- date dimension
CREATE TABLE IF NOT EXISTS dw.dim_date (
  date_key        INT NOT NULL PRIMARY KEY,   -- YYYYMMDD
  full_date       DATE NOT NULL,
  year            SMALLINT,
  quarter         TINYINT,
  quarter_name    CHAR(2),
  month_number    TINYINT,
  month_name      VARCHAR(10),
  month_short     CHAR(3),
  year_month_label CHAR(7),                    -- e.g. 1997-03 (sortable)
  week_of_year    TINYINT,                    -- ISO week
  day_of_month    TINYINT,
  day_of_year     SMALLINT,
  day_of_week     TINYINT,                    -- 1 = Monday ... 7 = Sunday
  day_name        VARCHAR(10),
  is_weekend      TINYINT(1),
  is_month_start  TINYINT(1),
  is_month_end    TINYINT(1),
  is_leap_year    TINYINT(1),
  fiscal_year     SMALLINT,                   -- fiscal year starts 1 July, named by the year it ends in
  fiscal_quarter  TINYINT,
  fiscal_period   TINYINT,                    -- fiscal month 1..12
  UNIQUE KEY uq_dim_date_full_date (full_date)
);

-- helper: 0..9 (dropped again at the end)
CREATE TABLE IF NOT EXISTS dw.tmp_digits (n TINYINT PRIMARY KEY);
INSERT IGNORE INTO dw.tmp_digits (n) VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9);

-- 1990-01-01 .. 9999-12-31 = 2,921,... days; 7 digits cover up to 9,999,999
INSERT IGNORE INTO dw.dim_date
SELECT
  CAST(DATE_FORMAT(d, '%Y%m%d') AS UNSIGNED)                                   AS date_key,
  d                                                                            AS full_date,
  YEAR(d)                                                                      AS year,
  QUARTER(d)                                                                   AS quarter,
  CONCAT('Q', QUARTER(d))                                                      AS quarter_name,
  MONTH(d)                                                                     AS month_number,
  MONTHNAME(d)                                                                 AS month_name,
  LEFT(MONTHNAME(d), 3)                                                        AS month_short,
  DATE_FORMAT(d, '%Y-%m')                                                      AS year_month_label,
  WEEK(d, 3)                                                                   AS week_of_year,
  DAYOFMONTH(d)                                                                AS day_of_month,
  DAYOFYEAR(d)                                                                 AS day_of_year,
  WEEKDAY(d) + 1                                                               AS day_of_week,
  DAYNAME(d)                                                                   AS day_name,
  WEEKDAY(d) >= 5                                                              AS is_weekend,
  DAYOFMONTH(d) = 1                                                            AS is_month_start,
  d = LAST_DAY(d)                                                              AS is_month_end,
  (YEAR(d) % 4 = 0 AND (YEAR(d) % 100 <> 0 OR YEAR(d) % 400 = 0))              AS is_leap_year,
  IF(MONTH(d) >= 7, YEAR(d) + 1, YEAR(d))                                      AS fiscal_year,
  ((MONTH(d) + 5) % 12) DIV 3 + 1                                              AS fiscal_quarter,
  (MONTH(d) + 5) % 12 + 1                                                      AS fiscal_period
FROM (
  SELECT DATE_ADD('1990-01-01', INTERVAL n DAY) AS d
  FROM (
    SELECT a.n + b.n*10 + c.n*100 + e.n*1000 + f.n*10000 + g.n*100000 + h.n*1000000 AS n
    FROM dw.tmp_digits a, dw.tmp_digits b, dw.tmp_digits c, dw.tmp_digits e,
         dw.tmp_digits f, dw.tmp_digits g, dw.tmp_digits h
  ) nums
  WHERE n <= DATEDIFF('9999-12-31', '1990-01-01')
) days;

DROP TABLE IF EXISTS dw.tmp_digits;

-- ---------------------------------------------------------------- fact table
-- Grain: one row per order line (order_id + product_id)
CREATE TABLE IF NOT EXISTS dw.fact_sales (
  sales_key         INT AUTO_INCREMENT PRIMARY KEY,
  order_id          INT NOT NULL,              -- degenerate dimension
  product_id        INT NOT NULL,              -- business key part (for the upsert)
  customer_key      INT NOT NULL,
  product_key       INT NOT NULL,
  employee_key      INT NOT NULL,
  shipper_key       INT NOT NULL,
  order_date_key    INT NOT NULL,
  required_date_key INT NULL,
  shipped_date_key  INT NULL,                  -- NULL = not shipped yet
  unit_price        DECIMAL(10,2),
  quantity          INT,
  discount          DECIMAL(4,2),
  gross_amount      DECIMAL(14,4),             -- unit_price * quantity
  discount_amount   DECIMAL(14,4),
  net_amount        DECIMAL(14,4),             -- gross - discount
  freight_allocated DECIMAL(12,4),             -- order freight split by share of order gross
  days_to_ship      INT,
  days_late         INT,                       -- shipped - required (positive = late)
  is_late           TINYINT(1),
  ship_city         VARCHAR(50),
  ship_country      VARCHAR(50),
  UNIQUE KEY uq_fact_sales_bk (order_id, product_id),
  CONSTRAINT fk_fs_customer FOREIGN KEY (customer_key)      REFERENCES dw.dim_customer (customer_key),
  CONSTRAINT fk_fs_product  FOREIGN KEY (product_key)       REFERENCES dw.dim_product  (product_key),
  CONSTRAINT fk_fs_employee FOREIGN KEY (employee_key)      REFERENCES dw.dim_employee (employee_key),
  CONSTRAINT fk_fs_shipper  FOREIGN KEY (shipper_key)       REFERENCES dw.dim_shipper  (shipper_key),
  CONSTRAINT fk_fs_odate    FOREIGN KEY (order_date_key)    REFERENCES dw.dim_date     (date_key),
  CONSTRAINT fk_fs_rdate    FOREIGN KEY (required_date_key) REFERENCES dw.dim_date     (date_key),
  CONSTRAINT fk_fs_sdate    FOREIGN KEY (shipped_date_key)  REFERENCES dw.dim_date     (date_key)
);
