-- =====================================================================
-- S31_validate_ingesta2.sql
-- Etapa 03 - Actualizacion
--
-- Valida la calidad de los datos de Ingesta 2 ANTES de aplicarlos al DWA
-- (consigna pto 9b: "repetir los pasos definidos para Ingesta1 que sean
-- adecuados"). Persiste cada control en DQM_CONTROL_CAMPO con ingesta=2,
-- siguiendo el mismo formato que S13/S14/S17 de la Etapa 1:
--
--   1) FORMATO  : los campos numericos de las novedades son convertibles
--                 (order_id, product_id, unit_price, quantity, score...).
--   2) PK       : las novedades no traen duplicados de clave.
--   3) INTEGRIDAD: control estrella -- cada orden nueva referencia a un
--                 cliente/empleado/producto que EXISTE en el DWA. Aca se
--                 detecta la orden huerfana 11078 (customer_id 'XXXXX').
--   4) COBERTURA : los paises de clientes encuentran datos en world-data
--                 (directo o por equivalencia). Detecta USA/UK/Ireland/MX.
--   5) FALTANTE  : datos ausentes en las novedades, clasificados en
--                 ESPERADO (nullable) vs PROBLEMATICO (obligatorio).
--   6) CONSISTENCIA: detecta el conflicto de score de MEREP (cliente con
--                 score duplicado/contradictorio); lo resuelve S36.
--   + OUTLIER por IQR (simetria con S15; muestra chica, valores conservados).
--
-- Umbrales: FORMATO 95%, PK/INTEGRIDAD/COBERTURA 100% (igual que Etapa 1).
-- La DECISION (ACEPTAR/RECHAZAR) por control la consume S32: una orden
-- con FK rota no se inserta tal cual; S32 intenta resolverla (ver alli).
--
-- Re-ejecutable: limpia los controles de ingesta=2 de este script antes
-- de volver a validar. Requiere que S30 haya cargado las tablas TXT_*_NOV,
-- TXT_SCORE y TXT_WORLD_DATA.
-- =====================================================================

-- 0) Limpieza de corridas anteriores de Ingesta 2 (solo controles de S31)
DELETE FROM DQM_CONTROL_CAMPO
WHERE ingesta = 2 AND tipo_control IN ('FORMATO', 'PK', 'INTEGRIDAD', 'COBERTURA', 'FALTANTE', 'CONSISTENCIA', 'OUTLIER');

-- ---------------------------------------------------------------------
-- 1) CONTROL DE FORMATO: campos que deben ser numericos en las novedades
--    Se cuenta como valido el valor que es NULL/'' (opcional) o castea a
--    numero sin perder informacion. Umbral 95%.
-- ---------------------------------------------------------------------
INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 2, tabla, campo, 'FORMATO', evaluados, validos,
       ROUND(100.0 * validos / NULLIF(evaluados, 0), 2),
       95.0,
       CASE WHEN evaluados = 0 OR 100.0 * validos / evaluados >= 95.0 THEN 'ACEPTAR' ELSE 'RECHAZAR' END,
       datetime('now'),
       CASE WHEN validos = evaluados THEN 'Todos los valores son numericos validos'
            ELSE (evaluados - validos) || ' valor(es) no convertibles a numero' END
