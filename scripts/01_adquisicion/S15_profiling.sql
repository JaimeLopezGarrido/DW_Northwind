-- =====================================================================
-- S15_profiling.sql
-- Etapa 01 - Adquisicion
--
-- Perfilado estadistico basico de los campos clave de cada tabla TXT_:
-- totales, nulos/vacios (incluye el literal 'NULL' que trae el CSV
-- de origen), valores distintos, minimo y maximo. Persiste en
-- DQM_PERFILADO (es el "totales de control" pedido por la consigna).
-- =====================================================================

-- Limpieza para re-ejecucion (perfilado y outliers previos de Ingesta 1 de este script)
DELETE FROM DQM_PERFILADO WHERE ingesta = 1;
DELETE FROM DQM_CONTROL_CAMPO WHERE ingesta = 1 AND tipo_control = 'OUTLIER';

INSERT INTO DQM_PERFILADO (ingesta, tabla, campo, total_filas, nulos, distintos, valor_min, valor_max, fecha_perfilado)
SELECT 1, tabla, campo, total, nulos, distintos, minimo, maximo, datetime('now')
FROM (
    -- ---- TXT_CATEGORIES ----
    SELECT 'TXT_CATEGORIES' tabla, 'category_id' campo,
           COUNT(*) total, SUM(category_id = '' OR category_id = 'NULL') nulos,
           COUNT(DISTINCT category_id) distintos, MIN(CAST(category_id AS INTEGER)) minimo, MAX(CAST(category_id AS INTEGER)) maximo
    FROM TXT_CATEGORIES
    UNION ALL
    SELECT 'TXT_CATEGORIES', 'category_name',
           COUNT(*), SUM(category_name = '' OR category_name = 'NULL'),
           COUNT(DISTINCT category_name), MIN(category_name), MAX(category_name)
    FROM TXT_CATEGORIES

    UNION ALL
    -- ---- TXT_SUPPLIERS ----
    SELECT 'TXT_SUPPLIERS', 'supplier_id',
           COUNT(*), SUM(supplier_id = '' OR supplier_id = 'NULL'),
           COUNT(DISTINCT supplier_id), MIN(CAST(supplier_id AS INTEGER)), MAX(CAST(supplier_id AS INTEGER))
    FROM TXT_SUPPLIERS
    UNION ALL
    SELECT 'TXT_SUPPLIERS', 'country',
           COUNT(*), SUM(country = '' OR country = 'NULL'),
           COUNT(DISTINCT country), MIN(country), MAX(country)
    FROM TXT_SUPPLIERS

    UNION ALL
    -- ---- TXT_SHIPPERS ----
    SELECT 'TXT_SHIPPERS', 'shipper_id',
           COUNT(*), SUM(shipper_id = '' OR shipper_id = 'NULL'),
           COUNT(DISTINCT shipper_id), MIN(CAST(shipper_id AS INTEGER)), MAX(CAST(shipper_id AS INTEGER))
    FROM TXT_SHIPPERS

    UNION ALL
    -- ---- TXT_CUSTOMERS ----
    SELECT 'TXT_CUSTOMERS', 'customer_id',
           COUNT(*), SUM(customer_id = '' OR customer_id = 'NULL'),
           COUNT(DISTINCT customer_id), MIN(customer_id), MAX(customer_id)
    FROM TXT_CUSTOMERS
    UNION ALL
    SELECT 'TXT_CUSTOMERS', 'country',
           COUNT(*), SUM(country = '' OR country = 'NULL'),
           COUNT(DISTINCT country), MIN(country), MAX(country)
    FROM TXT_CUSTOMERS

    UNION ALL
    -- ---- TXT_EMPLOYEES ----
    SELECT 'TXT_EMPLOYEES', 'employee_id',
           COUNT(*), SUM(employee_id = '' OR employee_id = 'NULL'),
           COUNT(DISTINCT employee_id), MIN(CAST(employee_id AS INTEGER)), MAX(CAST(employee_id AS INTEGER))
    FROM TXT_EMPLOYEES
    UNION ALL
    SELECT 'TXT_EMPLOYEES', 'hire_date',
           COUNT(*), SUM(hire_date = '' OR hire_date = 'NULL'),
           COUNT(DISTINCT hire_date), MIN(hire_date), MAX(hire_date)
    FROM TXT_EMPLOYEES

    UNION ALL
    -- ---- TXT_PRODUCTS ----
    SELECT 'TXT_PRODUCTS', 'product_id',
           COUNT(*), SUM(product_id = '' OR product_id = 'NULL'),
           COUNT(DISTINCT product_id), MIN(CAST(product_id AS INTEGER)), MAX(CAST(product_id AS INTEGER))
    FROM TXT_PRODUCTS
    UNION ALL
    SELECT 'TXT_PRODUCTS', 'unit_price',
           COUNT(*), SUM(unit_price = '' OR unit_price = 'NULL'),
           COUNT(DISTINCT unit_price), MIN(CAST(unit_price AS REAL)), MAX(CAST(unit_price AS REAL))
    FROM TXT_PRODUCTS
    UNION ALL
    SELECT 'TXT_PRODUCTS', 'units_in_stock',
           COUNT(*), SUM(units_in_stock = '' OR units_in_stock = 'NULL'),
           COUNT(DISTINCT units_in_stock), MIN(CAST(units_in_stock AS INTEGER)), MAX(CAST(units_in_stock AS INTEGER))
    FROM TXT_PRODUCTS

    UNION ALL
    -- ---- TXT_ORDERS ----
    SELECT 'TXT_ORDERS', 'order_id',
           COUNT(*), SUM(order_id = '' OR order_id = 'NULL'),
           COUNT(DISTINCT order_id), MIN(CAST(order_id AS INTEGER)), MAX(CAST(order_id AS INTEGER))
    FROM TXT_ORDERS
    UNION ALL
    SELECT 'TXT_ORDERS', 'order_date',
           COUNT(*), SUM(order_date = '' OR order_date = 'NULL'),
           COUNT(DISTINCT order_date), MIN(order_date), MAX(order_date)
    FROM TXT_ORDERS
    UNION ALL
    SELECT 'TXT_ORDERS', 'freight',
           COUNT(*), SUM(freight = '' OR freight = 'NULL'),
           COUNT(DISTINCT freight), MIN(CAST(freight AS REAL)), MAX(CAST(freight AS REAL))
    FROM TXT_ORDERS

    UNION ALL
    -- ---- TXT_ORDER_DETAILS ----
    SELECT 'TXT_ORDER_DETAILS', 'quantity',
           COUNT(*), SUM(quantity = '' OR quantity = 'NULL'),
           COUNT(DISTINCT quantity), MIN(CAST(quantity AS INTEGER)), MAX(CAST(quantity AS INTEGER))
    FROM TXT_ORDER_DETAILS
    UNION ALL
    SELECT 'TXT_ORDER_DETAILS', 'discount',
           COUNT(*), SUM(discount = '' OR discount = 'NULL'),
           COUNT(DISTINCT discount), MIN(CAST(discount AS REAL)), MAX(CAST(discount AS REAL))
    FROM TXT_ORDER_DETAILS

    UNION ALL
    -- ---- Campos nullable de interes (completan el perfilado de faltantes) ----
    -- shipped_date: ordenes aun no despachadas (faltante ESPERADO, nullable en DER)
    SELECT 'TXT_ORDERS', 'shipped_date',
           COUNT(*), SUM(shipped_date = '' OR shipped_date = 'NULL'),
           COUNT(DISTINCT shipped_date), MIN(NULLIF(NULLIF(shipped_date,''),'NULL')), MAX(shipped_date)
    FROM TXT_ORDERS
    UNION ALL
    SELECT 'TXT_ORDERS', 'ship_region',
           COUNT(*), SUM(ship_region = '' OR ship_region = 'NULL'),
           COUNT(DISTINCT ship_region), MIN(ship_region), MAX(ship_region)
    FROM TXT_ORDERS
    UNION ALL
    SELECT 'TXT_CUSTOMERS', 'region',
           COUNT(*), SUM(region = '' OR region = 'NULL'),
           COUNT(DISTINCT region), MIN(region), MAX(region)
    FROM TXT_CUSTOMERS
    UNION ALL
    SELECT 'TXT_EMPLOYEES', 'reports_to',
           COUNT(*), SUM(reports_to = '' OR reports_to = 'NULL'),
           COUNT(DISTINCT reports_to), MIN(reports_to), MAX(reports_to)
    FROM TXT_EMPLOYEES
);

