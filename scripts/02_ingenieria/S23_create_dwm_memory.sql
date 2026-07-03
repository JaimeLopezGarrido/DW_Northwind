-- =====================================================================
-- S23_create_dwm_memory.sql
-- Etapa 02 - Ingenieria
--
-- Crea la capa de MEMORIA (DWM_): el historial de cambios de los
-- atributos que interesa auditar (SCD tipo 2). En la carga inicial
-- (Etapa 2) estas tablas quedan VACIAS; se pueblan en la Etapa 3
-- (S33_update_memory.sql) cuando Ingesta 2 trae modificaciones:
--   * DWM_CLIENTE_HIST  -> cambios de datos del cliente (ciudad, pais,
--                          score, segmento, etc.).
--   * DWM_PRODUCTO_HIST -> cambios de precio de los productos.
--
-- Cada fila guarda el campo modificado, su valor anterior y nuevo, y
-- la ventana de vigencia (fecha_desde / fecha_hasta + flag vigente).
--
-- Solo crea estructuras (CREATE TABLE IF NOT EXISTS). Repetible.
-- =====================================================================

CREATE TABLE IF NOT EXISTS DWM_CLIENTE_HIST (
    hist_id           INTEGER PRIMARY KEY AUTOINCREMENT,
    customer_id       TEXT NOT NULL,          -- NK del cliente
    campo_modificado  TEXT NOT NULL,          -- ej: ciudad, cliente_pais, score
    valor_anterior    TEXT,
    valor_nuevo       TEXT,
    fecha_desde       TEXT NOT NULL,           -- inicio de vigencia del valor nuevo
    fecha_hasta       TEXT,                    -- NULL = vigente
    vigente           INTEGER DEFAULT 1,       -- 1 vigente, 0 historico
    ingesta           INTEGER                  -- ingesta que origino el cambio
);

CREATE TABLE IF NOT EXISTS DWM_PRODUCTO_HIST (
    hist_id           INTEGER PRIMARY KEY AUTOINCREMENT,
    product_id        INTEGER NOT NULL,        -- NK del producto
    campo_modificado  TEXT NOT NULL,           -- ej: precio_unitario
    valor_anterior    TEXT,
    valor_nuevo       TEXT,
    fecha_desde       TEXT NOT NULL,
    fecha_hasta       TEXT,
    vigente           INTEGER DEFAULT 1,
    ingesta           INTEGER
);

-- Huella de ejecucion
INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
VALUES ('S23', datetime('now'), datetime('now'), 'EXITO', 2,
        'Capa de memoria creada: DWM_CLIENTE_HIST y DWM_PRODUCTO_HIST (se pueblan en Etapa 3)');
