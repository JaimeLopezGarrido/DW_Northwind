-- =====================================================================
-- S26_initial_load.sql
-- Etapa 02 - Ingenieria
--
-- CARGA INICIAL del DWA a partir de las tablas TMP_ validadas (Ingesta 1).
-- Orden de prevalencia: primero las dimensiones, al final la fact.
--
-- COMPUERTA DE CALIDAD (consigna pto 8c: "siempre y cuando se superen
-- los umbrales"): cada INSERT solo se ejecuta si NO existe ningun
-- control con decision 'RECHAZAR' para la Ingesta 1 en DQM_CONTROL_CAMPO.
-- Si lo hubiera, la carga se aborta (las tablas quedan vacias) y se
-- registra una alerta critica + ERROR en el log.
--
-- Deja huella por entidad en DQM_DWA_CARGA (filas origen vs cargadas).
-- Re-ejecutable: vacia el DWA (hijos -> padres) antes de recargar.
-- =====================================================================

-- 0) Limpieza para recarga (orden hijo -> padre)
DELETE FROM DWA_FACT_VENTAS;
DELETE FROM DWA_DIM_ORDEN;
DELETE FROM DWA_DIM_GEOGRAFIA;
DELETE FROM DWA_DIM_SHIPPER;
DELETE FROM DWA_DIM_EMPLEADO;
DELETE FROM DWA_DIM_PRODUCTO;
DELETE FROM DWA_DIM_CLIENTE;
DELETE FROM DWA_DIM_TIEMPO;

-- 1) DIM_TIEMPO (derivada de order_date; surrogate AAAAMMDD)
INSERT OR IGNORE INTO DWA_DIM_TIEMPO (tiempo_id, fecha, anio, trimestre, mes, nombre_mes, dia)
SELECT DISTINCT
       CAST(REPLACE(substr(order_date, 1, 10), '-', '') AS INTEGER),
       substr(order_date, 1, 10),
       CAST(substr(order_date, 1, 4) AS INTEGER),
       ((CAST(substr(order_date, 6, 2) AS INTEGER) - 1) / 3) + 1,
       CAST(substr(order_date, 6, 2) AS INTEGER),
       CASE CAST(substr(order_date, 6, 2) AS INTEGER)
            WHEN 1 THEN 'Enero'   WHEN 2 THEN 'Febrero' WHEN 3 THEN 'Marzo'
            WHEN 4 THEN 'Abril'   WHEN 5 THEN 'Mayo'    WHEN 6 THEN 'Junio'
            WHEN 7 THEN 'Julio'   WHEN 8 THEN 'Agosto'  WHEN 9 THEN 'Septiembre'
            WHEN 10 THEN 'Octubre' WHEN 11 THEN 'Noviembre' WHEN 12 THEN 'Diciembre'
       END,
       CAST(substr(order_date, 9, 2) AS INTEGER)
FROM TMP_ORDERS
WHERE order_date IS NOT NULL AND order_date <> ''
  AND (SELECT COUNT(*) FROM DQM_CONTROL_CAMPO WHERE ingesta = 1 AND decision = 'RECHAZAR') = 0;

-- 2) DIM_CLIENTE (vigente=1; enriquecimiento score/segmento/pib queda NULL)
INSERT INTO DWA_DIM_CLIENTE (customer_id, company_name, contact_name, ciudad, region, cliente_pais, vigente, fecha_desde)
SELECT customer_id, company_name, contact_name, city, region, country, 1, date('now')
FROM TMP_CUSTOMERS
WHERE (SELECT COUNT(*) FROM DQM_CONTROL_CAMPO WHERE ingesta = 1 AND decision = 'RECHAZAR') = 0;

-- 3) DIM_PRODUCTO (vigente=1; categoria desnormalizada)
INSERT INTO DWA_DIM_PRODUCTO (product_id, product_name, category_id, category_name, precio_unitario, discontinued, vigente, fecha_desde)
SELECT p.product_id, p.product_name, p.category_id, c.category_name, p.unit_price, p.discontinued, 1, date('now')
FROM TMP_PRODUCTS p
LEFT JOIN TMP_CATEGORIES c ON c.category_id = p.category_id
WHERE (SELECT COUNT(*) FROM DQM_CONTROL_CAMPO WHERE ingesta = 1 AND decision = 'RECHAZAR') = 0;