-- =====================================================================
-- Deteccion de OUTLIERS por metodo IQR (rango intercuartil), sobre los
-- campos numericos clave de Ingesta 1 (consigna pto 3.f: "validacion
-- basica: outliers, faltantes"). Un outlier es un valor fuera de
-- [Q1 - 1.5*IQR, Q3 + 1.5*IQR]. SQLite no tiene percentiles nativos, asi
-- que Q1/Q3 se calculan posicionando las filas con ROW_NUMBER().
--
-- IMPORTANTE: en un DWA de ventas los valores extremos suelen ser DATOS
-- LEGITIMOS y valiosos (un producto premium, un pedido mayorista, un flete
-- de envio lejano), no errores de carga. Por eso el control se persiste
-- con decision 'ACEPTAR' (se detectan y cuantifican, pero se conservan);
-- el detalle deja constancia de la evaluacion para la auditoria de calidad.
-- =====================================================================
INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 1, tabla, campo, 'OUTLIER',
       n_total,
       n_total - n_outliers,
       ROUND(100.0 * (n_total - n_outliers) / NULLIF(n_total, 0), 2),
       NULL,                              -- sin umbral de corte: no se rechaza por outliers
       'ACEPTAR',                         -- se conservan (ver nota del bloque)
       datetime('now'),
       n_outliers || ' outlier(s) de ' || n_total || ' por IQR (limites [' ||
       ROUND(lim_inf, 2) || ', ' || ROUND(lim_sup, 2) || '], Q1=' || ROUND(q1,2) ||
       ' Q3=' || ROUND(q3,2) || '). Valores extremos legitimos -> se conservan.'
FROM (
    SELECT q.tabla, q.campo,
           COUNT(*) AS n_total,
           q.q1, q.q3,
           (q.q3 - q.q1) AS iqr,
           (q.q1 - 1.5 * (q.q3 - q.q1)) AS lim_inf,
           (q.q3 + 1.5 * (q.q3 - q.q1)) AS lim_sup,
           SUM(CASE WHEN d.val < (q.q1 - 1.5 * (q.q3 - q.q1))
                      OR d.val > (q.q3 + 1.5 * (q.q3 - q.q1)) THEN 1 ELSE 0 END) AS n_outliers
    FROM (
        -- valores numericos a evaluar (mismo conjunto que la subconsulta de cuartiles)
        SELECT 'TXT_ORDER_DETAILS' tabla, 'unit_price' campo, CAST(unit_price AS REAL) val FROM TXT_ORDER_DETAILS
        UNION ALL SELECT 'TXT_ORDER_DETAILS', 'quantity', CAST(quantity AS REAL) FROM TXT_ORDER_DETAILS
        UNION ALL SELECT 'TXT_ORDERS', 'freight', CAST(freight AS REAL) FROM TXT_ORDERS
        UNION ALL SELECT 'TXT_PRODUCTS', 'unit_price', CAST(unit_price AS REAL) FROM TXT_PRODUCTS
    ) d
    JOIN (
        -- cuartiles Q1/Q3 por (tabla,campo) via posicion ROW_NUMBER
        SELECT tabla, campo,
               MAX(CASE WHEN rn = q1_pos THEN val END) AS q1,
               MAX(CASE WHEN rn = q3_pos THEN val END) AS q3
        FROM (
            SELECT tabla, campo, val,
                   ROW_NUMBER() OVER (PARTITION BY tabla, campo ORDER BY val) AS rn,
                   CAST(0.25 * (COUNT(*) OVER (PARTITION BY tabla, campo) + 1) AS INTEGER) AS q1_pos,
                   CAST(0.75 * (COUNT(*) OVER (PARTITION BY tabla, campo) + 1) AS INTEGER) AS q3_pos
            FROM (
                SELECT 'TXT_ORDER_DETAILS' tabla, 'unit_price' campo, CAST(unit_price AS REAL) val FROM TXT_ORDER_DETAILS
                UNION ALL SELECT 'TXT_ORDER_DETAILS', 'quantity', CAST(quantity AS REAL) FROM TXT_ORDER_DETAILS
                UNION ALL SELECT 'TXT_ORDERS', 'freight', CAST(freight AS REAL) FROM TXT_ORDERS
                UNION ALL SELECT 'TXT_PRODUCTS', 'unit_price', CAST(unit_price AS REAL) FROM TXT_PRODUCTS
            )
        )
        GROUP BY tabla, campo
    ) q ON q.tabla = d.tabla AND q.campo = d.campo
    GROUP BY q.tabla, q.campo, q.q1, q.q3
);

-- =====================================================================
-- Control de FALTANTES (datos ausentes) con clasificacion, sobre Ingesta 1
-- (consigna pto 3.f "faltantes" y pto 19 "describir el proceso a seguir").
-- Distingue dos clases, persistiendo la explicacion en la columna detalle:
--   * ESPERADO    : campo nullable por diseño del DER; su ausencia tiene un
--                   significado de negocio legitimo (orden no despachada,
--                   empleado sin jefe, region/fax opcionales). decision=ACEPTAR.
--   * PROBLEMATICO: campo obligatorio (PK/FK/medida) que viene vacio; romperia
--                   integridad. decision=RECHAZAR si aparece alguno.
-- Umbral 100% solo para los obligatorios; los nullable no se rechazan.
-- =====================================================================
DELETE FROM DQM_CONTROL_CAMPO WHERE ingesta = 1 AND tipo_control = 'FALTANTE';

INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 1, tabla, campo, 'FALTANTE', total, total - faltantes,
       ROUND(100.0 * (total - faltantes) / NULLIF(total, 0), 2),
       CASE clase WHEN 'PROBLEMATICO' THEN 100.0 ELSE NULL END,
       CASE WHEN clase = 'PROBLEMATICO' AND faltantes > 0 THEN 'RECHAZAR' ELSE 'ACEPTAR' END,
       datetime('now'),
       faltantes || ' faltante(s) de ' || total || ' -- ' || nota
FROM (
    -- ---- Faltantes ESPERADOS (campos nullable, significado de negocio) ----
    SELECT 'TXT_ORDERS' tabla, 'shipped_date' campo,
           COUNT(*) total,
           SUM(shipped_date = '' OR shipped_date = 'NULL') faltantes,
           'ESPERADO' clase,
           'Ordenes registradas pero aun no despachadas; shipped_date es nullable por diseño. Se conservan.' nota
    FROM TXT_ORDERS
    UNION ALL
    SELECT 'TXT_EMPLOYEES', 'reports_to', COUNT(*),
           SUM(reports_to = '' OR reports_to = 'NULL'), 'ESPERADO',
           'Empleado sin superior (tope jerarquico); reports_to es nullable. Se conserva.'
    FROM TXT_EMPLOYEES
    UNION ALL
    SELECT 'TXT_CUSTOMERS', 'region', COUNT(*),
           SUM(region = '' OR region = 'NULL'), 'ESPERADO',
           'Region es un dato postal opcional, no aplica en muchos paises. Se conserva.'
    FROM TXT_CUSTOMERS
    UNION ALL
    SELECT 'TXT_ORDERS', 'ship_region', COUNT(*),
           SUM(ship_region = '' OR ship_region = 'NULL'), 'ESPERADO',
           'Region de envio opcional segun el pais de destino. Se conserva.'
    FROM TXT_ORDERS
    -- ---- Faltantes PROBLEMATICOS (campos obligatorios: PK / FK / medidas) ----
    UNION ALL
    SELECT 'TXT_ORDERS', 'customer_id', COUNT(*),
           SUM(customer_id = '' OR customer_id = 'NULL'), 'PROBLEMATICO',
           'FK obligatoria a cliente: sin ella la orden no se puede atribuir.'
    FROM TXT_ORDERS
    UNION ALL
    SELECT 'TXT_ORDER_DETAILS', 'order_id', COUNT(*),
           SUM(order_id = '' OR order_id = 'NULL'), 'PROBLEMATICO',
           'Parte de la PK de la linea de orden: obligatoria.'
    FROM TXT_ORDER_DETAILS
    UNION ALL
    SELECT 'TXT_ORDER_DETAILS', 'product_id', COUNT(*),
           SUM(product_id = '' OR product_id = 'NULL'), 'PROBLEMATICO',
           'FK obligatoria a producto: define que se vendio.'
    FROM TXT_ORDER_DETAILS
    UNION ALL
    SELECT 'TXT_ORDER_DETAILS', 'quantity', COUNT(*),
           SUM(quantity = '' OR quantity = 'NULL'), 'PROBLEMATICO',
           'Medida obligatoria de la venta: sin cantidad no hay hecho.'
    FROM TXT_ORDER_DETAILS
);

INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S15', datetime('now'), datetime('now'), 'EXITO',
       (SELECT COUNT(*) FROM DQM_PERFILADO WHERE ingesta = 1),
       'Perfilado de Ingesta 1: ' || (SELECT COUNT(*) FROM DQM_PERFILADO WHERE ingesta = 1)
       || ' campos (totales, nulos, distintos, min, max) + '
       || (SELECT COUNT(*) FROM DQM_CONTROL_CAMPO WHERE ingesta = 1 AND tipo_control = 'OUTLIER')
       || ' controles de outliers (IQR) + '
       || (SELECT COUNT(*) FROM DQM_CONTROL_CAMPO WHERE ingesta = 1 AND tipo_control = 'FALTANTE')
       || ' controles de faltantes (esperado/problematico). Valores extremos y faltantes nullable detectados y conservados.';
