-- =====================================================================
-- S25_create_dqm_full.sql
-- Etapa 02 - Ingenieria
--
-- Extiende el DQM para soportar los procesos ejecutados SOBRE el DWA
-- (consigna pto 7 y 20): una huella de cada carga de entidad, un
-- resumen de los indicadores de calidad y una estadistica que describe
-- cuantitativamente el conjunto cargado.
--   * DQM_DWA_CARGA   -> tabla: una fila por entidad del DWA cargada
--                        (filas de origen vs cargadas, % y resultado).
--                        La puebla S26_initial_load.sql y la Etapa 3.
--   * VW_DQM_RESUMEN  -> vista: calidad por tipo de control e ingesta
--                        (controles, aceptados, rechazados, % promedio).
--   * VW_DWA_RESUMEN  -> vista: conteo de filas por entidad del DWA.
--
-- Las tablas DQM base (inventario, log, control_campo, perfilado, alerta)
-- ya las crea S00; aqui solo se AGREGA lo propio del DWA. Repetible.
-- =====================================================================

-- Huella de carga por entidad del DWA
CREATE TABLE IF NOT EXISTS DQM_DWA_CARGA (
    carga_id        INTEGER PRIMARY KEY AUTOINCREMENT,
    ingesta         INTEGER NOT NULL,
    tabla_dwa       TEXT NOT NULL,
    filas_origen    INTEGER,
    filas_cargadas  INTEGER,
    pct_carga       REAL,
    resultado       TEXT,            -- EXITO | PARCIAL | RECHAZADO
    fecha           TEXT NOT NULL,
    detalle         TEXT
);

-- Resumen de indicadores de calidad por tipo de control e ingesta
DROP VIEW IF EXISTS VW_DQM_RESUMEN;
CREATE VIEW VW_DQM_RESUMEN AS
SELECT
    ingesta,
    tipo_control,
    COUNT(*)                                                    AS controles,
    SUM(CASE WHEN decision = 'ACEPTAR'  THEN 1 ELSE 0 END)      AS aceptados,
    SUM(CASE WHEN decision = 'RECHAZAR' THEN 1 ELSE 0 END)      AS rechazados,
    ROUND(AVG(pct_calidad), 2)                                  AS calidad_promedio,
    ROUND(MIN(pct_calidad), 2)                                  AS calidad_minima
FROM DQM_CONTROL_CAMPO
GROUP BY ingesta, tipo_control;

-- Estadistica descriptiva del DWA: filas por entidad
DROP VIEW IF EXISTS VW_DWA_RESUMEN;
CREATE VIEW VW_DWA_RESUMEN AS
SELECT 'DWA_DIM_TIEMPO'    AS tabla, COUNT(*) AS filas FROM DWA_DIM_TIEMPO
UNION ALL SELECT 'DWA_DIM_CLIENTE',   COUNT(*) FROM DWA_DIM_CLIENTE
UNION ALL SELECT 'DWA_DIM_PRODUCTO',  COUNT(*) FROM DWA_DIM_PRODUCTO
UNION ALL SELECT 'DWA_DIM_EMPLEADO',  COUNT(*) FROM DWA_DIM_EMPLEADO
UNION ALL SELECT 'DWA_DIM_SHIPPER',   COUNT(*) FROM DWA_DIM_SHIPPER
UNION ALL SELECT 'DWA_DIM_GEOGRAFIA', COUNT(*) FROM DWA_DIM_GEOGRAFIA
UNION ALL SELECT 'DWA_DIM_ORDEN',     COUNT(*) FROM DWA_DIM_ORDEN
UNION ALL SELECT 'DWA_FACT_VENTAS',   COUNT(*) FROM DWA_FACT_VENTAS;

-- Huella de ejecucion
INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
VALUES ('S25', datetime('now'), datetime('now'), 'EXITO', 3,
        'DQM extendido para el DWA: tabla DQM_DWA_CARGA + vistas VW_DQM_RESUMEN y VW_DWA_RESUMEN');
