-- =====================================================================
-- S40_create_dp_ventas.sql
-- Etapa 04 - Publicacion
--
-- Producto de Datos DP01_VENTAS (consigna pto 12: "publicar un producto de
-- datos resultante del DWA para un caso de negocio particular").
--
-- CASO DE NEGOCIO: analisis de ventas. Tabla ANCHA (desnormalizada) con una
-- fila por linea de venta y todas las dimensiones ya unidas, lista para que
-- un tablero (Power BI) la consuma sin tener que hacer joins.
--
-- GRAIN: una fila por linea de orden (order_id x product_id), igual que la
-- fact. Es el nivel de maximo detalle; el tablero agrega como necesite.
--
-- CAMPOS DE INGESTA 2 / DERIVADOS incluidos (consigna pto 12d): el segmento
-- del cliente (derivado del score de Ingesta 2) y dias_entrega (derivado).
--
-- Tabla FISICA (se materializa): se regenera con DROP+CREATE, por lo que el
-- script es re-ejecutable. Toma el estado actual del DWA.
-- =====================================================================

DROP TABLE IF EXISTS DP01_VENTAS;

CREATE TABLE DP01_VENTAS AS
SELECT
    -- Identificadores
    f.venta_sk,
    f.order_id,
    o.order_date,
    -- Tiempo (desde DIM_TIEMPO)
    t.anio,
    t.trimestre,
    t.mes,
    t.nombre_mes,
    -- Producto (desde DIM_PRODUCTO)
    p.product_id,
    p.product_name,
    p.category_name,
    -- Cliente (desde DIM_CLIENTE)
    c.customer_id,
    c.company_name      AS cliente,
    c.ciudad            AS cliente_ciudad,
    c.cliente_pais,
    c.segmento          AS cliente_segmento,   -- Ingesta 2 (derivado del score)
    -- Empleado y transportista
    e.empleado_nombre,
    s.company_name      AS transportista,
    -- Envio / orden
    o.ship_country,
    o.dias_entrega,                            -- derivado (Etapa 2)
    -- Metricas de la venta
    f.unidades,
    f.precio_unitario,
    f.descuento,
    f.monto_bruto,
    f.monto_neto
FROM DWA_FACT_VENTAS f
JOIN DWA_DIM_TIEMPO    t ON f.tiempo_id   = t.tiempo_id
JOIN DWA_DIM_PRODUCTO  p ON f.producto_sk = p.producto_sk
JOIN DWA_DIM_CLIENTE   c ON f.cliente_sk  = c.cliente_sk
LEFT JOIN DWA_DIM_EMPLEADO e ON f.empleado_sk = e.empleado_sk
LEFT JOIN DWA_DIM_SHIPPER  s ON f.shipper_sk  = s.shipper_sk
JOIN DWA_DIM_ORDEN     o ON f.order_id    = o.order_id;

-- ---------------------------------------------------------------------
-- Huella en el DQM (consigna pto 12b)
-- ---------------------------------------------------------------------
DELETE FROM DQM_DWA_CARGA WHERE tabla_dwa = 'DP01_VENTAS';
INSERT INTO DQM_DWA_CARGA (ingesta, tabla_dwa, filas_origen, filas_cargadas, pct_carga, resultado, fecha, detalle)
VALUES
 (2, 'DP01_VENTAS',
    (SELECT COUNT(*) FROM DWA_FACT_VENTAS),
    (SELECT COUNT(*) FROM DP01_VENTAS),
    ROUND(100.0 * (SELECT COUNT(*) FROM DP01_VENTAS) / NULLIF((SELECT COUNT(*) FROM DWA_FACT_VENTAS), 0), 2),
    'EXITO', datetime('now'),
    'Producto de datos de ventas (grain linea de venta, dimensiones unidas). Incluye segmento y dias_entrega.');

-- ---------------------------------------------------------------------
-- Huella en Metadata (consigna pto 12c)
-- ---------------------------------------------------------------------
DELETE FROM MET_TABLA WHERE tabla = 'DP01_VENTAS';
INSERT INTO MET_TABLA (tabla, capa, tipo, descripcion, origen)
VALUES ('DP01_VENTAS', 'DP0x', 'producto_datos',
        'Producto de datos de ventas: una fila por linea de venta con dimensiones unidas, para explotacion en tablero', 'DWA_FACT_VENTAS + dimensiones');

INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S40', datetime('now'), datetime('now'), 'EXITO',
       (SELECT COUNT(*) FROM DP01_VENTAS),
       'DP01_VENTAS publicado con ' || (SELECT COUNT(*) FROM DP01_VENTAS) || ' lineas de venta.';
