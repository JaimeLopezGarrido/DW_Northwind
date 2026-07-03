-- =====================================================================
-- S00_create_infrastructure.sql
-- Etapa 00 - Inicialización
-- Crea TODA la infraestructura base sobre la que corre el pipeline:
--   1) La capa TXT_ (cruda): misma estructura que ya existe en
--      northwind_dwa.db (tablas, columnas, tipos, PK y FK -- nombres
--      y relaciones tal cual, sin modificar), para que el pipeline sea
--      reproducible desde una base vacía.
--   2) Las tablas del Data Quality Mart (DQM): inventario de scripts,
--      log de ejecución, controles de calidad, perfilado y alertas.
-- Estas tablas son la base sobre la que todo el pipeline deja huella.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Capa TXT_ (cruda): tablas de Ingesta 1 calcadas de northwind_dwa.db
-- ---------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS TXT_CATEGORIES (
    category_id    TEXT PRIMARY KEY UNIQUE,
    category_name  TEXT,
    description    TEXT,
    picture        TEXT
);

CREATE TABLE IF NOT EXISTS TXT_CUSTOMERS (
    customer_id    TEXT PRIMARY KEY,
    company_name   TEXT,
    contact_name   TEXT,
    contact_title  TEXT,
    address        TEXT,
    city           TEXT,
    region         TEXT,
    postalcode     TEXT,
    country        TEXT,
    phone          TEXT,
    fax            TEXT
);

CREATE TABLE IF NOT EXISTS TXT_EMPLOYEES (
    employee_id        TEXT PRIMARY KEY,
    last_name          TEXT,
    first_name         TEXT,
    title              TEXT,
    title_of_courtesy  TEXT,
    birth_date         TEXT,
    hire_date          TEXT,
    address            TEXT,
    city               TEXT,
    region             TEXT,
    postal_code        TEXT,
    country            TEXT,
    home_phone         TEXT,
    extension          TEXT,
    photo              TEXT REFERENCES TXT_EMPLOYEES (photopath),
    notes              TEXT,
    reports_to         TEXT,
    photopath          TEXT
);

CREATE TABLE IF NOT EXISTS TXT_ORDER_DETAILS (
    order_id    TEXT REFERENCES TXT_ORDERS (order_id),
    product_id  TEXT REFERENCES TXT_PRODUCTS (product_id),
    unit_price  TEXT,
    quantity    TEXT,
    discount    TEXT
);

CREATE TABLE IF NOT EXISTS TXT_REGIONS (
    region_id           TEXT PRIMARY KEY UNIQUE,
    region_description  TEXT
);

CREATE TABLE IF NOT EXISTS TXT_TERRITORIES (
    territory_id           TEXT PRIMARY KEY UNIQUE,
    territory_description  TEXT,
    region_id              TEXT REFERENCES TXT_REGIONS (regionid)
);

CREATE TABLE IF NOT EXISTS TXT_US_STATES (
    state_id      TEXT PRIMARY KEY UNIQUE,
    state_name    TEXT,
    state_abbr    TEXT,
    state_region  TEXT
);

CREATE TABLE IF NOT EXISTS TXT_ORDERS (
    order_id          TEXT PRIMARY KEY UNIQUE,
    customer_id       TEXT REFERENCES TXT_CUSTOMERS (customerid),
    employee_id       TEXT REFERENCES TXT_EMPLOYEES (employeeid),
    order_date        TEXT,
    required_date     TEXT,
    shipped_date      TEXT,
    ship_via          TEXT REFERENCES TXT_SHIPPERS (shipper_id),
    freight           TEXT,
    ship_name         TEXT,
    ship_address      TEXT,
    ship_city         TEXT,
    ship_region       TEXT,
    ship_postal_code  TEXT,
    ship_country      TEXT
);

CREATE TABLE IF NOT EXISTS TXT_SUPPLIERS (
    supplier_id    TEXT PRIMARY KEY UNIQUE,
    company_name   TEXT,
    contact_name   TEXT,
    contact_title  TEXT,
    address        TEXT,
    city           TEXT,
    region         TEXT,
    postal_code    TEXT,
    country        TEXT,
    phone          TEXT,
    fax            TEXT,
    homepage       TEXT
);

CREATE TABLE IF NOT EXISTS TXT_PRODUCTS (
    product_id         TEXT PRIMARY KEY UNIQUE,
    product_name       TEXT,
    supplier_id        TEXT REFERENCES TXT_SUPPLIERS (supplier_id),
    category_id        TEXT REFERENCES TXT_CATEGORIES (categoryid),
    quantity_per_unit  TEXT,
    unit_price         TEXT,
    units_in_stock     TEXT,
    units_on_order     TEXT,
    reorder_level      TEXT,
    discontinued       TEXT
);