FROM (
    -- ORDERS_NOV
    SELECT 'TXT_ORDERS_NOV' tabla, 'order_id' campo, COUNT(*) evaluados,
           SUM(CASE WHEN CAST(order_id AS INTEGER) = order_id OR order_id GLOB '[0-9]*' THEN 1 ELSE 0 END) validos
    FROM TXT_ORDERS_NOV
    UNION ALL
    SELECT 'TXT_ORDERS_NOV', 'employee_id', COUNT(*),
           SUM(CASE WHEN employee_id GLOB '[0-9]*' THEN 1 ELSE 0 END)
    FROM TXT_ORDERS_NOV
    UNION ALL
    SELECT 'TXT_ORDERS_NOV', 'freight', COUNT(*),
           SUM(CASE WHEN freight GLOB '*[0-9]*' AND freight NOT GLOB '*[a-zA-Z]*' THEN 1 ELSE 0 END)
    FROM TXT_ORDERS_NOV
    UNION ALL
    -- ORDER_DETAILS_NOV
    SELECT 'TXT_ORDER_DETAILS_NOV', 'product_id', COUNT(*),
           SUM(CASE WHEN product_id GLOB '[0-9]*' THEN 1 ELSE 0 END)
    FROM TXT_ORDER_DETAILS_NOV
    UNION ALL
    SELECT 'TXT_ORDER_DETAILS_NOV', 'quantity', COUNT(*),
           SUM(CASE WHEN quantity GLOB '[0-9]*' THEN 1 ELSE 0 END)
    FROM TXT_ORDER_DETAILS_NOV
    UNION ALL
    SELECT 'TXT_ORDER_DETAILS_NOV', 'unit_price', COUNT(*),
           SUM(CASE WHEN unit_price GLOB '*[0-9]*' AND unit_price NOT GLOB '*[a-zA-Z]*' THEN 1 ELSE 0 END)
    FROM TXT_ORDER_DETAILS_NOV
    UNION ALL
    SELECT 'TXT_ORDER_DETAILS_NOV', 'discount', COUNT(*),
           SUM(CASE WHEN discount GLOB '*[0-9]*' AND discount NOT GLOB '*[a-zA-Z]*' THEN 1 ELSE 0 END)
    FROM TXT_ORDER_DETAILS_NOV
    UNION ALL
    -- PRODUCTS_NOV
    SELECT 'TXT_PRODUCTS_NOV', 'product_id', COUNT(*),
           SUM(CASE WHEN product_id GLOB '[0-9]*' THEN 1 ELSE 0 END)
    FROM TXT_PRODUCTS_NOV
    UNION ALL
    SELECT 'TXT_PRODUCTS_NOV', 'unit_price', COUNT(*),
           SUM(CASE WHEN unit_price GLOB '*[0-9]*' AND unit_price NOT GLOB '*[a-zA-Z]*' THEN 1 ELSE 0 END)
    FROM TXT_PRODUCTS_NOV
    UNION ALL
    -- SCORE
    SELECT 'TXT_SCORE', 'score', COUNT(*),
           SUM(CASE WHEN score GLOB '[0-9]*' THEN 1 ELSE 0 END)
    FROM TXT_SCORE
);

-- ---------------------------------------------------------------------
-- 2) CONTROL DE PK: las novedades no deben traer duplicados de clave.
--    Umbral 100%.
-- ---------------------------------------------------------------------
INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 2, tabla, campo, 'PK', evaluados, evaluados - duplicados,
       ROUND(100.0 * (evaluados - duplicados) / NULLIF(evaluados, 0), 2),
       100.0,
       CASE WHEN duplicados = 0 THEN 'ACEPTAR' ELSE 'RECHAZAR' END,
       datetime('now'),
       CASE WHEN duplicados = 0 THEN 'Sin duplicados de PK'
            ELSE duplicados || ' valor(es) de PK repetidos'
                 || CASE WHEN valores_dup IS NOT NULL AND valores_dup <> ''
                         THEN ': ' || valores_dup ELSE '' END END
FROM (
    SELECT 'TXT_CUSTOMERS_NOV' tabla, 'customer_id' campo, COUNT(*) evaluados,
           (SELECT COUNT(*) FROM (SELECT 1 FROM TXT_CUSTOMERS_NOV GROUP BY customer_id HAVING COUNT(*) > 1)) duplicados,
           (SELECT GROUP_CONCAT(customer_id) FROM (SELECT customer_id FROM TXT_CUSTOMERS_NOV GROUP BY customer_id HAVING COUNT(*) > 1)) valores_dup
    FROM TXT_CUSTOMERS_NOV
    UNION ALL
    SELECT 'TXT_PRODUCTS_NOV', 'product_id', COUNT(*),
           (SELECT COUNT(*) FROM (SELECT 1 FROM TXT_PRODUCTS_NOV GROUP BY product_id HAVING COUNT(*) > 1)),
           (SELECT GROUP_CONCAT(product_id) FROM (SELECT product_id FROM TXT_PRODUCTS_NOV GROUP BY product_id HAVING COUNT(*) > 1))
    FROM TXT_PRODUCTS_NOV
    UNION ALL
    SELECT 'TXT_ORDERS_NOV', 'order_id', COUNT(*),
           (SELECT COUNT(*) FROM (SELECT 1 FROM TXT_ORDERS_NOV GROUP BY order_id HAVING COUNT(*) > 1)),
           (SELECT GROUP_CONCAT(order_id) FROM (SELECT order_id FROM TXT_ORDERS_NOV GROUP BY order_id HAVING COUNT(*) > 1))
    FROM TXT_ORDERS_NOV
    UNION ALL
    SELECT 'TXT_ORDER_DETAILS_NOV', 'order_id + product_id', COUNT(*),
           (SELECT COUNT(*) FROM (SELECT 1 FROM TXT_ORDER_DETAILS_NOV GROUP BY order_id, product_id HAVING COUNT(*) > 1)),
           NULL
    FROM TXT_ORDER_DETAILS_NOV
    UNION ALL
    SELECT 'TXT_SCORE', 'customer_id', COUNT(*),
           (SELECT COUNT(*) FROM (SELECT 1 FROM TXT_SCORE GROUP BY customer_id HAVING COUNT(*) > 1)),
           (SELECT GROUP_CONCAT(customer_id) FROM (SELECT customer_id FROM TXT_SCORE GROUP BY customer_id HAVING COUNT(*) > 1))
    FROM TXT_SCORE
);

