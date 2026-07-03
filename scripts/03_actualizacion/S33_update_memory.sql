-- =====================================================================
-- S33_update_memory.sql
-- Etapa 03 - Actualizacion
--
-- Puebla la capa de MEMORIA (DWM_) con el historial CAMPO-A-CAMPO de los
-- cambios que aplico S32 (consigna pto 9f: "persistir la historia de los
-- campos que han sido modificados").
--
-- COMO FUNCIONA: S32 ya versiono los cambios via SCD tipo 2, dejando en
-- cada dimension DOS filas por entidad modificada: la version historica
-- (vigente=0, con fecha_hasta = fecha del cambio) y la version nueva
-- (vigente=1). S33 RECONSTRUYE el detalle del cambio comparando ambas
-- versiones atributo por atributo y genera una fila en DWM_ por cada
-- atributo que efectivamente difiere.
--
--   * DWM_CLIENTE_HIST  <- compara las 2 versiones de cada cliente cambiado
--                          (company_name, contact_name, ciudad, region,
--                          cliente_pais). Una fila por atributo distinto.
--   * DWM_PRODUCTO_HIST <- compara las 2 versiones de cada producto cambiado
--                          (precio_unitario, product_name, category_name).
--
-- IMPORTANTE - que NO se registra como cambio:
--   La normalizacion de paises (USA->United States, etc.) fue una correccion
--   de calidad SCD Tipo 1 que S32 aplico por igual a TODAS las versiones de
--   un cliente. Por eso, al comparar version historica vs vigente, el
--   cliente_pais resulta IGUAL en ambas y NO genera fila en DWM_: la memoria
--   refleja solo cambios de NEGOCIO reales, no estandarizaciones de formato.
--   (Ej: ANATR cambia de ciudad -> se registra; su pais quedo 'Mexico' en
--    ambas versiones por la normalizacion -> no se registra.)
--
-- Re-ejecutable: limpia el historial de Ingesta 2 antes de reconstruirlo.
-- =====================================================================

-- 0) Limpieza para re-ejecucion (solo lo que aporta Ingesta 2)
DELETE FROM DWM_CLIENTE_HIST  WHERE ingesta = 2;
DELETE FROM DWM_PRODUCTO_HIST WHERE ingesta = 2;

-- =====================================================================
-- DWM_CLIENTE_HIST: una fila por atributo de cliente que cambio
-- =====================================================================
-- Se emparejan la version vigente (n) y la historica (v) del mismo cliente
-- y se evalua atributo por atributo con UNION ALL: cada SELECT emite una
-- fila solo si ese atributo difiere entre ambas versiones.
INSERT INTO DWM_CLIENTE_HIST (customer_id, campo_modificado, valor_anterior, valor_nuevo, fecha_desde, fecha_hasta, vigente, ingesta)
SELECT customer_id, campo_modificado, valor_anterior, valor_nuevo, fecha_desde, fecha_hasta, 1, 2
FROM (
    SELECT n.customer_id,
           'company_name' AS campo_modificado,
           v.company_name AS valor_anterior,
           n.company_name AS valor_nuevo,
           n.fecha_desde, v.fecha_hasta
    FROM DWA_DIM_CLIENTE n
    JOIN DWA_DIM_CLIENTE v ON v.customer_id = n.customer_id AND v.vigente = 0
    WHERE n.vigente = 1 AND IFNULL(n.company_name,'') <> IFNULL(v.company_name,'')

    UNION ALL
    SELECT n.customer_id, 'contact_name', v.contact_name, n.contact_name, n.fecha_desde, v.fecha_hasta
    FROM DWA_DIM_CLIENTE n
    JOIN DWA_DIM_CLIENTE v ON v.customer_id = n.customer_id AND v.vigente = 0
    WHERE n.vigente = 1 AND IFNULL(n.contact_name,'') <> IFNULL(v.contact_name,'')

    UNION ALL
    SELECT n.customer_id, 'ciudad', v.ciudad, n.ciudad, n.fecha_desde, v.fecha_hasta
    FROM DWA_DIM_CLIENTE n
    JOIN DWA_DIM_CLIENTE v ON v.customer_id = n.customer_id AND v.vigente = 0
    WHERE n.vigente = 1 AND IFNULL(n.ciudad,'') <> IFNULL(v.ciudad,'')

    UNION ALL
    SELECT n.customer_id, 'region', v.region, n.region, n.fecha_desde, v.fecha_hasta
    FROM DWA_DIM_CLIENTE n
    JOIN DWA_DIM_CLIENTE v ON v.customer_id = n.customer_id AND v.vigente = 0
    WHERE n.vigente = 1 AND IFNULL(n.region,'') <> IFNULL(v.region,'')

    UNION ALL
    SELECT n.customer_id, 'cliente_pais', v.cliente_pais, n.cliente_pais, n.fecha_desde, v.fecha_hasta
    FROM DWA_DIM_CLIENTE n
    JOIN DWA_DIM_CLIENTE v ON v.customer_id = n.customer_id AND v.vigente = 0
    WHERE n.vigente = 1 AND IFNULL(n.cliente_pais,'') <> IFNULL(v.cliente_pais,'')
);

