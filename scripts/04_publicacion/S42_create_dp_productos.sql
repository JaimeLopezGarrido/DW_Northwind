-- =====================================================================
-- S42_create_dp_productos.sql
-- Etapa 04 - Publicacion
--
-- Producto de Datos DP03_PRODUCTOS (consigna pto 12).
--
-- CASO DE NEGOCIO: rendimiento del catalogo de productos. Una fila por
-- producto con su ficha, metricas de venta agregadas, ranking por ingresos
-- y -- aprovechando el SCD tipo 2 -- el seguimiento del cambio de precio.
--
-- GRAIN: una fila por producto VIGENTE (vigente = 1). El historial de precios
-- vive en la Memoria (DWM_PRODUCTO_HIST); aqui se trae el precio anterior como
-- atributo para analisis, no como version separada.
--
-- SEGUIMIENTO DE CAMBIO DE PRECIO (Opcion B):
--   * precio_actual    : precio vigente del producto.
--   * precio_anterior  : precio previo al ultimo cambio (NULL si nunca cambio),
--                        tomado de la Memoria DWM_PRODUCTO_HIST.
--   * pct_cambio_precio: variacion porcentual del cambio.
--   * ventas_a_precio_nuevo: cuantas lineas de venta se registraron YA con el
--                        precio nuevo. Con los datos actuales es 0 para todos:
--                        las ventas existentes son anteriores al cambio. Por
--                        eso el "impacto" del cambio de precio sobre las ventas
--                        es PROSPECTIVO (se observara en ingestas futuras); hoy
--                        el DP deja documentado el cambio y las ventas al precio
--                        viejo, sin afirmar un impacto que los datos aun no
--                        muestran.
--
-- Tabla FISICA re-ejecutable (DROP+CREATE).
-- =====================================================================

DROP TABLE IF EXISTS DP03_PRODUCTOS;

CREATE TABLE DP03_PRODUCTOS AS
WITH ventas_por_producto AS (
    -- Metricas de venta agregadas por producto (sobre todas las versiones,
    -- enlazadas por product_id para no perder ventas a precio viejo).
    SELECT
        p.product_id,
        COUNT(*)                       AS cant_ventas,
        SUM(f.unidades)                AS total_unidades,
        ROUND(SUM(f.monto_neto), 2)    AS ingresos,
        ROUND(AVG(f.descuento), 4)     AS descuento_promedio
    FROM DWA_FACT_VENTAS f
    JOIN DWA_DIM_PRODUCTO p ON f.producto_sk = p.producto_sk
    GROUP BY p.product_id
),
cambio_precio AS (
    -- Precio anterior y % de cambio, desde la Memoria (ultimo cambio por producto)
    SELECT
        product_id,
        CAST(valor_anterior AS REAL)   AS precio_anterior,
        CAST(valor_nuevo    AS REAL)   AS precio_nuevo
    FROM DWM_PRODUCTO_HIST
    WHERE campo_modificado LIKE '%precio%'
)
SELECT
    pv.product_id,
    pv.product_name,
    pv.category_name,
    pv.discontinued,
    -- Precio actual y seguimiento del cambio
    pv.precio_unitario                 AS precio_actual,
    cp.precio_anterior,
    CASE WHEN cp.precio_anterior IS NOT NULL AND cp.precio_anterior <> 0
         THEN ROUND(100.0 * (pv.precio_unitario - cp.precio_anterior) / cp.precio_anterior, 1)
         END                           AS pct_cambio_precio,
    -- Ventas registradas YA con el precio nuevo (prospectivo: hoy 0)
    COALESCE((
        SELECT COUNT(*)
        FROM DWA_FACT_VENTAS f2
        JOIN DWA_DIM_PRODUCTO p2 ON f2.producto_sk = p2.producto_sk
        WHERE p2.product_id = pv.product_id
          AND p2.vigente = 1
          AND cp.precio_anterior IS NOT NULL
    ), 0)                              AS ventas_a_precio_nuevo,
    -- Metricas de venta (historicas)
    COALESCE(vp.cant_ventas, 0)        AS cant_ventas,
    COALESCE(vp.total_unidades, 0)     AS total_unidades,
    COALESCE(vp.ingresos, 0)           AS ingresos,
    COALESCE(vp.descuento_promedio, 0) AS descuento_promedio
FROM DWA_DIM_PRODUCTO pv
LEFT JOIN ventas_por_producto vp ON pv.product_id = vp.product_id
LEFT JOIN cambio_precio        cp ON pv.product_id = cp.product_id
WHERE pv.vigente = 1;

-- Ranking por ingresos (se agrega como columna con un UPDATE, mas claro que
-- una window function dentro del CREATE en SQLite).
ALTER TABLE DP03_PRODUCTOS ADD COLUMN ranking_ingresos INTEGER;
UPDATE DP03_PRODUCTOS
SET ranking_ingresos = (
    SELECT COUNT(*) + 1
    FROM DP03_PRODUCTOS d2
    WHERE d2.ingresos > DP03_PRODUCTOS.ingresos
);

-- ---------------------------------------------------------------------
-- Huella en el DQM (pto 12b)
-- ---------------------------------------------------------------------
DELETE FROM DQM_DWA_CARGA WHERE tabla_dwa = 'DP03_PRODUCTOS';
INSERT INTO DQM_DWA_CARGA (ingesta, tabla_dwa, filas_origen, filas_cargadas, pct_carga, resultado, fecha, detalle)
VALUES
 (2, 'DP03_PRODUCTOS',
    (SELECT COUNT(*) FROM DWA_DIM_PRODUCTO WHERE vigente = 1),
    (SELECT COUNT(*) FROM DP03_PRODUCTOS),
    ROUND(100.0 * (SELECT COUNT(*) FROM DP03_PRODUCTOS) / NULLIF((SELECT COUNT(*) FROM DWA_DIM_PRODUCTO WHERE vigente = 1), 0), 2),
    'EXITO', datetime('now'),
    'Producto de datos de productos (grain producto vigente). Incluye seguimiento de cambio de precio (SCD2); ventas a precio nuevo aun 0 (impacto prospectivo).');

-- ---------------------------------------------------------------------
-- Huella en Metadata (pto 12c)
-- ---------------------------------------------------------------------
DELETE FROM MET_TABLA WHERE tabla = 'DP03_PRODUCTOS';
INSERT INTO MET_TABLA (tabla, capa, tipo, descripcion, origen)
VALUES ('DP03_PRODUCTOS', 'DP0x', 'producto_datos',
        'Producto de datos de productos: rendimiento de catalogo con metricas de venta y seguimiento de cambio de precio (SCD2)', 'DWA_DIM_PRODUCTO + FACT + DWM_PRODUCTO_HIST');

INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S42', datetime('now'), datetime('now'), 'EXITO',
       (SELECT COUNT(*) FROM DP03_PRODUCTOS),
       'DP03_PRODUCTOS publicado con ' || (SELECT COUNT(*) FROM DP03_PRODUCTOS) || ' productos ('
       || (SELECT COUNT(*) FROM DP03_PRODUCTOS WHERE precio_anterior IS NOT NULL) || ' con cambio de precio registrado).';