-- 4) DIM_EMPLEADO
INSERT INTO DWA_DIM_EMPLEADO (employee_id, empleado_nombre, titulo, ciudad, pais)
SELECT employee_id, first_name || ' ' || last_name, title, city, country
FROM TMP_EMPLOYEES
WHERE (SELECT COUNT(*) FROM DQM_CONTROL_CAMPO WHERE ingesta = 1 AND decision = 'RECHAZAR') = 0;

-- 5) DIM_SHIPPER
INSERT INTO DWA_DIM_SHIPPER (shipper_id, company_name)
SELECT shipper_id, company_name
FROM TMP_SHIPPERS
WHERE (SELECT COUNT(*) FROM DQM_CONTROL_CAMPO WHERE ingesta = 1 AND decision = 'RECHAZAR') = 0;

-- 6) DIM_GEOGRAFIA (un pais por cliente distinto; capital/poblacion NULL hasta Ingesta 2)
INSERT INTO DWA_DIM_GEOGRAFIA (pais)
SELECT DISTINCT country
FROM TMP_CUSTOMERS
WHERE country IS NOT NULL AND country <> ''
  AND (SELECT COUNT(*) FROM DQM_CONTROL_CAMPO WHERE ingesta = 1 AND decision = 'RECHAZAR') = 0;

-- 7) DIM_ORDEN (degenerada: atributos de cabecera)
INSERT INTO DWA_DIM_ORDEN (order_id, order_date, required_date, shipped_date, freight, ship_city, ship_country, dias_entrega)
SELECT order_id, order_date, required_date, shipped_date, freight, ship_city, ship_country,
       -- enriquecimiento derivado: dias entre pedido y despacho; NULL si aun no despachada
       CASE WHEN shipped_date IS NULL OR shipped_date = ''
            THEN NULL
            ELSE CAST(julianday(substr(shipped_date,1,10)) - julianday(substr(order_date,1,10)) AS INTEGER)
       END
FROM TMP_ORDERS
WHERE (SELECT COUNT(*) FROM DQM_CONTROL_CAMPO WHERE ingesta = 1 AND decision = 'RECHAZAR') = 0;

-- 8) FACT_VENTAS (grain = order_id x product_id; metricas derivadas)
INSERT INTO DWA_FACT_VENTAS (tiempo_id, cliente_sk, producto_sk, empleado_sk, shipper_sk, order_id, product_id,
                             unidades, precio_unitario, descuento, monto_bruto, monto_neto)
SELECT
    t.tiempo_id, c.cliente_sk, p.producto_sk, e.empleado_sk, s.shipper_sk,
    o.order_id, d.product_id,
    d.quantity, d.unit_price, d.discount,
    ROUND(d.unit_price * d.quantity, 2),
    ROUND(d.unit_price * d.quantity * (1 - COALESCE(d.discount, 0)), 2)
FROM TMP_ORDER_DETAILS d
JOIN TMP_ORDERS o ON o.order_id = d.order_id
LEFT JOIN DWA_DIM_TIEMPO   t ON t.tiempo_id   = CAST(REPLACE(substr(o.order_date, 1, 10), '-', '') AS INTEGER)
LEFT JOIN DWA_DIM_CLIENTE  c ON c.customer_id = o.customer_id AND c.vigente = 1
LEFT JOIN DWA_DIM_PRODUCTO p ON p.product_id  = d.product_id  AND p.vigente = 1
LEFT JOIN DWA_DIM_EMPLEADO e ON e.employee_id = o.employee_id
LEFT JOIN DWA_DIM_SHIPPER  s ON s.shipper_id  = o.ship_via
WHERE (SELECT COUNT(*) FROM DQM_CONTROL_CAMPO WHERE ingesta = 1 AND decision = 'RECHAZAR') = 0;