-- ---------------------------------------------------------------------
-- 3) CONTROL DE INTEGRIDAD REFERENCIAL (el control estrella de Ingesta 2)
--    Cada orden nueva debe referenciar entidades que YA existen en el DWA.
--    Aca se detecta la orden huerfana 11078 (customer_id 'XXXXX').
--    Umbral 100%: si hay huerfanos, el control queda en RECHAZAR y S32
--    debera resolverlos (no se cargan tal cual).
-- ---------------------------------------------------------------------
INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 2, tabla, campo, 'INTEGRIDAD', evaluados, evaluados - huerfanos,
       ROUND(100.0 * (evaluados - huerfanos) / NULLIF(evaluados, 0), 2),
       100.0,
       CASE WHEN huerfanos = 0 THEN 'ACEPTAR' ELSE 'RECHAZAR' END,
       datetime('now'),
       CASE WHEN huerfanos = 0 THEN 'Todas las referencias existen en el DWA'
            ELSE huerfanos || ' fila(s) con referencia inexistente en el DWA' END
FROM (
    -- ORDERS_NOV.customer_id -> DWA_DIM_CLIENTE (detecta XXXXX)
    SELECT 'TXT_ORDERS_NOV' tabla, 'customer_id -> DWA_DIM_CLIENTE' campo,
           COUNT(*) evaluados,
           SUM(CASE WHEN c.customer_id IS NULL THEN 1 ELSE 0 END) huerfanos
    FROM TXT_ORDERS_NOV o
    LEFT JOIN DWA_DIM_CLIENTE c ON c.customer_id = o.customer_id AND c.vigente = 1
    UNION ALL
    -- ORDERS_NOV.employee_id -> DWA_DIM_EMPLEADO
    SELECT 'TXT_ORDERS_NOV', 'employee_id -> DWA_DIM_EMPLEADO',
           COUNT(*),
           SUM(CASE WHEN e.employee_id IS NULL THEN 1 ELSE 0 END)
    FROM TXT_ORDERS_NOV o
    LEFT JOIN DWA_DIM_EMPLEADO e ON e.employee_id = CAST(o.employee_id AS INTEGER)
    UNION ALL
    -- ORDER_DETAILS_NOV.product_id -> DWA_DIM_PRODUCTO
    -- (los productos nuevos/actualizados de PRODUCTS_NOV los aplica S32 antes
    --  de la fact; aca se valida contra el estado actual del DWA)
    SELECT 'TXT_ORDER_DETAILS_NOV', 'product_id -> DWA_DIM_PRODUCTO',
           COUNT(*),
           SUM(CASE WHEN p.product_id IS NULL THEN 1 ELSE 0 END)
    FROM TXT_ORDER_DETAILS_NOV d
    LEFT JOIN DWA_DIM_PRODUCTO p ON p.product_id = CAST(d.product_id AS INTEGER) AND p.vigente = 1
    UNION ALL
    -- ORDER_DETAILS_NOV.order_id -> ORDERS_NOV (que las lineas tengan cabecera)
    SELECT 'TXT_ORDER_DETAILS_NOV', 'order_id -> TXT_ORDERS_NOV',
           COUNT(*),
           SUM(CASE WHEN o.order_id IS NULL THEN 1 ELSE 0 END)
    FROM TXT_ORDER_DETAILS_NOV d
    LEFT JOIN TXT_ORDERS_NOV o ON o.order_id = d.order_id
);

