-- =====================================================================
-- S14_validate_pk.sql
-- Etapa 01 - Adquisicion
--
-- Valida que la futura clave primaria de cada tabla TMP_ no tenga
-- valores duplicados en TXT_ (de lo contrario el INSERT a TMP_ con PK
-- fallaria). Persiste el resultado en DQM_CONTROL_CAMPO. Umbral: 100%
-- de unicidad (no se acepta ningun duplicado de PK).
-- =====================================================================

INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 1, tabla, campo, 'PK', evaluados, evaluados - duplicados,
       ROUND(100.0 * (evaluados - duplicados) / evaluados, 2),
       100.0,
       CASE WHEN duplicados = 0 THEN 'ACEPTAR' ELSE 'RECHAZAR' END,
       datetime('now'),
       CASE WHEN duplicados = 0 THEN 'Sin duplicados de PK'
            ELSE duplicados || ' valor(es) de PK con mas de una ocurrencia' END
FROM (
    SELECT 'TXT_CATEGORIES' tabla, 'category_id' campo,
           COUNT(*) evaluados,
           (SELECT COUNT(*) FROM (SELECT 1 FROM TXT_CATEGORIES GROUP BY category_id HAVING COUNT(*) > 1)) duplicados
    FROM TXT_CATEGORIES
    UNION ALL
    SELECT 'TXT_SUPPLIERS', 'supplier_id',
           COUNT(*),
           (SELECT COUNT(*) FROM (SELECT 1 FROM TXT_SUPPLIERS GROUP BY supplier_id HAVING COUNT(*) > 1))
    FROM TXT_SUPPLIERS
    UNION ALL
    SELECT 'TXT_SHIPPERS', 'shipper_id',
           COUNT(*),
           (SELECT COUNT(*) FROM (SELECT 1 FROM TXT_SHIPPERS GROUP BY shipper_id HAVING COUNT(*) > 1))
    FROM TXT_SHIPPERS
    UNION ALL
    SELECT 'TXT_CUSTOMERS', 'customer_id',
           COUNT(*),
           (SELECT COUNT(*) FROM (SELECT 1 FROM TXT_CUSTOMERS GROUP BY customer_id HAVING COUNT(*) > 1))
    FROM TXT_CUSTOMERS
    UNION ALL
    SELECT 'TXT_EMPLOYEES', 'employee_id',
           COUNT(*),
           (SELECT COUNT(*) FROM (SELECT 1 FROM TXT_EMPLOYEES GROUP BY employee_id HAVING COUNT(*) > 1))
    FROM TXT_EMPLOYEES
    UNION ALL
    SELECT 'TXT_PRODUCTS', 'product_id',
           COUNT(*),
           (SELECT COUNT(*) FROM (SELECT 1 FROM TXT_PRODUCTS GROUP BY product_id HAVING COUNT(*) > 1))
    FROM TXT_PRODUCTS
    UNION ALL
    SELECT 'TXT_ORDERS', 'order_id',
           COUNT(*),
           (SELECT COUNT(*) FROM (SELECT 1 FROM TXT_ORDERS GROUP BY order_id HAVING COUNT(*) > 1))
    FROM TXT_ORDERS
    UNION ALL
    SELECT 'TXT_ORDER_DETAILS', 'order_id + product_id',
           COUNT(*),
           (SELECT COUNT(*) FROM (SELECT 1 FROM TXT_ORDER_DETAILS GROUP BY order_id, product_id HAVING COUNT(*) > 1))
    FROM TXT_ORDER_DETAILS
);

-- Alerta critica si alguna PK tiene duplicados (bloquea el pase a TMP_)
INSERT INTO DQM_ALERTA (nivel, tabla, script_id, mensaje, fecha)
SELECT 'CRITICO', tabla, 'S14',
       'Clave primaria ' || campo || ' con duplicados (' || (valores_evaluados - valores_validos) || ') -- revisar antes de pasar a TMP_',
       datetime('now')
FROM DQM_CONTROL_CAMPO
WHERE tipo_control = 'PK' AND decision = 'RECHAZAR'
  AND fecha_control = (SELECT MAX(fecha_control) FROM DQM_CONTROL_CAMPO WHERE tipo_control = 'PK');

INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S14', datetime('now'), datetime('now'),
       CASE WHEN rechazadas = 0 THEN 'EXITO' ELSE 'ERROR' END,
       evaluadas,
       'Validacion de unicidad de PK sobre ' || evaluadas || ' tablas -- ' || rechazadas || ' con duplicados (ver DQM_ALERTA)'
FROM (
    SELECT COUNT(*) AS evaluadas,
           SUM(CASE WHEN decision = 'RECHAZAR' THEN 1 ELSE 0 END) AS rechazadas
    FROM DQM_CONTROL_CAMPO
    WHERE tipo_control = 'PK'
      AND fecha_control = (SELECT MAX(fecha_control) FROM DQM_CONTROL_CAMPO WHERE tipo_control = 'PK')
);
