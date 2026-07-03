-- =====================================================================
-- S17_validate_referential.sql
-- Etapa 01 - Adquisicion
--
-- Valida la integridad referencial de TMP_ contando "huerfanos"
-- (valores no NULL que no encuentran padre) para cada FK del modelo.
-- Persiste el resultado en DQM_CONTROL_CAMPO con umbral 100% (no se
-- acepta ningun huerfano). Cierra la etapa de Adquisicion: si todo
-- esta en ACEPTAR, los datos de Ingesta 1 quedan listos para Ingenieria.
-- =====================================================================

INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 1, tabla, campo, 'FK', evaluados, evaluados - huerfanos,
       ROUND(100.0 * (evaluados - huerfanos) / evaluados, 2),
       100.0,
       CASE WHEN huerfanos = 0 THEN 'ACEPTAR' ELSE 'RECHAZAR' END,
       datetime('now'),
       CASE WHEN huerfanos = 0 THEN 'Sin huerfanos -- ' || referencia
            ELSE huerfanos || ' huerfano(s) sin padre en ' || referencia END
FROM (
    SELECT 'TMP_PRODUCTS' tabla, 'supplier_id' campo, 'TMP_SUPPLIERS(supplier_id)' referencia,
           (SELECT COUNT(*) FROM TMP_PRODUCTS WHERE supplier_id IS NOT NULL) evaluados,
           (SELECT COUNT(*) FROM TMP_PRODUCTS p WHERE p.supplier_id IS NOT NULL
              AND NOT EXISTS (SELECT 1 FROM TMP_SUPPLIERS s WHERE s.supplier_id = p.supplier_id)) huerfanos
    UNION ALL
    SELECT 'TMP_PRODUCTS', 'category_id', 'TMP_CATEGORIES(category_id)',
           (SELECT COUNT(*) FROM TMP_PRODUCTS WHERE category_id IS NOT NULL),
           (SELECT COUNT(*) FROM TMP_PRODUCTS p WHERE p.category_id IS NOT NULL
              AND NOT EXISTS (SELECT 1 FROM TMP_CATEGORIES c WHERE c.category_id = p.category_id))
    UNION ALL
    SELECT 'TMP_ORDERS', 'customer_id', 'TMP_CUSTOMERS(customer_id)',
           (SELECT COUNT(*) FROM TMP_ORDERS WHERE customer_id IS NOT NULL),
           (SELECT COUNT(*) FROM TMP_ORDERS o WHERE o.customer_id IS NOT NULL
              AND NOT EXISTS (SELECT 1 FROM TMP_CUSTOMERS c WHERE c.customer_id = o.customer_id))
    UNION ALL
    SELECT 'TMP_ORDERS', 'employee_id', 'TMP_EMPLOYEES(employee_id)',
           (SELECT COUNT(*) FROM TMP_ORDERS WHERE employee_id IS NOT NULL),
           (SELECT COUNT(*) FROM TMP_ORDERS o WHERE o.employee_id IS NOT NULL
              AND NOT EXISTS (SELECT 1 FROM TMP_EMPLOYEES e WHERE e.employee_id = o.employee_id))
    UNION ALL
    SELECT 'TMP_ORDERS', 'ship_via', 'TMP_SHIPPERS(shipper_id)',
           (SELECT COUNT(*) FROM TMP_ORDERS WHERE ship_via IS NOT NULL),
           (SELECT COUNT(*) FROM TMP_ORDERS o WHERE o.ship_via IS NOT NULL
              AND NOT EXISTS (SELECT 1 FROM TMP_SHIPPERS s WHERE s.shipper_id = o.ship_via))
    UNION ALL
    SELECT 'TMP_ORDER_DETAILS', 'order_id', 'TMP_ORDERS(order_id)',
           (SELECT COUNT(*) FROM TMP_ORDER_DETAILS WHERE order_id IS NOT NULL),
           (SELECT COUNT(*) FROM TMP_ORDER_DETAILS d WHERE d.order_id IS NOT NULL
              AND NOT EXISTS (SELECT 1 FROM TMP_ORDERS o WHERE o.order_id = d.order_id))
    UNION ALL
    SELECT 'TMP_ORDER_DETAILS', 'product_id', 'TMP_PRODUCTS(product_id)',
           (SELECT COUNT(*) FROM TMP_ORDER_DETAILS WHERE product_id IS NOT NULL),
           (SELECT COUNT(*) FROM TMP_ORDER_DETAILS d WHERE d.product_id IS NOT NULL
              AND NOT EXISTS (SELECT 1 FROM TMP_PRODUCTS p WHERE p.product_id = d.product_id))
    UNION ALL
    SELECT 'TMP_EMPLOYEES', 'reports_to', 'TMP_EMPLOYEES(employee_id) [auto-referencia, nullable]',
           (SELECT COUNT(*) FROM TMP_EMPLOYEES WHERE reports_to IS NOT NULL),
           (SELECT COUNT(*) FROM TMP_EMPLOYEES e WHERE e.reports_to IS NOT NULL
              AND NOT EXISTS (SELECT 1 FROM TMP_EMPLOYEES m WHERE m.employee_id = e.reports_to))
);

-- Alerta critica por cada FK con huerfanos
INSERT INTO DQM_ALERTA (nivel, tabla, script_id, mensaje, fecha)
SELECT 'CRITICO', tabla, 'S17',
       'FK ' || campo || ' con huerfanos -- ' || detalle,
       datetime('now')
FROM DQM_CONTROL_CAMPO
WHERE tipo_control = 'FK' AND decision = 'RECHAZAR'
  AND fecha_control = (SELECT MAX(fecha_control) FROM DQM_CONTROL_CAMPO WHERE tipo_control = 'FK');

INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S17', datetime('now'), datetime('now'),
       CASE WHEN rechazadas = 0 THEN 'EXITO' ELSE 'ERROR' END,
       evaluadas,
       'Validacion de integridad referencial sobre ' || evaluadas || ' relaciones FK -- ' || rechazadas
       || ' con huerfanos (ver DQM_ALERTA). '
       || CASE WHEN rechazadas = 0 THEN 'Ingesta 1 queda lista para la etapa de Ingenieria.'
               ELSE 'Revisar antes de avanzar a Ingenieria.' END
FROM (
    SELECT COUNT(*) AS evaluadas,
           SUM(CASE WHEN decision = 'RECHAZAR' THEN 1 ELSE 0 END) AS rechazadas
    FROM DQM_CONTROL_CAMPO
    WHERE tipo_control = 'FK'
      AND fecha_control = (SELECT MAX(fecha_control) FROM DQM_CONTROL_CAMPO WHERE tipo_control = 'FK')
);
