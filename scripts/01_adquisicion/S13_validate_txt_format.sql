-- =====================================================================
-- S13_validate_txt_format.sql
-- Etapa 01 - Adquisicion
--
-- Valida que el contenido de cada campo TXT_ que requiere conversion
-- de tipo (entero, decimal, fecha, booleano) sea compatible con el
-- tipo destino en TMP_. Persiste el resultado por campo en
-- DQM_CONTROL_CAMPO con un umbral de aceptacion del 95%.
--
-- Los campos nullable del DER (reports_to, shipped_date) admiten
-- ademas '' o el literal 'NULL' que trae el CSV de origen.
-- =====================================================================

INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 1, tabla, campo, 'FORMATO', evaluados, validos,
       ROUND(100.0 * validos / evaluados, 2),
       95.0,
       CASE WHEN 100.0 * validos / evaluados >= 95.0 THEN 'ACEPTAR' ELSE 'RECHAZAR' END,
       datetime('now'), detalle
FROM (
    -- ---- TXT_CATEGORIES ----
    SELECT 'TXT_CATEGORIES' tabla, 'category_id' campo, 'Entero -> CAST INTEGER' detalle,
           COUNT(*) evaluados,
           SUM(category_id GLOB '[0-9]*' AND category_id NOT GLOB '*[^0-9]*') validos
    FROM TXT_CATEGORIES

    UNION ALL
    -- ---- TXT_SUPPLIERS ----
    SELECT 'TXT_SUPPLIERS', 'supplier_id', 'Entero -> CAST INTEGER',
           COUNT(*), SUM(supplier_id GLOB '[0-9]*' AND supplier_id NOT GLOB '*[^0-9]*')
    FROM TXT_SUPPLIERS

    UNION ALL
    -- ---- TXT_SHIPPERS ----
    SELECT 'TXT_SHIPPERS', 'shipper_id', 'Entero -> CAST INTEGER',
           COUNT(*), SUM(shipper_id GLOB '[0-9]*' AND shipper_id NOT GLOB '*[^0-9]*')
    FROM TXT_SHIPPERS

    UNION ALL
    -- ---- TXT_EMPLOYEES ----
    SELECT 'TXT_EMPLOYEES', 'employee_id', 'Entero -> CAST INTEGER',
           COUNT(*), SUM(employee_id GLOB '[0-9]*' AND employee_id NOT GLOB '*[^0-9]*')
    FROM TXT_EMPLOYEES
    UNION ALL
    SELECT 'TXT_EMPLOYEES', 'birth_date', 'Fecha YYYY-MM-DD -> CAST DATE',
           COUNT(*), SUM(birth_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*')
    FROM TXT_EMPLOYEES
    UNION ALL
    SELECT 'TXT_EMPLOYEES', 'hire_date', 'Fecha YYYY-MM-DD -> CAST DATE',
           COUNT(*), SUM(hire_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*')
    FROM TXT_EMPLOYEES
    UNION ALL
    SELECT 'TXT_EMPLOYEES', 'reports_to', 'Entero o vacio (FK nullable)',
           COUNT(*),
           SUM(reports_to = '' OR reports_to = 'NULL'
               OR (reports_to GLOB '[0-9]*' AND reports_to NOT GLOB '*[^0-9]*'))
    FROM TXT_EMPLOYEES

    UNION ALL
    -- ---- TXT_PRODUCTS ----
    SELECT 'TXT_PRODUCTS', 'product_id', 'Entero -> CAST INTEGER',
           COUNT(*), SUM(product_id GLOB '[0-9]*' AND product_id NOT GLOB '*[^0-9]*')
    FROM TXT_PRODUCTS
    UNION ALL
    SELECT 'TXT_PRODUCTS', 'supplier_id', 'Entero -> CAST INTEGER (FK)',
           COUNT(*), SUM(supplier_id GLOB '[0-9]*' AND supplier_id NOT GLOB '*[^0-9]*')
    FROM TXT_PRODUCTS
    UNION ALL
    SELECT 'TXT_PRODUCTS', 'category_id', 'Entero -> CAST INTEGER (FK)',
           COUNT(*), SUM(category_id GLOB '[0-9]*' AND category_id NOT GLOB '*[^0-9]*')
    FROM TXT_PRODUCTS
    UNION ALL
    SELECT 'TXT_PRODUCTS', 'unit_price', 'Decimal -> CAST REAL',
           COUNT(*),
           SUM(unit_price GLOB '[0-9]*' AND unit_price NOT GLOB '*[^0-9.]*'
               AND (LENGTH(unit_price) - LENGTH(REPLACE(unit_price, '.', ''))) <= 1)
    FROM TXT_PRODUCTS
    UNION ALL
    SELECT 'TXT_PRODUCTS', 'units_in_stock', 'Entero -> CAST INTEGER',
           COUNT(*), SUM(units_in_stock GLOB '[0-9]*' AND units_in_stock NOT GLOB '*[^0-9]*')
    FROM TXT_PRODUCTS
    UNION ALL
    SELECT 'TXT_PRODUCTS', 'discontinued', 'Booleano 0/1 -> CAST INTEGER',
           COUNT(*), SUM(discontinued IN ('0', '1'))
    FROM TXT_PRODUCTS

    UNION ALL
    -- ---- TXT_ORDERS ----
    SELECT 'TXT_ORDERS', 'order_id', 'Entero -> CAST INTEGER',
           COUNT(*), SUM(order_id GLOB '[0-9]*' AND order_id NOT GLOB '*[^0-9]*')
    FROM TXT_ORDERS
    UNION ALL
    SELECT 'TXT_ORDERS', 'employee_id', 'Entero -> CAST INTEGER (FK)',
           COUNT(*), SUM(employee_id GLOB '[0-9]*' AND employee_id NOT GLOB '*[^0-9]*')
    FROM TXT_ORDERS
    UNION ALL
    SELECT 'TXT_ORDERS', 'ship_via', 'Entero -> CAST INTEGER (FK)',
           COUNT(*), SUM(ship_via GLOB '[0-9]*' AND ship_via NOT GLOB '*[^0-9]*')
    FROM TXT_ORDERS
    UNION ALL
    SELECT 'TXT_ORDERS', 'order_date', 'Fecha YYYY-MM-DD -> CAST DATE',
           COUNT(*), SUM(order_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*')
    FROM TXT_ORDERS
    UNION ALL
    SELECT 'TXT_ORDERS', 'shipped_date', 'Fecha o vacio (nullable)',
           COUNT(*),
           SUM(shipped_date = '' OR shipped_date = 'NULL'
               OR shipped_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*')
    FROM TXT_ORDERS
    UNION ALL
    SELECT 'TXT_ORDERS', 'freight', 'Decimal -> CAST REAL',
           COUNT(*),
           SUM(freight GLOB '[0-9]*' AND freight NOT GLOB '*[^0-9.]*'
               AND (LENGTH(freight) - LENGTH(REPLACE(freight, '.', ''))) <= 1)
    FROM TXT_ORDERS

    UNION ALL
    -- ---- TXT_ORDER_DETAILS ----
    SELECT 'TXT_ORDER_DETAILS', 'order_id', 'Entero -> CAST INTEGER (FK)',
           COUNT(*), SUM(order_id GLOB '[0-9]*' AND order_id NOT GLOB '*[^0-9]*')
    FROM TXT_ORDER_DETAILS
    UNION ALL
    SELECT 'TXT_ORDER_DETAILS', 'product_id', 'Entero -> CAST INTEGER (FK)',
           COUNT(*), SUM(product_id GLOB '[0-9]*' AND product_id NOT GLOB '*[^0-9]*')
    FROM TXT_ORDER_DETAILS
    UNION ALL
    SELECT 'TXT_ORDER_DETAILS', 'unit_price', 'Decimal -> CAST REAL',
           COUNT(*),
           SUM(unit_price GLOB '[0-9]*' AND unit_price NOT GLOB '*[^0-9.]*'
               AND (LENGTH(unit_price) - LENGTH(REPLACE(unit_price, '.', ''))) <= 1)
    FROM TXT_ORDER_DETAILS
    UNION ALL
    SELECT 'TXT_ORDER_DETAILS', 'quantity', 'Entero -> CAST INTEGER',
           COUNT(*), SUM(quantity GLOB '[0-9]*' AND quantity NOT GLOB '*[^0-9]*')
    FROM TXT_ORDER_DETAILS
    UNION ALL
    SELECT 'TXT_ORDER_DETAILS', 'discount', 'Decimal -> CAST REAL',
           COUNT(*),
           SUM(discount GLOB '[0-9]*' AND discount NOT GLOB '*[^0-9.]*'
               AND (LENGTH(discount) - LENGTH(REPLACE(discount, '.', ''))) <= 1)
    FROM TXT_ORDER_DETAILS
);

-- Alerta para cada campo que no llego al umbral
INSERT INTO DQM_ALERTA (nivel, tabla, script_id, mensaje, fecha)
SELECT 'ADVERTENCIA', tabla, 'S13',
       'Campo ' || campo || ': ' || pct_calidad || '% de formato valido (umbral 95%) -- ' || detalle,
       datetime('now')
FROM DQM_CONTROL_CAMPO
WHERE tipo_control = 'FORMATO' AND decision = 'RECHAZAR'
  AND fecha_control = (SELECT MAX(fecha_control) FROM DQM_CONTROL_CAMPO WHERE tipo_control = 'FORMATO');

INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S13', datetime('now'), datetime('now'),
       CASE WHEN rechazados = 0 THEN 'EXITO' ELSE 'ADVERTENCIA' END,
       evaluados,
       'Validacion de formato sobre ' || evaluados || ' campos -- ' || rechazados || ' por debajo del umbral 95% (ver DQM_ALERTA)'
FROM (
    SELECT COUNT(*) AS evaluados,
           SUM(CASE WHEN decision = 'RECHAZAR' THEN 1 ELSE 0 END) AS rechazados
    FROM DQM_CONTROL_CAMPO
    WHERE tipo_control = 'FORMATO'
      AND fecha_control = (SELECT MAX(fecha_control) FROM DQM_CONTROL_CAMPO WHERE tipo_control = 'FORMATO')
);
