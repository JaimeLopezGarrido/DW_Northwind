-- =====================================================================
-- S24_create_enrichment.sql
-- Etapa 02 - Ingenieria
--
-- Crea la capa de ENRIQUECIMIENTO / analitica expuesta como VISTAS,
-- lista para consumir desde Power BI. Las vistas combinan la fact con
-- sus dimensiones y derivan indicadores, sin duplicar datos:
--   * VW_FACT_VENTAS_COMPLETA   -> una fila por linea de venta con todos
--                                  los atributos de las dimensiones unidos.
--   * VW_KPI_CATEGORIA_MES      -> KPIs de ventas agregados por categoria
--                                  y mes (unidades, montos, descuento).
--   * VW_ENRIQUECIMIENTO_STATUS -> % de filas que ya tienen cargados los
--                                  datos de enriquecimiento (Ingesta 2).
--
-- Las vistas se definen ahora; al correr antes de la carga (S26) o antes
-- de la Etapa 3 simplemente devuelven 0 filas o NULL en lo aun no cargado.
-- Repetible: DROP VIEW IF EXISTS antes de cada CREATE.
-- =====================================================================

DROP VIEW IF EXISTS VW_FACT_VENTAS_COMPLETA;
CREATE VIEW VW_FACT_VENTAS_COMPLETA AS
SELECT
    f.venta_sk,
    t.fecha, t.anio, t.trimestre, t.mes, t.nombre_mes,
    p.product_name, p.category_name,
    c.company_name, c.cliente_pais, c.segmento, c.score,
    g.capital   AS cliente_pais_capital,
    g.poblacion AS cliente_pais_poblacion,
    c.pais_pib  AS cliente_pais_pib,
    e.empleado_nombre,
    s.company_name AS shipper_nombre,
    f.order_id, f.product_id,
    f.unidades, f.precio_unitario, f.descuento,
    f.monto_bruto, f.monto_neto
FROM DWA_FACT_VENTAS f
LEFT JOIN DWA_DIM_TIEMPO    t ON t.tiempo_id   = f.tiempo_id
LEFT JOIN DWA_DIM_PRODUCTO  p ON p.producto_sk = f.producto_sk
LEFT JOIN DWA_DIM_CLIENTE   c ON c.cliente_sk  = f.cliente_sk
LEFT JOIN DWA_DIM_GEOGRAFIA g ON g.pais        = c.cliente_pais
LEFT JOIN DWA_DIM_EMPLEADO  e ON e.empleado_sk = f.empleado_sk
LEFT JOIN DWA_DIM_SHIPPER   s ON s.shipper_sk  = f.shipper_sk;

DROP VIEW IF EXISTS VW_KPI_CATEGORIA_MES;
CREATE VIEW VW_KPI_CATEGORIA_MES AS
SELECT
    anio, mes, nombre_mes,
    category_name,
    COUNT(*)                              AS lineas,
    SUM(unidades)                         AS unidades_vendidas,
    ROUND(SUM(monto_bruto), 2)            AS monto_bruto_total,
    ROUND(SUM(monto_neto), 2)             AS monto_neto_total,
    ROUND(AVG(descuento) * 100, 2)        AS descuento_prom_pct
FROM VW_FACT_VENTAS_COMPLETA
GROUP BY anio, mes, nombre_mes, category_name;

DROP VIEW IF EXISTS VW_ENRIQUECIMIENTO_STATUS;
CREATE VIEW VW_ENRIQUECIMIENTO_STATUS AS
SELECT 'DWA_DIM_CLIENTE' AS tabla, 'score' AS atributo,
       COUNT(*) AS total,
       SUM(CASE WHEN score IS NOT NULL THEN 1 ELSE 0 END) AS con_dato,
       ROUND(100.0 * SUM(CASE WHEN score IS NOT NULL THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0), 2) AS pct_completo
FROM DWA_DIM_CLIENTE
UNION ALL
SELECT 'DWA_DIM_CLIENTE', 'segmento',
       COUNT(*),
       SUM(CASE WHEN segmento IS NOT NULL AND segmento <> 'SIN_DATOS' THEN 1 ELSE 0 END),
       ROUND(100.0 * SUM(CASE WHEN segmento IS NOT NULL AND segmento <> 'SIN_DATOS' THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0), 2)
FROM DWA_DIM_CLIENTE
UNION ALL
SELECT 'DWA_DIM_CLIENTE', 'pais_pib',
       COUNT(*),
       SUM(CASE WHEN pais_pib IS NOT NULL THEN 1 ELSE 0 END),
       ROUND(100.0 * SUM(CASE WHEN pais_pib IS NOT NULL THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0), 2)
FROM DWA_DIM_CLIENTE
UNION ALL
SELECT 'DWA_DIM_GEOGRAFIA', 'capital',
       COUNT(*),
       SUM(CASE WHEN capital IS NOT NULL THEN 1 ELSE 0 END),
       ROUND(100.0 * SUM(CASE WHEN capital IS NOT NULL THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0), 2)
FROM DWA_DIM_GEOGRAFIA
UNION ALL
SELECT 'DWA_DIM_GEOGRAFIA', 'poblacion',
       COUNT(*),
       SUM(CASE WHEN poblacion IS NOT NULL THEN 1 ELSE 0 END),
       ROUND(100.0 * SUM(CASE WHEN poblacion IS NOT NULL THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0), 2)
FROM DWA_DIM_GEOGRAFIA;

-- Huella de ejecucion
INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
VALUES ('S24', datetime('now'), datetime('now'), 'EXITO', 3,
        'Capa de enriquecimiento creada: VW_FACT_VENTAS_COMPLETA, VW_KPI_CATEGORIA_MES, VW_ENRIQUECIMIENTO_STATUS');