CREATE TABLE IF NOT EXISTS TXT_EMPLOYEE_TERRITORIES (
    employee_id   TEXT REFERENCES TXT_EMPLOYEES (employee_id),
    territory_id  TEXT REFERENCES TXT_TERRITORIES (territory_id)
);

CREATE TABLE IF NOT EXISTS TXT_SHIPPERS (
    shipper_id    TEXT PRIMARY KEY UNIQUE,
    company_name  TEXT,
    phone         TEXT
);

-- ---------------------------------------------------------------------
-- Capa DQM_ (Data Quality Mart): inventario, log, controles, perfilado y alertas
-- ---------------------------------------------------------------------

-- Inventario de scripts: identifica y describe cada script del pipeline (item "llevar inventario de scripts")
CREATE TABLE IF NOT EXISTS DQM_INVENTARIO_SCRIPTS (
    script_id       TEXT PRIMARY KEY,
    etapa           TEXT NOT NULL,
    nombre_archivo  TEXT NOT NULL,
    descripcion     TEXT NOT NULL,
    orden           INTEGER NOT NULL
);

-- Log de ejecución: registra cada corrida de script con inicio, fin y resultado (item "toda ejecución queda registrada en LOG")
CREATE TABLE IF NOT EXISTS DQM_LOG_EJECUCION (
    log_id           INTEGER PRIMARY KEY AUTOINCREMENT,
    script_id        TEXT NOT NULL,
    fecha_inicio     TEXT NOT NULL,
    fecha_fin        TEXT,
    resultado        TEXT,                -- EXITO | ERROR | ADVERTENCIA
    filas_afectadas  INTEGER,
    mensaje          TEXT
);

-- Control de calidad por campo/tabla: persiste cada validación ejecutada (item "controles de calidad de cada campo/tabla")
CREATE TABLE IF NOT EXISTS DQM_CONTROL_CAMPO (
    control_id        INTEGER PRIMARY KEY AUTOINCREMENT,
    ingesta           INTEGER NOT NULL,      -- 1 o 2
    tabla             TEXT NOT NULL,
    campo             TEXT,
    tipo_control      TEXT NOT NULL,         -- FORMATO | NULOS | PK | FK | RANGO | OUTLIER
    valores_evaluados INTEGER,
    valores_validos   INTEGER,
    pct_calidad       REAL,
    umbral_aceptacion REAL,
    decision          TEXT,                  -- ACEPTAR | RECHAZAR | ACEPTAR_PARCIAL
    fecha_control     TEXT NOT NULL,
    detalle           TEXT
);

-- Perfilado: totales de control por tabla/campo -- nulos, distintos, min, max (item "perfilado de cada tabla validada")
CREATE TABLE IF NOT EXISTS DQM_PERFILADO (
    perfilado_id    INTEGER PRIMARY KEY AUTOINCREMENT,
    ingesta         INTEGER NOT NULL,
    tabla           TEXT NOT NULL,
    campo           TEXT NOT NULL,
    total_filas     INTEGER,
    nulos           INTEGER,
    distintos        INTEGER,
    valor_min       TEXT,
    valor_max       TEXT,
    fecha_perfilado TEXT NOT NULL
);

-- Alertas: hallazgos que requieren atención -- umbral incumplido, error de carga, etc.
CREATE TABLE IF NOT EXISTS DQM_ALERTA (
    alerta_id     INTEGER PRIMARY KEY AUTOINCREMENT,
    nivel         TEXT NOT NULL,      -- INFO | ADVERTENCIA | ERROR | CRITICO
    tabla         TEXT,
    script_id     TEXT,
    mensaje       TEXT NOT NULL,
    fecha         TEXT NOT NULL,
    resuelta      INTEGER DEFAULT 0,  -- 0 = pendiente, 1 = resuelta
    resuelta_por  TEXT,               -- script que resolvio la alerta (ej. 'S32')
    resolucion    TEXT                -- como y cuando se resolvio (trazabilidad)
);

-- Deja huella de su propia ejecución (la fila de inventario la completa S01)
INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
VALUES ('S00', datetime('now'), datetime('now'), 'EXITO', 17,
        'Infraestructura creada: 12 tablas TXT_ (capa cruda, calcadas de northwind_dwa.db) '
        || '+ 5 tablas DQM_ (inventario, log, control_campo, perfilado, alerta)');
