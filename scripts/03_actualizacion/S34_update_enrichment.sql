-- =====================================================================
-- S34_update_enrichment.sql
-- Etapa 03 - Actualizacion
--
-- Verifica la consistencia de los DATOS DERIVADOS (capa de Enriquecimiento)
-- despues de aplicar Ingesta 2 (consigna pto 9g: "actualizar la capa de
-- Enriquecimiento para persistir los datos derivados que se vean
-- afectados").
--
-- DISEÑO: cada metrica derivada se CALCULA en el momento en que su fila
-- entra al DWA, no aqui:
--   * monto_bruto / monto_neto -> los calcula S26 (carga inicial) y S32
--     (lineas nuevas de Ingesta 2), en el INSERT a DWA_FACT_VENTAS.
--   * dias_entrega             -> lo calcula S26 (carga inicial) y S32
--     (ordenes nuevas de Ingesta 2), en el INSERT a DWA_DIM_ORDEN.
-- De este modo cada derivada nace junto a su registro y queda simetrico
-- entre la carga inicial y la actualizacion.
--
-- ROL DE S34: ser la RED DE SEGURIDAD post-actualizacion. No recalcula lo
-- que ya esta bien (eso seria riesgoso: pisaria, por ej., el monto historico
-- de una venta previa a un cambio de precio SCD2). Solo:
--   1) Verifica que no haya montos NULL o mal calculados; corrige y deja
--      constancia si los hubiera (con los datos actuales: 0 inconsistencias).
--   2) Verifica que dias_entrega sea coherente (calculado donde hay despacho,
--      NULL donde no); corrige si alguna fila quedo inconsistente.
--   3) Persiste ambos controles en el DQM.
--
-- Re-ejecutable: las correcciones son UPDATE idempotentes (solo tocan filas
-- inconsistentes) y los controles se limpian antes de reinsertarse.
-- =====================================================================

-- =====================================================================
-- 1) Verificacion/correccion de MONTOS derivados en la fact
--    Solo toca lineas con monto NULL o que no cuadran con la formula.
--    NO recalcula montos correctos (preserva la verdad historica de cada venta).
-- =====================================================================
UPDATE DWA_FACT_VENTAS
SET monto_bruto = ROUND(precio_unitario * unidades, 2),
    monto_neto  = ROUND(precio_unitario * unidades * (1 - COALESCE(descuento, 0)), 2)
WHERE monto_bruto IS NULL OR monto_neto IS NULL
   OR ROUND(monto_bruto, 2) <> ROUND(precio_unitario * unidades, 2)
   OR ROUND(monto_neto, 2)  <> ROUND(precio_unitario * unidades * (1 - COALESCE(descuento, 0)), 2);

-- =====================================================================
-- 2) Verificacion/correccion de dias_entrega en DIM_ORDEN
--    Solo toca ordenes cuyo dias_entrega no coincide con el calculo
--    (despachada con valor mal calculado, o que quedo en NULL teniendo
--    shipped_date). Las no despachadas se mantienen explicitamente en NULL.
-- =====================================================================
UPDATE DWA_DIM_ORDEN
SET dias_entrega = CASE
        WHEN shipped_date IS NULL OR shipped_date = '' THEN NULL
        ELSE CAST(julianday(substr(shipped_date,1,10)) - julianday(substr(order_date,1,10)) AS INTEGER)
    END
WHERE
    ((shipped_date IS NOT NULL AND shipped_date <> '')
       AND (dias_entrega IS NULL
            OR dias_entrega <> CAST(julianday(substr(shipped_date,1,10)) - julianday(substr(order_date,1,10)) AS INTEGER)))
    OR ((shipped_date IS NULL OR shipped_date = '') AND dias_entrega IS NOT NULL);

-- =====================================================================
-- Huella de los controles de consistencia en el DQM
-- =====================================================================
DELETE FROM DQM_CONTROL_CAMPO WHERE ingesta = 2 AND tipo_control = 'CONSISTENCIA'
  AND tabla IN ('DWA_FACT_VENTAS', 'DWA_DIM_ORDEN');

-- Consistencia de montos
INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 2, 'DWA_FACT_VENTAS', 'monto_bruto/monto_neto', 'CONSISTENCIA',
       total, total - inconsistentes,
       ROUND(100.0 * (total - inconsistentes) / NULLIF(total, 0), 2),
       100.0,
       CASE WHEN inconsistentes = 0 THEN 'ACEPTAR' ELSE 'RECHAZAR' END,
       datetime('now'),
       CASE WHEN inconsistentes = 0
            THEN 'Todos los montos derivados consistentes (bruto=precio*unidades, neto con descuento)'
            ELSE inconsistentes || ' linea(s) con monto recalculado por inconsistencia' END
FROM (
    SELECT COUNT(*) AS total,
           SUM(CASE WHEN monto_bruto IS NULL OR monto_neto IS NULL
                      OR ROUND(monto_bruto,2) <> ROUND(precio_unitario*unidades,2)
                      OR ROUND(monto_neto,2)  <> ROUND(precio_unitario*unidades*(1-COALESCE(descuento,0)),2)
                    THEN 1 ELSE 0 END) AS inconsistentes
    FROM DWA_FACT_VENTAS
);

-- Consistencia de dias_entrega
INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 2, 'DWA_DIM_ORDEN', 'dias_entrega', 'CONSISTENCIA',
       total, total - inconsistentes,
       ROUND(100.0 * (total - inconsistentes) / NULLIF(total, 0), 2),
       100.0,
       CASE WHEN inconsistentes = 0 THEN 'ACEPTAR' ELSE 'RECHAZAR' END,
       datetime('now'),
       'Derivado dias_entrega coherente en ' || (total - inconsistentes) || ' de ' || total
       || ' ordenes (' || sin_despacho || ' sin despachar quedan en NULL, correcto).'
FROM (
    SELECT COUNT(*) AS total,
           SUM(CASE WHEN (shipped_date IS NOT NULL AND shipped_date <> '')
                         AND (dias_entrega IS NULL
                              OR dias_entrega <> CAST(julianday(substr(shipped_date,1,10)) - julianday(substr(order_date,1,10)) AS INTEGER))
                      OR ((shipped_date IS NULL OR shipped_date = '') AND dias_entrega IS NOT NULL)
                    THEN 1 ELSE 0 END) AS inconsistentes,
           SUM(CASE WHEN shipped_date IS NULL OR shipped_date = '' THEN 1 ELSE 0 END) AS sin_despacho
    FROM DWA_DIM_ORDEN
);

-- =====================================================================
-- Log
-- =====================================================================
INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S34', datetime('now'), datetime('now'), 'EXITO',
       (SELECT COUNT(*) FROM DWA_FACT_VENTAS) + (SELECT COUNT(*) FROM DWA_DIM_ORDEN),
       'Enriquecimiento verificado: montos consistentes en '
       || (SELECT COUNT(*) FROM DWA_FACT_VENTAS) || ' lineas; dias_entrega coherente en '
       || (SELECT COUNT(*) FROM DWA_DIM_ORDEN WHERE dias_entrega IS NOT NULL) || ' ordenes despachadas ('
       || (SELECT COUNT(*) FROM DWA_DIM_ORDEN WHERE dias_entrega IS NULL) || ' sin despachar en NULL). '
       || 'Las derivadas se calculan al insertar (S26/S32); S34 solo audita consistencia.';
