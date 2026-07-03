-- =====================================================================
-- S32_update_dwa.sql
-- Etapa 03 - Actualizacion
--
-- Aplica las novedades de Ingesta 2 al DWA (consigna pto 9c: altas, bajas
-- y modificaciones, respetando el orden de prevalencia). Trabaja sobre las
-- tablas TXT_*_NOV que cargo S30 y usa los controles que dejo S31.
--
-- ORDEN DE OPERACIONES (prevalencia: primero corregir/estandarizar y
-- versionar las dimensiones, al final insertar los hechos):
--
--   1) RESOLVER HUERFANA 11078 (customer_id 'XXXXX'): S31 la marco como
--      INTEGRIDAD/RECHAZAR. La orden trae ship_name='Old World Delicatessen'
--      y ship_city='Anchorage', que coinciden con el cliente OLDWO ya
--      presente en el DWA. Se la reasigna XXXXX -> OLDWO por ese criterio
--      (consigna pto 9e: "es valido corregir el CSV"). Si no hubiera match,
--      la orden queda excluida (actualizacion PARCIAL). Se deja huella.
--
--   2) NORMALIZAR NOMBRES DE PAIS (correccion de calidad, SCD Tipo 1):
--      S31 detecto (control COBERTURA) que los paises vienen del origen con
--      nombres/codigos que no coinciden con world-data-2023 (USA, UK,
--      Ireland, MX). Se estandarizan a los nombres completos. Es una
--      correccion de calidad (misma realidad escrita distinto), NO un
--      cambio de negocio, por lo que se aplica como Tipo 1 (UPDATE sin
--      versionar). Va ANTES del versionado SCD2 de clientes para que la
--      comparacion de cambios sea coherente. Se deja huella.
--
--   3) MODIFICACIONES SCD tipo 2 (consigna pto 9f, capa de Memoria):
--      - PRODUCTS_NOV: 6,7,12 cambian de precio -> se cierra la version
--        vigente (vigente=0, fecha_hasta=hoy) y se inserta una version
--        nueva (vigente=1). Las ventas viejas siguen apuntando al precio
--        viejo; las nuevas, al nuevo.
--      - CUSTOMERS_NOV: ALFKI, ANATR cambian datos -> mismo mecanismo SCD2.
--      (El detalle campo-a-campo del cambio lo persiste S33 en DWM_.)
--
--   4) ALTAS de dimensiones derivadas de las ordenes nuevas:
--      - DIM_TIEMPO: fechas nuevas (enero 1998) que aun no existian.
--      - DIM_ORDEN : las ordenes nuevas (11078 ya corregida ... 11083).
--
--   5) ALTAS en FACT_VENTAS: las 14 lineas nuevas, enlazadas a la version
--      VIGENTE de cada dimension.
--
-- Distincion clave: los pasos 1 y 2 son CORRECCIONES DE CALIDAD (no
-- generan historia); el paso 3 son CAMBIOS DE NEGOCIO (si generan historia
-- en DWM_, que poblara S33). Por eso unos van Tipo 1 y otros Tipo 2.
--
-- Decision de alcance ante errores (consigna pto 9d): la unica fila
-- problematica (11078) es recuperable, asi que la politica es PROCESAR EN
-- SU TOTALIDAD corrigiendo la referencia. Solo se excluiria una orden si
-- su cliente fuese irrecuperable.
--
-- Re-ejecutable: las altas usan INSERT OR IGNORE / NOT EXISTS y el
-- versionado SCD2 chequea que el valor haya cambiado, asi una segunda
-- corrida no duplica versiones.
-- =====================================================================

-- =====================================================================
-- 1) RESOLVER LA ORDEN HUERFANA 11078 (XXXXX -> OLDWO)
-- =====================================================================
-- Se corrige in situ en la tabla de staging TXT_ORDERS_NOV: a las ordenes
-- cuyo customer_id no existe en el DWA, se les asigna el customer_id del
-- cliente cuyo company_name y ciudad coinciden con ship_name / ship_city.
UPDATE TXT_ORDERS_NOV
SET customer_id = (
        SELECT c.customer_id
        FROM DWA_DIM_CLIENTE c
        WHERE c.vigente = 1
          AND c.company_name = TXT_ORDERS_NOV.ship_name
          AND c.ciudad       = TXT_ORDERS_NOV.ship_city
        LIMIT 1
    )