-- =====================================================================
-- DWM_PRODUCTO_HIST: una fila por atributo de producto que cambio
-- =====================================================================
INSERT INTO DWM_PRODUCTO_HIST (product_id, campo_modificado, valor_anterior, valor_nuevo, fecha_desde, fecha_hasta, vigente, ingesta)
SELECT product_id, campo_modificado, valor_anterior, valor_nuevo, fecha_desde, fecha_hasta, 1, 2
FROM (
    SELECT n.product_id,
           'precio_unitario' AS campo_modificado,
           CAST(v.precio_unitario AS TEXT) AS valor_anterior,
           CAST(n.precio_unitario AS TEXT) AS valor_nuevo,
           n.fecha_desde, v.fecha_hasta
    FROM DWA_DIM_PRODUCTO n
    JOIN DWA_DIM_PRODUCTO v ON v.product_id = n.product_id AND v.vigente = 0
    WHERE n.vigente = 1 AND ROUND(n.precio_unitario,2) <> ROUND(v.precio_unitario,2)

    UNION ALL
    SELECT n.product_id, 'product_name', v.product_name, n.product_name, n.fecha_desde, v.fecha_hasta
    FROM DWA_DIM_PRODUCTO n
    JOIN DWA_DIM_PRODUCTO v ON v.product_id = n.product_id AND v.vigente = 0
    WHERE n.vigente = 1 AND IFNULL(n.product_name,'') <> IFNULL(v.product_name,'')

    UNION ALL
    SELECT n.product_id, 'category_name', v.category_name, n.category_name, n.fecha_desde, v.fecha_hasta
    FROM DWA_DIM_PRODUCTO n
    JOIN DWA_DIM_PRODUCTO v ON v.product_id = n.product_id AND v.vigente = 0
    WHERE n.vigente = 1 AND IFNULL(n.category_name,'') <> IFNULL(v.category_name,'')
);

-- =====================================================================
-- Huella en DQM + log
-- =====================================================================
INSERT INTO DQM_DWA_CARGA (ingesta, tabla_dwa, filas_origen, filas_cargadas, pct_carga, resultado, fecha, detalle)
VALUES
 (2, 'DWM_CLIENTE_HIST',
    (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 0 AND fecha_hasta = date('now')),
    (SELECT COUNT(*) FROM DWM_CLIENTE_HIST WHERE ingesta = 2),
    ROUND(100.0 * (SELECT COUNT(*) FROM DWM_CLIENTE_HIST WHERE ingesta = 2)
          / NULLIF((SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 0 AND fecha_hasta = date('now')), 0), 2),
    'EXITO', datetime('now'), 'Historial campo-a-campo de cambios de clientes (Ingesta 2)'),
 (2, 'DWM_PRODUCTO_HIST',
    (SELECT COUNT(*) FROM DWA_DIM_PRODUCTO WHERE vigente = 0 AND fecha_hasta = date('now')),
    (SELECT COUNT(*) FROM DWM_PRODUCTO_HIST WHERE ingesta = 2),
    ROUND(100.0 * (SELECT COUNT(*) FROM DWM_PRODUCTO_HIST WHERE ingesta = 2)
          / NULLIF((SELECT COUNT(*) FROM DWA_DIM_PRODUCTO WHERE vigente = 0 AND fecha_hasta = date('now')), 0), 2),
    'EXITO', datetime('now'), 'Historial campo-a-campo de cambios de precio de productos (Ingesta 2)');

INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S33', datetime('now'), datetime('now'), 'EXITO',
       (SELECT COUNT(*) FROM DWM_CLIENTE_HIST WHERE ingesta = 2)
       + (SELECT COUNT(*) FROM DWM_PRODUCTO_HIST WHERE ingesta = 2),
       'Memoria poblada (Ingesta 2): '
       || (SELECT COUNT(*) FROM DWM_CLIENTE_HIST WHERE ingesta = 2) || ' cambio(s) de atributos de cliente, '
       || (SELECT COUNT(*) FROM DWM_PRODUCTO_HIST WHERE ingesta = 2) || ' cambio(s) de atributos de producto. '
       || 'Las normalizaciones de formato (Tipo 1) no se registran como cambio de negocio.';
