-- =====================================================================
-- S22_create_dwa_model.sql
-- Etapa 02 - Ingenieria
--
-- Crea el MODELO DIMENSIONAL del DWA (esquema estrella). La tabla de
-- hechos es DWA_FACT_VENTAS, con grain = una fila por linea de orden
-- (order_id x product_id). Alrededor giran las dimensiones:
--   DWA_DIM_TIEMPO, DWA_DIM_CLIENTE, DWA_DIM_PRODUCTO, DWA_DIM_EMPLEADO,
--   DWA_DIM_SHIPPER, DWA_DIM_GEOGRAFIA y DWA_DIM_ORDEN (degenerada).
--
-- Decisiones de modelado:
--   * Claves subrogadas (SK) autoincrementales en las dimensiones; la
--     clave natural (NK) del sistema origen se conserva como atributo.
--   * DIM_CLIENTE y DIM_PRODUCTO preparadas para SCD tipo 2 (columnas
--     vigente / fecha_desde / fecha_hasta).
--   * Columnas de ENRIQUECIMIENTO (score, segmento, pais_pib, capital,
--     poblacion) se crean ahora pero quedan NULL: las puebla la Etapa 3
--     (S35/S36) a partir de world-data-2023 y customers_score.
--   * No se trasladan todos los atributos del origen (consigna pto 21):
--     se eligen los relevantes para el caso de negocio de ventas.
--
-- Solo crea estructuras (CREATE TABLE IF NOT EXISTS). La carga la hace
-- S26_initial_load.sql. Repetible sin romper nada.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Dimension de tiempo (derivada de order_date)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS DWA_DIM_TIEMPO (
    tiempo_id   INTEGER PRIMARY KEY,   -- AAAAMMDD
    fecha       TEXT NOT NULL,         -- YYYY-MM-DD
    anio        INTEGER,
    trimestre   INTEGER,
    mes         INTEGER,
    nombre_mes  TEXT,
    dia         INTEGER
);

-- ---------------------------------------------------------------------
-- Dimension cliente (SCD tipo 2) + enriquecimiento
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS DWA_DIM_CLIENTE (
    cliente_sk    INTEGER PRIMARY KEY AUTOINCREMENT,
    customer_id   TEXT NOT NULL,       -- NK
    company_name  TEXT,
    contact_name  TEXT,
    ciudad        TEXT,
    region        TEXT,
    cliente_pais  TEXT,
    score         REAL,                -- enriquecimiento (Ingesta 2)
    segmento      TEXT,                -- enriquecimiento (Ingesta 2)
    pais_pib      REAL,                -- enriquecimiento (Ingesta 2)
    vigente       INTEGER DEFAULT 1,   -- SCD2
    fecha_desde   TEXT,
    fecha_hasta   TEXT
);

-- ---------------------------------------------------------------------
-- Dimension producto (SCD tipo 2 por cambios de precio) + categoria
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS DWA_DIM_PRODUCTO (
    producto_sk      INTEGER PRIMARY KEY AUTOINCREMENT,
    product_id       INTEGER NOT NULL,  -- NK
    product_name     TEXT,
    category_id      INTEGER,
    category_name    TEXT,
    precio_unitario  REAL,              -- precio de lista vigente
    discontinued     INTEGER,
    vigente          INTEGER DEFAULT 1, -- SCD2
    fecha_desde      TEXT,
    fecha_hasta      TEXT
);

-- ---------------------------------------------------------------------
-- Dimension empleado (vendedor)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS DWA_DIM_EMPLEADO (
    empleado_sk      INTEGER PRIMARY KEY AUTOINCREMENT,
    employee_id      INTEGER NOT NULL,  -- NK
    empleado_nombre  TEXT,
    titulo           TEXT,
    ciudad           TEXT,
    pais             TEXT
);

-- ---------------------------------------------------------------------
-- Dimension transportista
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS DWA_DIM_SHIPPER (
    shipper_sk    INTEGER PRIMARY KEY AUTOINCREMENT,
    shipper_id    INTEGER NOT NULL,     -- NK
    company_name  TEXT
);

-- ---------------------------------------------------------------------
-- Dimension geografica por pais del cliente (enriquecimiento)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS DWA_DIM_GEOGRAFIA (
    geografia_sk  INTEGER PRIMARY KEY AUTOINCREMENT,
    pais          TEXT NOT NULL,        -- NK
    capital       TEXT,                 -- enriquecimiento (Ingesta 2)
    poblacion     REAL                  -- enriquecimiento (Ingesta 2)
);

-- ---------------------------------------------------------------------
-- Dimension degenerada de la orden (atributos de cabecera)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS DWA_DIM_ORDEN (
    order_id       INTEGER PRIMARY KEY, -- clave degenerada
    order_date     TEXT,
    required_date  TEXT,
    shipped_date   TEXT,
    freight        REAL,
    ship_city      TEXT,
    ship_country   TEXT,
    dias_entrega   INTEGER              -- enriquecimiento (derivado): shipped_date - order_date; NULL si no despachada
);

-- ---------------------------------------------------------------------
-- Tabla de hechos: ventas a nivel de linea de orden
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS DWA_FACT_VENTAS (
    venta_sk         INTEGER PRIMARY KEY AUTOINCREMENT,
    tiempo_id        INTEGER REFERENCES DWA_DIM_TIEMPO(tiempo_id),
    cliente_sk       INTEGER REFERENCES DWA_DIM_CLIENTE(cliente_sk),
    producto_sk      INTEGER REFERENCES DWA_DIM_PRODUCTO(producto_sk),
    empleado_sk      INTEGER REFERENCES DWA_DIM_EMPLEADO(empleado_sk),
    shipper_sk       INTEGER REFERENCES DWA_DIM_SHIPPER(shipper_sk),
    order_id         INTEGER REFERENCES DWA_DIM_ORDEN(order_id),  -- degenerada
    product_id       INTEGER,                                     -- parte del grain natural
    unidades         INTEGER,
    precio_unitario  REAL,
    descuento        REAL,
    monto_bruto      REAL,   -- precio_unitario * unidades
    monto_neto       REAL    -- monto_bruto * (1 - descuento)
);

-- Huella de ejecucion
INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
VALUES ('S22', datetime('now'), datetime('now'), 'EXITO', 8,
        'Modelo estrella creado: 7 dimensiones (TIEMPO, CLIENTE, PRODUCTO, EMPLEADO, SHIPPER, GEOGRAFIA, ORDEN) + DWA_FACT_VENTAS');