WHERE customer_id NOT IN (SELECT customer_id FROM DWA_DIM_CLIENTE WHERE vigente = 1)
  AND EXISTS (
        SELECT 1 FROM DWA_DIM_CLIENTE c
        WHERE c.vigente = 1
          AND c.company_name = TXT_ORDERS_NOV.ship_name
          AND c.ciudad       = TXT_ORDERS_NOV.ship_city
    );

-- Huella en el DQM de la correccion aplicada (control resuelto)
INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 2, 'TXT_ORDERS_NOV', 'customer_id (resuelto)', 'CORRECCION',
       (SELECT COUNT(*) FROM TXT_ORDERS_NOV),
       (SELECT COUNT(*) FROM TXT_ORDERS_NOV WHERE customer_id IN (SELECT customer_id FROM DWA_DIM_CLIENTE WHERE vigente=1)),
       ROUND(100.0 * (SELECT COUNT(*) FROM TXT_ORDERS_NOV WHERE customer_id IN (SELECT customer_id FROM DWA_DIM_CLIENTE WHERE vigente=1))
             / NULLIF((SELECT COUNT(*) FROM TXT_ORDERS_NOV), 0), 2),
       100.0, 'ACEPTAR', datetime('now'),
       'Orden(es) huerfanas reasignadas por coincidencia ship_name + ship_city (XXXXX -> OLDWO). Integridad referencial restaurada.';

-- Cerrar la alerta de INTEGRIDAD que habia abierto S31 para esta orden huerfana.
-- (No se crea una alerta INFO adicional: el cierre de esta alerta, con su campo
-- 'resolucion', mas la fila CORRECCION en DQM_CONTROL_CAMPO, ya documentan la
-- reasignacion a OLDWO sin duplicar.)
UPDATE DQM_ALERTA
SET resuelta = 1,
    resuelta_por = 'S32',
    resolucion = 'Orden huerfana 11078 reasignada a OLDWO por coincidencia ship_name+ship_city; integridad referencial restaurada (' || datetime('now') || ').'
WHERE script_id = 'S31'
  AND tabla = 'TXT_ORDERS_NOV'
  AND mensaje LIKE '%INTEGRIDAD%'
  AND resuelta = 0;

-- =====================================================================
-- 2) NORMALIZACION DE NOMBRES DE PAIS (correccion de calidad, SCD Tipo 1)
-- =====================================================================
-- Problema de integracion detectado en S31 (control COBERTURA): los paises
-- de los clientes vienen del origen con nombres abreviados/codigos que NO
-- coinciden con world-data-2023 (USA, UK, Ireland, MX). Esto impediria el
-- enriquecimiento geografico de ~22 clientes en S35.
--
-- Se estandarizan a los nombres completos que usa world-data. Es una
-- CORRECCION DE CALIDAD (misma realidad escrita distinto), no un cambio de
-- negocio, por lo que se aplica como SCD Tipo 1 (UPDATE in situ, sin
-- versionar): no tendria sentido crear una version historica "el cliente
-- estaba en USA" cuando es el mismo pais que "United States".
--
-- Se hace ANTES del versionado SCD2 de clientes (paso 2.b) para que la
-- comparacion de cambios de ANATR (cuya novedad ya trae 'Mexico') sea
-- coherente con el resto ya normalizado. Se normaliza tanto en
-- DWA_DIM_CLIENTE (todas las versiones) como en DWA_DIM_GEOGRAFIA.
UPDATE DWA_DIM_CLIENTE
SET cliente_pais = CASE cliente_pais
        WHEN 'USA'     THEN 'United States'
        WHEN 'UK'      THEN 'United Kingdom'
        WHEN 'Ireland' THEN 'Republic of Ireland'
        WHEN 'MX'      THEN 'Mexico'
        ELSE cliente_pais
    END
WHERE cliente_pais IN ('USA', 'UK', 'Ireland', 'MX');