-- ---------------------------------------------------------------------
-- Huella por entidad en DQM_DWA_CARGA (filas de origen vs cargadas)
-- ---------------------------------------------------------------------
INSERT INTO DQM_DWA_CARGA (ingesta, tabla_dwa, filas_origen, filas_cargadas, pct_carga, resultado, fecha, detalle)
SELECT 1, tabla_dwa, origen, cargadas,
       ROUND(100.0 * cargadas / NULLIF(origen, 0), 2),
       CASE WHEN cargadas = 0 AND origen > 0 THEN 'RECHAZADO'
            WHEN cargadas >= origen THEN 'EXITO'
            ELSE 'PARCIAL' END,
       datetime('now'),
       'Carga inicial Ingesta 1'
FROM (
    SELECT 'DWA_DIM_CLIENTE'   tabla_dwa, (SELECT COUNT(*) FROM TMP_CUSTOMERS) origen,                         (SELECT COUNT(*) FROM DWA_DIM_CLIENTE)   cargadas
    UNION ALL SELECT 'DWA_DIM_PRODUCTO',  (SELECT COUNT(*) FROM TMP_PRODUCTS),                                  (SELECT COUNT(*) FROM DWA_DIM_PRODUCTO)
    UNION ALL SELECT 'DWA_DIM_EMPLEADO',  (SELECT COUNT(*) FROM TMP_EMPLOYEES),                                 (SELECT COUNT(*) FROM DWA_DIM_EMPLEADO)
    UNION ALL SELECT 'DWA_DIM_SHIPPER',   (SELECT COUNT(*) FROM TMP_SHIPPERS),                                  (SELECT COUNT(*) FROM DWA_DIM_SHIPPER)
    UNION ALL SELECT 'DWA_DIM_GEOGRAFIA', (SELECT COUNT(DISTINCT country) FROM TMP_CUSTOMERS WHERE country<>''), (SELECT COUNT(*) FROM DWA_DIM_GEOGRAFIA)
    UNION ALL SELECT 'DWA_DIM_TIEMPO',    (SELECT COUNT(DISTINCT substr(order_date,1,10)) FROM TMP_ORDERS),     (SELECT COUNT(*) FROM DWA_DIM_TIEMPO)
    UNION ALL SELECT 'DWA_DIM_ORDEN',     (SELECT COUNT(*) FROM TMP_ORDERS),                                    (SELECT COUNT(*) FROM DWA_DIM_ORDEN)
    UNION ALL SELECT 'DWA_FACT_VENTAS',   (SELECT COUNT(*) FROM TMP_ORDER_DETAILS),                             (SELECT COUNT(*) FROM DWA_FACT_VENTAS)
);

-- Alerta critica si la carga se abortó por calidad insuficiente
INSERT INTO DQM_ALERTA (nivel, tabla, script_id, mensaje, fecha)
SELECT 'CRITICO', 'DWA_FACT_VENTAS', 'S26',
       'Carga inicial abortada: existen controles RECHAZAR en Ingesta 1 -- no se supera el umbral de calidad',
       datetime('now')
WHERE (SELECT COUNT(*) FROM DQM_CONTROL_CAMPO WHERE ingesta = 1 AND decision = 'RECHAZAR') > 0;

-- Huella de ejecucion
INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S26', datetime('now'), datetime('now'),
       CASE WHEN rechazos > 0 THEN 'ERROR'
            WHEN (SELECT COUNT(*) FROM DWA_FACT_VENTAS) > 0 THEN 'EXITO'
            ELSE 'ADVERTENCIA' END,
       (SELECT COUNT(*) FROM DWA_FACT_VENTAS),
       CASE WHEN rechazos > 0
            THEN 'Carga inicial abortada por ' || rechazos || ' control(es) RECHAZAR en Ingesta 1 (ver DQM_ALERTA)'
            ELSE 'Carga inicial OK: ' || (SELECT COUNT(*) FROM DWA_FACT_VENTAS) || ' filas en DWA_FACT_VENTAS y dimensiones pobladas desde TMP_'
       END
FROM (SELECT (SELECT COUNT(*) FROM DQM_CONTROL_CAMPO WHERE ingesta = 1 AND decision = 'RECHAZAR') AS rechazos);
