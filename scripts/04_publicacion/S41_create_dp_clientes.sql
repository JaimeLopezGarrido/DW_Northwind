-- =====================================================================
-- S41_create_dp_clientes.sql
-- Etapa 04 - Publicacion
--
-- Producto de Datos DP02_CLIENTES (consigna pto 12).
--
-- CASO DE NEGOCIO: perfil y valor del cliente. Una fila por cliente con su
-- ficha, el enriquecimiento de Ingesta 2 (score, segmento, PIB, capital,
-- poblacion del pais) y sus metricas de compra agregadas. Es el DP donde
-- mejor se exhiben los campos agregados a partir de Ingesta 2 (pto 12d).
--
-- GRAIN: una fila por cliente VIGENTE (vigente = 1). Las versiones historicas
-- (SCD2) no van al DP -- el perfil muestra el estado actual del cliente; el
-- historial de cambios ya vive en la Memoria (DWM_CLIENTE_HIST).
--
-- Incluye a TODOS los clientes vigentes, incluso los que no registran compras
-- (sus metricas quedan en 0 / NULL): un perfil de clientes debe listarlos a
-- todos, no solo a los que compraron.
--
-- Tabla FISICA re-ejecutable (DROP+CREATE).
-- =====================================================================

DROP TABLE IF EXISTS DP02_CLIENTES;

CREATE TABLE DP02_CLIENTES AS
SELECT
    -- Ficha del cliente
    c.customer_id,
    c.company_name      AS cliente,
    c.contact_name      AS contacto,
    c.ciudad,
    c.cliente_pais,
    -- Enriquecimiento de Ingesta 2 (consigna pto 12d)
    c.score,
    c.segmento,
    c.pais_pib,
    g.capital           AS pais_capital,
    g.poblacion         AS pais_poblacion,
    -- Metricas de compra agregadas (sobre la fact)
    COUNT(DISTINCT f.order_id)                  AS cant_ordenes,
    COALESCE(SUM(f.unidades), 0)                AS total_unidades,
    COALESCE(ROUND(SUM(f.monto_neto), 2), 0)    AS total_comprado,
    COALESCE(ROUND(AVG(f.monto_neto), 2), 0)    AS ticket_promedio_linea,
    -- Tiempo de entrega promedio de sus ordenes despachadas (derivado)
    ROUND(AVG(o.dias_entrega), 1)               AS dias_entrega_promedio,
    -- Ventana temporal de actividad
    MIN(o.order_date)                           AS primera_compra,
    MAX(o.order_date)                           AS ultima_compra
FROM DWA_DIM_CLIENTE c
LEFT JOIN DWA_DIM_GEOGRAFIA g ON c.cliente_pais = g.pais
LEFT JOIN DWA_FACT_VENTAS  f ON c.cliente_sk    = f.cliente_sk
LEFT JOIN DWA_DIM_ORDEN    o ON f.order_id       = o.order_id
WHERE c.vigente = 1
GROUP BY c.cliente_sk, c.customer_id, c.company_name, c.contact_name,
         c.ciudad, c.cliente_pais, c.score, c.segmento, c.pais_pib,
         g.capital, g.poblacion;

-- ---------------------------------------------------------------------
-- Huella en el DQM (pto 12b)
-- ---------------------------------------------------------------------
DELETE FROM DQM_DWA_CARGA WHERE tabla_dwa = 'DP02_CLIENTES';
INSERT INTO DQM_DWA_CARGA (ingesta, tabla_dwa, filas_origen, filas_cargadas, pct_carga, resultado, fecha, detalle)
VALUES
 (2, 'DP02_CLIENTES',
    (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1),
    (SELECT COUNT(*) FROM DP02_CLIENTES),
    ROUND(100.0 * (SELECT COUNT(*) FROM DP02_CLIENTES) / NULLIF((SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1), 0), 2),
    'EXITO', datetime('now'),
    'Producto de datos de clientes (grain cliente vigente). Incluye score, segmento, PIB, capital y poblacion (Ingesta 2).');

-- ---------------------------------------------------------------------
-- Huella en Metadata (pto 12c)
-- ---------------------------------------------------------------------
DELETE FROM MET_TABLA WHERE tabla = 'DP02_CLIENTES';
INSERT INTO MET_TABLA (tabla, capa, tipo, descripcion, origen)
VALUES ('DP02_CLIENTES', 'DP0x', 'producto_datos',
        'Producto de datos de clientes: perfil por cliente vigente con enriquecimiento de Ingesta 2 y metricas de compra', 'DWA_DIM_CLIENTE + FACT + enriquecimiento');

INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S41', datetime('now'), datetime('now'), 'EXITO',
       (SELECT COUNT(*) FROM DP02_CLIENTES),
       'DP02_CLIENTES publicado con ' || (SELECT COUNT(*) FROM DP02_CLIENTES) || ' clientes ('
       || (SELECT COUNT(*) FROM DP02_CLIENTES WHERE cant_ordenes = 0) || ' sin compras).';
