-- 02_create_staging.sql
-- 1:1 copies of the 11 Northwind CSV files. Same table/column names as the source,
-- no business transformations. Loaded (TRUNCATE + INSERT) by src/stage_raw_data.py.

CREATE TABLE IF NOT EXISTS stg.categories (
  categoryID INT, categoryName VARCHAR(50), description VARCHAR(255), picture TEXT
);
CREATE TABLE IF NOT EXISTS stg.customers (
  customerID VARCHAR(10), companyName VARCHAR(100), contactName VARCHAR(100), contactTitle VARCHAR(100),
  address VARCHAR(150), city VARCHAR(50), region VARCHAR(50), postalCode VARCHAR(20),
  country VARCHAR(50), phone VARCHAR(30), fax VARCHAR(30)
);
CREATE TABLE IF NOT EXISTS stg.employees (
  employeeID INT, lastName VARCHAR(50), firstName VARCHAR(50), title VARCHAR(100), titleOfCourtesy VARCHAR(20),
  birthDate DATETIME, hireDate DATETIME, address VARCHAR(150), city VARCHAR(50), region VARCHAR(50),
  postalCode VARCHAR(20), country VARCHAR(50), homePhone VARCHAR(30), extension VARCHAR(10),
  photo TEXT, notes TEXT, reportsTo INT, photoPath VARCHAR(255)
);
CREATE TABLE IF NOT EXISTS stg.employee_territories (
  employeeID INT, territoryID VARCHAR(20)
);
CREATE TABLE IF NOT EXISTS stg.orders (
  orderID INT, customerID VARCHAR(10), employeeID INT, orderDate DATETIME, requiredDate DATETIME,
  shippedDate DATETIME, shipVia INT, freight DECIMAL(10,2), shipName VARCHAR(100), shipAddress VARCHAR(150),
  shipCity VARCHAR(50), shipRegion VARCHAR(50), shipPostalCode VARCHAR(20), shipCountry VARCHAR(50)
);
CREATE TABLE IF NOT EXISTS stg.order_details (
  orderID INT, productID INT, unitPrice DECIMAL(10,2), quantity INT, discount DECIMAL(4,2)
);
CREATE TABLE IF NOT EXISTS stg.products (
  productID INT, productName VARCHAR(100), supplierID INT, categoryID INT, quantityPerUnit VARCHAR(50),
  unitPrice DECIMAL(10,2), unitsInStock INT, unitsOnOrder INT, reorderLevel INT, discontinued TINYINT
);
CREATE TABLE IF NOT EXISTS stg.regions (
  regionID INT, regionDescription VARCHAR(50)
);
CREATE TABLE IF NOT EXISTS stg.shippers (
  shipperID INT, companyName VARCHAR(100), phone VARCHAR(30)
);
CREATE TABLE IF NOT EXISTS stg.suppliers (
  supplierID INT, companyName VARCHAR(100), contactName VARCHAR(100), contactTitle VARCHAR(100),
  address VARCHAR(150), city VARCHAR(50), region VARCHAR(50), postalCode VARCHAR(20),
  country VARCHAR(50), phone VARCHAR(30), fax VARCHAR(30), homePage TEXT
);
CREATE TABLE IF NOT EXISTS stg.territories (
  territoryID VARCHAR(20), territoryDescription VARCHAR(100), regionID INT
);
