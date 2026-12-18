-- 04_upsert_dimensions.sql
-- Idempotent upserts stg -> dw dimensions. The UNIQUE business key makes
-- ON DUPLICATE KEY UPDATE refresh existing rows (surrogate keys never change) and insert new ones.

INSERT INTO dw.dim_customer
  (customer_id, company_name, contact_name, contact_title, address, city, region, postal_code, country, phone)
SELECT customerID, companyName, contactName, contactTitle, address, city, region, postalCode, country, phone
FROM stg.customers
ON DUPLICATE KEY UPDATE
  company_name = VALUES(company_name), contact_name = VALUES(contact_name), contact_title = VALUES(contact_title),
  address = VALUES(address), city = VALUES(city), region = VALUES(region), postal_code = VALUES(postal_code),
  country = VALUES(country), phone = VALUES(phone);

INSERT INTO dw.dim_product
  (product_id, product_name, category_id, category_name, category_description, supplier_id, supplier_name,
   supplier_city, supplier_country, quantity_per_unit, list_unit_price, units_in_stock, units_on_order,
   reorder_level, is_discontinued)
SELECT p.productID, p.productName, p.categoryID, c.categoryName, c.description, p.supplierID, s.companyName,
       s.city, s.country, p.quantityPerUnit, p.unitPrice, p.unitsInStock, p.unitsOnOrder,
       p.reorderLevel, p.discontinued
FROM stg.products p
LEFT JOIN stg.categories c ON c.categoryID = p.categoryID
LEFT JOIN stg.suppliers  s ON s.supplierID = p.supplierID
ON DUPLICATE KEY UPDATE
  product_name = VALUES(product_name), category_id = VALUES(category_id), category_name = VALUES(category_name),
  category_description = VALUES(category_description), supplier_id = VALUES(supplier_id),
  supplier_name = VALUES(supplier_name), supplier_city = VALUES(supplier_city),
  supplier_country = VALUES(supplier_country), quantity_per_unit = VALUES(quantity_per_unit),
  list_unit_price = VALUES(list_unit_price), units_in_stock = VALUES(units_in_stock),
  units_on_order = VALUES(units_on_order), reorder_level = VALUES(reorder_level),
  is_discontinued = VALUES(is_discontinued);

INSERT INTO dw.dim_employee
  (employee_id, full_name, title, hire_date, city, country, manager_name, region_name, territory_count)
SELECT e.employeeID,
       CONCAT(e.firstName, ' ', e.lastName),
       e.title, DATE(e.hireDate), e.city, e.country,
       CONCAT(m.firstName, ' ', m.lastName),
       (SELECT MIN(r.regionDescription)
          FROM stg.employee_territories et
          JOIN stg.territories t ON t.territoryID = et.territoryID
          JOIN stg.regions r     ON r.regionID    = t.regionID
         WHERE et.employeeID = e.employeeID),
       (SELECT COUNT(*) FROM stg.employee_territories et WHERE et.employeeID = e.employeeID)
FROM stg.employees e
LEFT JOIN stg.employees m ON m.employeeID = e.reportsTo
ON DUPLICATE KEY UPDATE
  full_name = VALUES(full_name), title = VALUES(title), hire_date = VALUES(hire_date), city = VALUES(city),
  country = VALUES(country), manager_name = VALUES(manager_name), region_name = VALUES(region_name),
  territory_count = VALUES(territory_count);

INSERT INTO dw.dim_shipper (shipper_id, company_name, phone)
SELECT shipperID, companyName, phone FROM stg.shippers
ON DUPLICATE KEY UPDATE company_name = VALUES(company_name), phone = VALUES(phone);