-- ---------------------------------------------------------------------
-- 4) CONTROL DE COBERTURA DE PAISES (integracion con world-data-2023)
--    Mide cuantos paises distintos de clientes del DWA encuentran su fila
--    en TXT_WORLD_DATA, ya sea por nombre exacto o por una equivalencia
--    conocida (USA->United States, UK->United Kingdom, Ireland->Republic
--    of Ireland, MX->Mexico). Deja huella del problema de matching que
--    resolveran S32 (normalizacion) y S35 (mapeo defensivo). Umbral 100%:
--    todo pais de cliente deberia poder enriquecerse.
-- ---------------------------------------------------------------------
INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 2, 'DWA_DIM_CLIENTE', 'cliente_pais -> TXT_WORLD_DATA', 'COBERTURA',
       evaluados, cubiertos,
       ROUND(100.0 * cubiertos / NULLIF(evaluados, 0), 2),
       100.0,
       CASE WHEN cubiertos = evaluados THEN 'ACEPTAR' ELSE 'RECHAZAR' END,
       datetime('now'),
       CASE WHEN cubiertos = evaluados THEN 'Todos los paises de clientes tienen datos en world-data (directo o por equivalencia)'
            ELSE (evaluados - cubiertos) || ' pais(es) de clientes sin datos en world-data -- requieren normalizacion/mapeo' END
FROM (
    SELECT COUNT(*) AS evaluados,
           SUM(CASE WHEN cubierto = 1 THEN 1 ELSE 0 END) AS cubiertos
    FROM (
        SELECT p.pais,
               CASE WHEN EXISTS (
                   SELECT 1 FROM TXT_WORLD_DATA w
                   WHERE TRIM(w.country) = p.pais
                      OR (p.pais = 'USA'     AND TRIM(w.country) = 'United States')
                      OR (p.pais = 'UK'      AND TRIM(w.country) = 'United Kingdom')
                      OR (p.pais = 'Ireland' AND TRIM(w.country) = 'Republic of Ireland')
                      OR (p.pais = 'MX'      AND TRIM(w.country) = 'Mexico')
               ) THEN 1 ELSE 0 END AS cubierto
        FROM (SELECT DISTINCT cliente_pais AS pais FROM DWA_DIM_CLIENTE WHERE vigente = 1) p
    )
);

-- ---------------------------------------------------------------------
-- 5) CONTROL DE FALTANTES en las novedades de Ingesta 2 (consigna pto 9b,
--    simetria con el control de faltantes de Ingesta 1 en S15). Distingue
--    faltante ESPERADO (nullable) de PROBLEMATICO (obligatorio), con la
--    explicacion persistida en detalle. Aca tambien se documenta el
--    CONFLICTO de score de MEREP (cliente duplicado con valores 4 y 0).
-- ---------------------------------------------------------------------
INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 2, tabla, campo, 'FALTANTE', total, total - faltantes,
       ROUND(100.0 * (total - faltantes) / NULLIF(total, 0), 2),
       CASE clase WHEN 'PROBLEMATICO' THEN 100.0 ELSE NULL END,
       CASE WHEN clase = 'PROBLEMATICO' AND faltantes > 0 THEN 'RECHAZAR' ELSE 'ACEPTAR' END,
       datetime('now'),
       faltantes || ' faltante(s) de ' || total || ' -- ' || nota