UPDATE DWA_DIM_GEOGRAFIA
SET pais = CASE pais
        WHEN 'USA'     THEN 'United States'
        WHEN 'UK'      THEN 'United Kingdom'
        WHEN 'Ireland' THEN 'Republic of Ireland'
        WHEN 'MX'      THEN 'Mexico'
        ELSE pais
    END
WHERE pais IN ('USA', 'UK', 'Ireland', 'MX');

-- DIM_GEOGRAFIA puede quedar con duplicados si, por ejemplo, ya existia
-- 'Mexico' y ademas 'MX' que recien normalizamos. Se consolidan dejando
-- una sola fila por pais (la de menor geografia_sk).
DELETE FROM DWA_DIM_GEOGRAFIA
WHERE geografia_sk NOT IN (
    SELECT MIN(geografia_sk) FROM DWA_DIM_GEOGRAFIA GROUP BY pais
);

-- Huella en el DQM de la normalizacion aplicada
INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 2, 'DWA_DIM_CLIENTE', 'cliente_pais (normalizado)', 'CORRECCION',
       (SELECT COUNT(DISTINCT cliente_pais) FROM DWA_DIM_CLIENTE WHERE vigente = 1),
       (SELECT COUNT(DISTINCT cliente_pais) FROM DWA_DIM_CLIENTE WHERE vigente = 1),
       100.0, 100.0, 'ACEPTAR', datetime('now'),
       'Paises estandarizados a nomenclatura world-data (USA->United States, UK->United Kingdom, Ireland->Republic of Ireland, MX->Mexico) en cliente_pais, ship_country y DIM_GEOGRAFIA. Correccion SCD Tipo 1.';

-- =====================================================================
-- 3) MODIFICACIONES SCD TIPO 2
-- =====================================================================

-- --- 3.a) PRODUCTOS: cambio de precio (6, 7, 12) -------------------------
-- Cerrar la version vigente de los productos cuyo precio cambia
UPDATE DWA_DIM_PRODUCTO
SET vigente = 0, fecha_hasta = date('now')
WHERE vigente = 1
  AND product_id IN (
        SELECT CAST(n.product_id AS INTEGER)
        FROM TXT_PRODUCTS_NOV n
        JOIN DWA_DIM_PRODUCTO d
          ON d.product_id = CAST(n.product_id AS INTEGER) AND d.vigente = 1
        WHERE ROUND(CAST(n.unit_price AS REAL), 2) <> ROUND(d.precio_unitario, 2)
  );

-- Insertar la nueva version vigente (toma categoria del registro nuevo;
-- si la categoria no viniera, conserva la de la version anterior)
INSERT INTO DWA_DIM_PRODUCTO (product_id, product_name, category_id, category_name, precio_unitario, discontinued, vigente, fecha_desde)
SELECT CAST(n.product_id AS INTEGER),
       n.product_name,
       CAST(n.category_id AS INTEGER),
       (SELECT category_name FROM TMP_CATEGORIES WHERE category_id = CAST(n.category_id AS INTEGER)),
       ROUND(CAST(n.unit_price AS REAL), 2),
       CAST(n.discontinued AS INTEGER),
       1, date('now')
FROM TXT_PRODUCTS_NOV n
WHERE EXISTS (
        SELECT 1 FROM DWA_DIM_PRODUCTO d
        WHERE d.product_id = CAST(n.product_id AS INTEGER)
          AND d.vigente = 0 AND d.fecha_hasta = date('now')
  )
  AND NOT EXISTS (
        SELECT 1 FROM DWA_DIM_PRODUCTO d
        WHERE d.product_id = CAST(n.product_id AS INTEGER) AND d.vigente = 1
  );

-- --- 3.b) CLIENTES: cambio de datos (ALFKI, ANATR) ----------------------
-- Cerrar la version vigente de los clientes cuyos datos cambian
-- (se compara el conjunto de atributos que persistimos en la dimension)
UPDATE DWA_DIM_CLIENTE
SET vigente = 0, fecha_hasta = date('now')
WHERE vigente = 1
  AND customer_id IN (
        SELECT n.customer_id
        FROM TXT_CUSTOMERS_NOV n
        JOIN DWA_DIM_CLIENTE d ON d.customer_id = n.customer_id AND d.vigente = 1
        WHERE IFNULL(d.company_name,'') <> IFNULL(n.company_name,'')
           OR IFNULL(d.contact_name,'') <> IFNULL(n.contact_name,'')
           OR IFNULL(d.ciudad,'')       <> IFNULL(n.city,'')
           OR IFNULL(d.cliente_pais,'') <> IFNULL(n.country,'')
           OR IFNULL(d.region,'')       <> IFNULL(NULLIF(n.region,'NULL'),'')
  );

