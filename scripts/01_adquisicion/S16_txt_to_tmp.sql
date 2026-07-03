-- =====================================================================
-- S16_txt_to_tmp.sql
-- Etapa 01 - Adquisicion
--
-- Copia los datos validados (S13/S14: 100% ACEPTAR) desde TXT_ hacia
-- TMP_, aplicando CAST al tipo de destino y convirtiendo el literal
-- 'NULL' (y cadenas vacias en campos opcionales) en NULL real via
-- NULLIF. Se respeta el orden FK-safe: categories, suppliers, shippers,
-- customers, employees, products, orders, order_details.
--
-- Re-ejecutable: limpia TMP_ en orden inverso (hijos primero) antes
-- de volver a cargar.
-- =====================================================================

DELETE FROM TMP_ORDER_DETAILS;
DELETE FROM TMP_ORDERS;
DELETE FROM TMP_PRODUCTS;
DELETE FROM TMP_EMPLOYEES;
DELETE FROM TMP_CUSTOMERS;
DELETE FROM TMP_SHIPPERS;
DELETE FROM TMP_SUPPLIERS;
DELETE FROM TMP_CATEGORIES;

INSERT INTO TMP_CATEGORIES (category_id, category_name, description)
SELECT CAST(category_id AS INTEGER), category_name, NULLIF(description, 'NULL')
FROM TXT_CATEGORIES;

INSERT INTO TMP_SUPPLIERS (supplier_id, company_name, contact_name, contact_title, city, country, phone)
SELECT CAST(supplier_id AS INTEGER), company_name,
       NULLIF(contact_name, 'NULL'), NULLIF(contact_title, 'NULL'),
       NULLIF(city, 'NULL'), NULLIF(country, 'NULL'), NULLIF(phone, 'NULL')
FROM TXT_SUPPLIERS;

INSERT INTO TMP_SHIPPERS (shipper_id, company_name, phone)
SELECT CAST(shipper_id AS INTEGER), company_name, NULLIF(phone, 'NULL')
FROM TXT_SHIPPERS;

INSERT INTO TMP_CUSTOMERS (customer_id, company_name, contact_name, contact_title, city, region, postal_code, country, phone)
SELECT customer_id, company_name,
       NULLIF(contact_name, 'NULL'), NULLIF(contact_title, 'NULL'), NULLIF(city, 'NULL'),
       NULLIF(region, 'NULL'), NULLIF(postalcode, 'NULL'), NULLIF(country, 'NULL'), NULLIF(phone, 'NULL')
FROM TXT_CUSTOMERS;

INSERT INTO TMP_EMPLOYEES (employee_id, last_name, first_name, title, title_of_courtesy, birth_date, hire_date, city, country, reports_to)
SELECT CAST(employee_id AS INTEGER), last_name, first_name,
       NULLIF(title, 'NULL'), NULLIF(title_of_courtesy, 'NULL'),
       NULLIF(birth_date, 'NULL'), NULLIF(hire_date, 'NULL'),
       NULLIF(city, 'NULL'), NULLIF(country, 'NULL'),
       CAST(NULLIF(NULLIF(reports_to, ''), 'NULL') AS INTEGER)
FROM TXT_EMPLOYEES;

INSERT INTO TMP_PRODUCTS (product_id, product_name, supplier_id, category_id, quantity_per_unit, unit_price, units_in_stock, discontinued)
SELECT CAST(product_id AS INTEGER), product_name,
       CAST(supplier_id AS INTEGER), CAST(category_id AS INTEGER),
       NULLIF(quantity_per_unit, 'NULL'),
       CAST(unit_price AS REAL), CAST(units_in_stock AS INTEGER), CAST(discontinued AS INTEGER)
FROM TXT_PRODUCTS;

INSERT INTO TMP_ORDERS (order_id, customer_id, employee_id, order_date, required_date, shipped_date, ship_via, freight, ship_city, ship_country)
SELECT CAST(order_id AS INTEGER), customer_id, CAST(employee_id AS INTEGER),
       order_date, required_date,
       CAST(NULLIF(NULLIF(shipped_date, ''), 'NULL') AS TEXT),
       CAST(ship_via AS INTEGER), CAST(freight AS REAL),
       NULLIF(ship_city, 'NULL'), NULLIF(ship_country, 'NULL')
FROM TXT_ORDERS;

INSERT INTO TMP_ORDER_DETAILS (order_id, product_id, unit_price, quantity, discount)
SELECT CAST(order_id AS INTEGER), CAST(product_id AS INTEGER),
       CAST(unit_price AS REAL), CAST(quantity AS INTEGER), CAST(discount AS REAL)
FROM TXT_ORDER_DETAILS;

INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S16', datetime('now'), datetime('now'), 'EXITO', total,
       'Copia TXT_ -> TMP_ con tipado (CAST) y conversion de NULL literal -- ' || total
       || ' filas en 8 tablas (orden FK-safe: categories, suppliers, shippers, customers, employees, products, orders, order_details)'
FROM (
    SELECT (SELECT COUNT(*) FROM TMP_CATEGORIES)
         + (SELECT COUNT(*) FROM TMP_SUPPLIERS)
         + (SELECT COUNT(*) FROM TMP_SHIPPERS)
         + (SELECT COUNT(*) FROM TMP_CUSTOMERS)
         + (SELECT COUNT(*) FROM TMP_EMPLOYEES)
         + (SELECT COUNT(*) FROM TMP_PRODUCTS)
         + (SELECT COUNT(*) FROM TMP_ORDERS)
         + (SELECT COUNT(*) FROM TMP_ORDER_DETAILS) AS total
);