FROM (
    -- Obligatorios de las novedades de ordenes/lineas
    SELECT 'TXT_ORDERS_NOV' tabla, 'customer_id' campo, COUNT(*) total,
           SUM(customer_id = '' OR customer_id = 'NULL') faltantes, 'PROBLEMATICO' clase,
           'FK obligatoria a cliente en orden nueva.' nota
    FROM TXT_ORDERS_NOV
    UNION ALL
    SELECT 'TXT_ORDER_DETAILS_NOV', 'product_id', COUNT(*),
           SUM(product_id = '' OR product_id = 'NULL'), 'PROBLEMATICO',
           'FK obligatoria a producto en linea nueva.'
    FROM TXT_ORDER_DETAILS_NOV
    UNION ALL
    SELECT 'TXT_ORDER_DETAILS_NOV', 'quantity', COUNT(*),
           SUM(quantity = '' OR quantity = 'NULL'), 'PROBLEMATICO',
           'Medida obligatoria de la venta nueva.'
    FROM TXT_ORDER_DETAILS_NOV
    UNION ALL
    SELECT 'TXT_SCORE', 'score', COUNT(*),
           SUM(score = '' OR score = 'NULL'), 'PROBLEMATICO',
           'Score obligatorio en el dataset de enriquecimiento.'
    FROM TXT_SCORE
    -- Esperados (nullable) de las novedades de clientes
    UNION ALL
    SELECT 'TXT_CUSTOMERS_NOV', 'region', COUNT(*),
           SUM(region = '' OR region = 'NULL' OR region IS NULL), 'ESPERADO',
           'Region postal opcional en la novedad de cliente. Se conserva.'
    FROM TXT_CUSTOMERS_NOV
);

-- Documentar el CONFLICTO de score de MEREP como control especifico de
-- consistencia (cliente con mas de un score contradictorio en TXT_SCORE).
-- Lo resolvera S36 (politica de desempate); aqui solo se detecta y registra.
INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 2, 'TXT_SCORE', 'customer_id (consistencia)', 'CONSISTENCIA',
       (SELECT COUNT(*) FROM TXT_SCORE),
       (SELECT COUNT(*) FROM TXT_SCORE) - (
           SELECT COALESCE(SUM(cnt - 1), 0) FROM (
               SELECT COUNT(*) cnt FROM TXT_SCORE GROUP BY customer_id HAVING COUNT(*) > 1
           )
       ),
       ROUND(100.0 * ((SELECT COUNT(*) FROM TXT_SCORE) - (
           SELECT COALESCE(SUM(cnt - 1), 0) FROM (
               SELECT COUNT(*) cnt FROM TXT_SCORE GROUP BY customer_id HAVING COUNT(*) > 1
           )
       )) / NULLIF((SELECT COUNT(*) FROM TXT_SCORE), 0), 2),
       100.0,
       CASE WHEN EXISTS (SELECT 1 FROM TXT_SCORE GROUP BY customer_id HAVING COUNT(*) > 1)
            THEN 'RECHAZAR' ELSE 'ACEPTAR' END,
       datetime('now'),
       COALESCE((
           SELECT 'Cliente(s) con score duplicado/contradictorio: ' ||
                  GROUP_CONCAT(customer_id || ' (' || valores || ')', ', ') ||
                  '. S36 aplicara politica de desempate.'
           FROM (
               SELECT customer_id, GROUP_CONCAT(score) valores
               FROM TXT_SCORE GROUP BY customer_id HAVING COUNT(*) > 1
           )
       ), 'Sin duplicados de score');

-- ---------------------------------------------------------------------
-- 6) CONTROL DE OUTLIERS en las novedades numericas de Ingesta 2 (IQR).
--    Nota: las novedades son muestras chicas (6 ordenes, 14 lineas), por
--    lo que el IQR es poco significativo; se persiste a modo de simetria
--    con S15 y se conservan los valores (decision ACEPTAR). El score (0-5)
--    es ordinal acotado: no se evalua como outlier.
-- ---------------------------------------------------------------------
INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 2, d.tabla, d.campo, 'OUTLIER',
       COUNT(*),
       COUNT(*) - SUM(CASE WHEN d.val < (q.q1 - 1.5*(q.q3-q.q1)) OR d.val > (q.q3 + 1.5*(q.q3-q.q1)) THEN 1 ELSE 0 END),
       ROUND(100.0 * (COUNT(*) - SUM(CASE WHEN d.val < (q.q1 - 1.5*(q.q3-q.q1)) OR d.val > (q.q3 + 1.5*(q.q3-q.q1)) THEN 1 ELSE 0 END)) / NULLIF(COUNT(*),0), 2),
       NULL, 'ACEPTAR', datetime('now'),
       SUM(CASE WHEN d.val < (q.q1 - 1.5*(q.q3-q.q1)) OR d.val > (q.q3 + 1.5*(q.q3-q.q1)) THEN 1 ELSE 0 END)
       || ' outlier(s) de ' || COUNT(*) || ' por IQR (muestra chica de Ingesta 2; valores conservados).'