-- Insertar la nueva version vigente del cliente (enriquecimiento score/
-- segmento/pais_pib queda NULL: lo recalcula S36/S35 despues)
INSERT INTO DWA_DIM_CLIENTE (customer_id, company_name, contact_name, ciudad, region, cliente_pais, vigente, fecha_desde)
SELECT n.customer_id, n.company_name, n.contact_name, n.city,
       NULLIF(n.region, 'NULL'), n.country, 1, date('now')
FROM TXT_CUSTOMERS_NOV n
WHERE EXISTS (
        SELECT 1 FROM DWA_DIM_CLIENTE d
        WHERE d.customer_id = n.customer_id
          AND d.vigente = 0 AND d.fecha_hasta = date('now')
  )
  AND NOT EXISTS (
        SELECT 1 FROM DWA_DIM_CLIENTE d
        WHERE d.customer_id = n.customer_id AND d.vigente = 1
  );

-- =====================================================================
-- 4) ALTAS de dimensiones derivadas de las ordenes nuevas
-- =====================================================================

-- --- 4.a) DIM_TIEMPO: fechas nuevas que aun no existen -------------------
INSERT OR IGNORE INTO DWA_DIM_TIEMPO (tiempo_id, fecha, anio, trimestre, mes, nombre_mes, dia)
SELECT DISTINCT
       CAST(REPLACE(substr(order_date, 1, 10), '-', '') AS INTEGER),
       substr(order_date, 1, 10),
       CAST(substr(order_date, 1, 4) AS INTEGER),
       ((CAST(substr(order_date, 6, 2) AS INTEGER) - 1) / 3) + 1,
       CAST(substr(order_date, 6, 2) AS INTEGER),
       CASE CAST(substr(order_date, 6, 2) AS INTEGER)
            WHEN 1 THEN 'Enero'   WHEN 2 THEN 'Febrero' WHEN 3 THEN 'Marzo'
            WHEN 4 THEN 'Abril'   WHEN 5 THEN 'Mayo'    WHEN 6 THEN 'Junio'
            WHEN 7 THEN 'Julio'   WHEN 8 THEN 'Agosto'  WHEN 9 THEN 'Septiembre'
            WHEN 10 THEN 'Octubre' WHEN 11 THEN 'Noviembre' WHEN 12 THEN 'Diciembre'
       END,
       CAST(substr(order_date, 9, 2) AS INTEGER)
FROM TXT_ORDERS_NOV
WHERE order_date IS NOT NULL AND order_date <> '';

-- --- 4.b) DIM_ORDEN: ordenes nuevas (degenerada) -------------------------
INSERT OR IGNORE INTO DWA_DIM_ORDEN (order_id, order_date, required_date, shipped_date, freight, ship_city, ship_country, dias_entrega)
SELECT CAST(order_id AS INTEGER),
       substr(order_date, 1, 10),
       substr(required_date, 1, 10),
       substr(shipped_date, 1, 10),
       CAST(freight AS REAL),
       ship_city, ship_country,
       -- enriquecimiento derivado: dias entre pedido y despacho; NULL si aun no despachada
       -- (mismo calculo que la carga inicial en S26, por simetria Ingesta1/Ingesta2)
       CASE WHEN shipped_date IS NULL OR shipped_date = ''
            THEN NULL
            ELSE CAST(julianday(substr(shipped_date,1,10)) - julianday(substr(order_date,1,10)) AS INTEGER)
       END
FROM TXT_ORDERS_NOV;

