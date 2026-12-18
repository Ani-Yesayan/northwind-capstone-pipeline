-- 05_upsert_fact_sales.sql
-- Idempotent upsert of the order-line fact. Natural key = (order_id, product_id).
-- INNER JOINs to the dimensions guarantee no orphan foreign keys.
-- Freight is allocated to lines proportionally to each line's share of the order's gross value.

INSERT INTO dw.fact_sales
  (order_id, product_id, customer_key, product_key, employee_key, shipper_key,
   order_date_key, required_date_key, shipped_date_key,
   unit_price, quantity, discount, gross_amount, discount_amount, net_amount, freight_allocated,
   days_to_ship, days_late, is_late, ship_city, ship_country)
SELECT
  od.orderID, od.productID, dc.customer_key, dp.product_key, de.employee_key, ds.shipper_key,
  CAST(DATE_FORMAT(o.orderDate,    '%Y%m%d') AS UNSIGNED),
  CAST(DATE_FORMAT(o.requiredDate, '%Y%m%d') AS UNSIGNED),
  CAST(DATE_FORMAT(o.shippedDate,  '%Y%m%d') AS UNSIGNED),
  od.unitPrice, od.quantity, od.discount,
  od.unitPrice * od.quantity,
  od.unitPrice * od.quantity * od.discount,
  od.unitPrice * od.quantity * (1 - od.discount),
  o.freight * (od.unitPrice * od.quantity) / NULLIF(t.order_gross, 0),
  DATEDIFF(o.shippedDate, o.orderDate),
  DATEDIFF(o.shippedDate, o.requiredDate),
  CASE WHEN o.shippedDate IS NULL THEN NULL WHEN o.shippedDate > o.requiredDate THEN 1 ELSE 0 END,
  o.shipCity, o.shipCountry
FROM stg.order_details od
JOIN stg.orders o        ON o.orderID = od.orderID
JOIN (SELECT orderID, SUM(unitPrice * quantity) AS order_gross
        FROM stg.order_details GROUP BY orderID) t ON t.orderID = od.orderID
JOIN dw.dim_customer dc  ON dc.customer_id = o.customerID
JOIN dw.dim_product  dp  ON dp.product_id  = od.productID
JOIN dw.dim_employee de  ON de.employee_id = o.employeeID
JOIN dw.dim_shipper  ds  ON ds.shipper_id  = o.shipVia
ON DUPLICATE KEY UPDATE
  customer_key = VALUES(customer_key), product_key = VALUES(product_key), employee_key = VALUES(employee_key),
  shipper_key = VALUES(shipper_key), order_date_key = VALUES(order_date_key),
  required_date_key = VALUES(required_date_key), shipped_date_key = VALUES(shipped_date_key),
  unit_price = VALUES(unit_price), quantity = VALUES(quantity), discount = VALUES(discount),
  gross_amount = VALUES(gross_amount), discount_amount = VALUES(discount_amount),
  net_amount = VALUES(net_amount), freight_allocated = VALUES(freight_allocated),
  days_to_ship = VALUES(days_to_ship), days_late = VALUES(days_late), is_late = VALUES(is_late),
  ship_city = VALUES(ship_city), ship_country = VALUES(ship_country);