FROM (
    SELECT 'TXT_ORDER_DETAILS_NOV' tabla, 'unit_price' campo, CAST(unit_price AS REAL) val FROM TXT_ORDER_DETAILS_NOV
    UNION ALL SELECT 'TXT_ORDER_DETAILS_NOV', 'quantity', CAST(quantity AS REAL) FROM TXT_ORDER_DETAILS_NOV
) d
JOIN (
    SELECT tabla, campo,
           MAX(CASE WHEN rn = q1_pos THEN val END) AS q1,
           MAX(CASE WHEN rn = q3_pos THEN val END) AS q3
    FROM (
        SELECT tabla, campo, val,
               ROW_NUMBER() OVER (PARTITION BY tabla, campo ORDER BY val) AS rn,
               CAST(0.25 * (COUNT(*) OVER (PARTITION BY tabla, campo) + 1) AS INTEGER) AS q1_pos,
               CAST(0.75 * (COUNT(*) OVER (PARTITION BY tabla, campo) + 1) AS INTEGER) AS q3_pos
        FROM (
            SELECT 'TXT_ORDER_DETAILS_NOV' tabla, 'unit_price' campo, CAST(unit_price AS REAL) val FROM TXT_ORDER_DETAILS_NOV
            UNION ALL SELECT 'TXT_ORDER_DETAILS_NOV', 'quantity', CAST(quantity AS REAL) FROM TXT_ORDER_DETAILS_NOV
        )
    )
    GROUP BY tabla, campo
) q ON q.tabla = d.tabla AND q.campo = d.campo
GROUP BY d.tabla, d.campo, q.q1, q.q3;

-- ---------------------------------------------------------------------
-- Alertas por cada control RECHAZADO de Ingesta 2 (de este lote)
-- ---------------------------------------------------------------------
INSERT INTO DQM_ALERTA (nivel, tabla, script_id, mensaje, fecha)
SELECT CASE WHEN tipo_control = 'INTEGRIDAD'   THEN 'CRITICO'
            WHEN tipo_control = 'CONSISTENCIA' THEN 'ALTO'
            WHEN tipo_control = 'COBERTURA'    THEN 'MEDIO'
            ELSE 'ALTO' END,
       tabla, 'S31',
       'Ingesta 2 - ' || tipo_control || ' en ' || campo || ': ' || detalle
       || ' (control ' || decision || ')',
       datetime('now')
FROM DQM_CONTROL_CAMPO
WHERE ingesta = 2
  AND tipo_control IN ('FORMATO', 'PK', 'INTEGRIDAD', 'COBERTURA', 'FALTANTE', 'CONSISTENCIA')
  AND decision = 'RECHAZAR';

-- ---------------------------------------------------------------------
-- Huella de ejecucion: EXITO si no hay rechazos, ADVERTENCIA si los hay
-- (no es ERROR porque S32 esta preparado para resolver los huerfanos;
--  la decision de cancelar/parcial/total se materializa en S32).
-- ---------------------------------------------------------------------
INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S31', datetime('now'), datetime('now'),
       CASE WHEN rechazos = 0 THEN 'EXITO' ELSE 'ADVERTENCIA' END,
       controles,
       'Validacion Ingesta 2: ' || controles || ' controles (' || rechazos
       || ' RECHAZAR). ' ||
       CASE WHEN rechazos = 0 THEN 'Datos aptos para aplicar al DWA.'
            ELSE 'Hay referencias a resolver -- ver DQM_ALERTA; S32 decide el alcance de la actualizacion.' END
FROM (
    SELECT COUNT(*) AS controles,
           SUM(CASE WHEN decision = 'RECHAZAR' THEN 1 ELSE 0 END) AS rechazos
    FROM DQM_CONTROL_CAMPO
    WHERE ingesta = 2 AND tipo_control IN ('FORMATO', 'PK', 'INTEGRIDAD', 'COBERTURA', 'FALTANTE', 'CONSISTENCIA', 'OUTLIER')
);