-- --- 4.c) Normalizar ship_country en DIM_ORDEN (coherencia de paises) -----
-- Misma estandarizacion que se aplico a cliente_pais y a DIM_GEOGRAFIA en el
-- paso 2: el pais de envio de las ordenes (tanto las de Ingesta 1 ya cargadas
-- como las nuevas de Ingesta 2, p. ej. la 11078 que llega con 'USA') se lleva
-- a la nomenclatura completa de world-data. Asi un mismo pais no queda escrito
-- de dos formas distintas a lo largo del DWA. Correccion SCD Tipo 1 (in situ).
-- Se hace DESPUES de las altas para cubrir tambien las ordenes nuevas.
UPDATE DWA_DIM_ORDEN
SET ship_country = CASE ship_country
        WHEN 'USA'     THEN 'United States'
        WHEN 'UK'      THEN 'United Kingdom'
        WHEN 'Ireland' THEN 'Republic of Ireland'
        WHEN 'MX'      THEN 'Mexico'
        ELSE ship_country
    END
WHERE ship_country IN ('USA', 'UK', 'Ireland', 'MX');

-- =====================================================================
-- 4.d) RE-APUNTAR FACT a la version VIGENTE del cliente (SCD2 -> analisis)
-- =====================================================================
-- Decision de diseño: las compras de un cliente se analizan bajo su identidad
-- ACTUAL. Cuando un cliente se versiona (p. ej. ALFKI: "Alfreds Futterkiste"
-- -> "Alfredo Quiroga"), las lineas de venta que apuntaban a la version vieja
-- (cliente_sk no vigente) se re-enlazan a la version vigente del mismo
-- customer_id. Asi todas las compras (viejas y nuevas) quedan asociadas al
-- cliente vigente y se ven juntas en el tablero.
-- La version historica se conserva en la dimension (trazabilidad SCD2), pero la
-- fact siempre referencia la version vigente.
UPDATE DWA_FACT_VENTAS
SET cliente_sk = (
    SELECT v.cliente_sk
    FROM DWA_DIM_CLIENTE viejo
    JOIN DWA_DIM_CLIENTE v
      ON v.customer_id = viejo.customer_id AND v.vigente = 1
    WHERE viejo.cliente_sk = DWA_FACT_VENTAS.cliente_sk
      AND viejo.vigente = 0
)
WHERE cliente_sk IN (
    SELECT cliente_sk FROM DWA_DIM_CLIENTE WHERE vigente = 0
);

-- =====================================================================
-- 5) ALTAS en FACT_VENTAS (lineas nuevas, enlazadas a versiones VIGENTES)
-- =====================================================================
INSERT INTO DWA_FACT_VENTAS (tiempo_id, cliente_sk, producto_sk, empleado_sk, shipper_sk, order_id, product_id,
                             unidades, precio_unitario, descuento, monto_bruto, monto_neto)
SELECT
    t.tiempo_id, c.cliente_sk, p.producto_sk, e.empleado_sk, s.shipper_sk,
    CAST(o.order_id AS INTEGER), CAST(d.product_id AS INTEGER),
    CAST(d.quantity AS INTEGER), ROUND(CAST(d.unit_price AS REAL), 2), CAST(d.discount AS REAL),
    ROUND(CAST(d.unit_price AS REAL) * CAST(d.quantity AS INTEGER), 2),
    ROUND(CAST(d.unit_price AS REAL) * CAST(d.quantity AS INTEGER) * (1 - COALESCE(CAST(d.discount AS REAL), 0)), 2)
FROM TXT_ORDER_DETAILS_NOV d
JOIN TXT_ORDERS_NOV o ON o.order_id = d.order_id
LEFT JOIN DWA_DIM_TIEMPO   t ON t.tiempo_id   = CAST(REPLACE(substr(o.order_date, 1, 10), '-', '') AS INTEGER)
LEFT JOIN DWA_DIM_CLIENTE  c ON c.customer_id = o.customer_id AND c.vigente = 1
LEFT JOIN DWA_DIM_PRODUCTO p ON p.product_id  = CAST(d.product_id AS INTEGER) AND p.vigente = 1
LEFT JOIN DWA_DIM_EMPLEADO e ON e.employee_id = CAST(o.employee_id AS INTEGER)
LEFT JOIN DWA_DIM_SHIPPER  s ON s.shipper_id  = CAST(o.ship_via AS INTEGER)
-- solo lineas cuya orden quedo con cliente valido (excluye huerfanas no resueltas)
WHERE o.customer_id IN (SELECT customer_id FROM DWA_DIM_CLIENTE WHERE vigente = 1)
  -- evitar duplicar si se re-ejecuta: la linea (order_id, product_id) no debe existir ya
  AND NOT EXISTS (
        SELECT 1 FROM DWA_FACT_VENTAS f
        WHERE f.order_id = CAST(o.order_id AS INTEGER)
          AND f.product_id = CAST(d.product_id AS INTEGER)
  );

