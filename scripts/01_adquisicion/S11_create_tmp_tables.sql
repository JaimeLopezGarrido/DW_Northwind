-- =====================================================================
-- S11_create_tmp_tables.sql
-- Etapa 01 - Adquisicion
--
-- Crea las 8 tablas TMP_ con los tipos de datos del DER de Northwind
-- y sus claves primarias / foraneas. Quedan FUERA de esta capa (solo
-- como respaldo en TXT_): regions, territories y employee_territories
-- -- es la geografia interna de empleados del sistema transaccional
-- original, que no se usa en el modelo DWA (DIM_GEOGRAFIA se construye
-- a partir de world-data-2023 para clientes, no para empleados).
-- =====================================================================

CREATE TABLE IF NOT EXISTS TMP_CATEGORIES (
    category_id    INTEGER PRIMARY KEY,
    category_name  TEXT NOT NULL,
    description    TEXT
);

CREATE TABLE IF NOT EXISTS TMP_SUPPLIERS (
    supplier_id    INTEGER PRIMARY KEY,
    company_name   TEXT NOT NULL,
    contact_name   TEXT,
    contact_title  TEXT,
    city           TEXT,
    country        TEXT,
    phone          TEXT
);

CREATE TABLE IF NOT EXISTS TMP_SHIPPERS (
    shipper_id    INTEGER PRIMARY KEY,
    company_name  TEXT NOT NULL,
    phone         TEXT
);

CREATE TABLE IF NOT EXISTS TMP_CUSTOMERS (
    customer_id    TEXT PRIMARY KEY,
    company_name   TEXT NOT NULL,
    contact_name   TEXT,
    contact_title  TEXT,
    city           TEXT,
    region         TEXT,
    postal_code    TEXT,
    country        TEXT,
    phone          TEXT
);

CREATE TABLE IF NOT EXISTS TMP_EMPLOYEES (
    employee_id        INTEGER PRIMARY KEY,
    last_name          TEXT NOT NULL,
    first_name         TEXT NOT NULL,
    title              TEXT,
    title_of_courtesy  TEXT,
    birth_date         TEXT,
    hire_date          TEXT,
    city               TEXT,
    country            TEXT,
    reports_to         INTEGER REFERENCES TMP_EMPLOYEES(employee_id)
);

CREATE TABLE IF NOT EXISTS TMP_PRODUCTS (
    product_id         INTEGER PRIMARY KEY,
    product_name       TEXT NOT NULL,
    supplier_id        INTEGER REFERENCES TMP_SUPPLIERS(supplier_id),
    category_id        INTEGER REFERENCES TMP_CATEGORIES(category_id),
    quantity_per_unit  TEXT,
    unit_price         REAL,
    units_in_stock     INTEGER,
    discontinued       INTEGER
);

CREATE TABLE IF NOT EXISTS TMP_ORDERS (
    order_id       INTEGER PRIMARY KEY,
    customer_id    TEXT REFERENCES TMP_CUSTOMERS(customer_id),
    employee_id    INTEGER REFERENCES TMP_EMPLOYEES(employee_id),
    order_date     TEXT,
    required_date  TEXT,
    shipped_date   TEXT,
    ship_via       INTEGER REFERENCES TMP_SHIPPERS(shipper_id),
    freight        REAL,
    ship_city      TEXT,
    ship_country   TEXT
);

CREATE TABLE IF NOT EXISTS TMP_ORDER_DETAILS (
    order_id    INTEGER REFERENCES TMP_ORDERS(order_id),
    product_id  INTEGER REFERENCES TMP_PRODUCTS(product_id),
    unit_price  REAL NOT NULL,
    quantity    INTEGER NOT NULL,
    discount    REAL DEFAULT 0,
    PRIMARY KEY (order_id, product_id)
);

INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
VALUES ('S11', datetime('now'), datetime('now'), 'EXITO', 8,
        'Creadas 8 tablas TMP_ con tipos y PK/FK del DER: categories, suppliers, shippers, customers, employees, products, orders, order_details. '
        || 'Quedan fuera (solo TXT_): regions, territories, employee_territories');