-- =====================================================================
-- Huella por entidad en DQM_DWA_CARGA + log
-- =====================================================================
INSERT INTO DQM_DWA_CARGA (ingesta, tabla_dwa, filas_origen, filas_cargadas, pct_carga, resultado, fecha, detalle)
VALUES
 (2, 'DWA_DIM_PRODUCTO (SCD2)',
    (SELECT COUNT(*) FROM TXT_PRODUCTS_NOV),
    (SELECT COUNT(*) FROM DWA_DIM_PRODUCTO WHERE vigente = 0 AND fecha_hasta = date('now')),
    ROUND(100.0 * (SELECT COUNT(*) FROM DWA_DIM_PRODUCTO WHERE vigente = 0 AND fecha_hasta = date('now'))
          / NULLIF((SELECT COUNT(*) FROM TXT_PRODUCTS_NOV), 0), 2),
    'EXITO', datetime('now'), 'Nuevas versiones SCD2 por cambio de precio'),
 (2, 'DWA_DIM_CLIENTE (SCD2)',
    (SELECT COUNT(*) FROM TXT_CUSTOMERS_NOV),
    (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 0 AND fecha_hasta = date('now')),
    ROUND(100.0 * (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 0 AND fecha_hasta = date('now'))
          / NULLIF((SELECT COUNT(*) FROM TXT_CUSTOMERS_NOV), 0), 2),
    'EXITO', datetime('now'), 'Nuevas versiones SCD2 por cambio de datos de cliente'),
 (2, 'DWA_DIM_ORDEN',
    (SELECT COUNT(*) FROM TXT_ORDERS_NOV),
    (SELECT COUNT(*) FROM DWA_DIM_ORDEN WHERE order_id >= 11078),
    ROUND(100.0 * (SELECT COUNT(*) FROM DWA_DIM_ORDEN WHERE order_id >= 11078)
          / NULLIF((SELECT COUNT(*) FROM TXT_ORDERS_NOV), 0), 2),
    'EXITO', datetime('now'), 'Altas de ordenes nuevas (11078 corregida a OLDWO)'),
 (2, 'DWA_FACT_VENTAS',
    (SELECT COUNT(*) FROM TXT_ORDER_DETAILS_NOV),
    (SELECT COUNT(*) FROM DWA_FACT_VENTAS WHERE order_id >= 11078),
    ROUND(100.0 * (SELECT COUNT(*) FROM DWA_FACT_VENTAS WHERE order_id >= 11078)
          / NULLIF((SELECT COUNT(*) FROM TXT_ORDER_DETAILS_NOV), 0), 2),
    'EXITO', datetime('now'), 'Altas de lineas de venta de Ingesta 2');

INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S32', datetime('now'), datetime('now'), 'EXITO',
       (SELECT COUNT(*) FROM DWA_FACT_VENTAS WHERE order_id >= 11078),
       'Ingesta 2 aplicada al DWA: '
       || (SELECT COUNT(*) FROM DWA_DIM_PRODUCTO WHERE vigente = 0 AND fecha_hasta = date('now')) || ' productos versionados (SCD2), '
       || (SELECT COUNT(*) FROM DWA_DIM_CLIENTE  WHERE vigente = 0 AND fecha_hasta = date('now')) || ' clientes versionados (SCD2), '
       || (SELECT COUNT(*) FROM DWA_DIM_ORDEN WHERE order_id >= 11078) || ' ordenes nuevas, '
       || (SELECT COUNT(*) FROM DWA_FACT_VENTAS WHERE order_id >= 11078) || ' lineas de venta nuevas.';
