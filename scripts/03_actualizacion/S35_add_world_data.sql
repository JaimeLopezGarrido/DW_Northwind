-- =====================================================================
-- S35_add_world_data.sql
-- Etapa 03 - Actualizacion
--
-- Incorpora la tabla externa world-data-2023 al DWA (consigna pto 10:
-- "considerar la tabla de paises y vincularla con las tablas que
-- correspondan. Modificar todos los componentes afectados"). Enriquece:
--   * DWA_DIM_CLIENTE.pais_pib   <- PIB (GDP) del pais del cliente
--   * DWA_DIM_GEOGRAFIA.capital  <- capital del pais
--   * DWA_DIM_GEOGRAFIA.poblacion<- poblacion del pais
--
-- DESAFIOS DE INTEGRACION resueltos aqui:
--
-- 1) FORMATO SUCIO de los valores: en TXT_WORLD_DATA (capa cruda, todo TEXT)
--    el GDP viene como '$21,427,700,000,000 ' y la poblacion como
--    '328,239,523'. Se limpian quitando '$', comas y espacios antes de
--    castear a numero.
--
-- 2) NOMBRES DE PAIS: S32 ya normalizo los paises del DWA a la nomenclatura
--    de world-data (USA->United States, etc.), por lo que el join directo
--    por nombre funciona para los 21 paises. Aun asi se usa una tabla de
--    equivalencias (CTE map_pais) como RED DEFENSIVA: si el join directo
--    falla, intenta por equivalencia conocida. Asi S35 es robusto aunque
--    se ejecute sobre paises no normalizados.
--
-- 3) DATO CORRUPTO: la capital de Brasil viene corrupta en el origen
--    ('Bras' + caracteres de reemplazo, por un problema de encoding previo
--    a la entrega). Se corrige puntualmente a 'Brasilia' (consigna pto 9e:
--    "es valido corregir el CSV si tuviera un error"). Se deja huella.
--
-- Re-ejecutable: son UPDATE idempotentes (siempre asignan el mismo valor).
-- Requiere que S30 haya cargado TXT_WORLD_DATA y que el DWA exista.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Vista temporal de world-data ya limpio y con pais resuelto. Se crea como
-- vista para reutilizarla en los tres UPDATE sin repetir la limpieza.
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS VW_TMP_WORLD_LIMPIO;
CREATE VIEW VW_TMP_WORLD_LIMPIO AS
SELECT
    TRIM(country) AS pais_origen,
    -- GDP: quitar '$', comas y espacios -> REAL
    CAST(NULLIF(REPLACE(REPLACE(REPLACE(gdp, '$', ''), ',', ''), ' ', ''), '') AS REAL) AS pib,
    -- Poblacion: quitar comas y espacios -> INTEGER
    CAST(NULLIF(REPLACE(REPLACE(population, ',', ''), ' ', ''), '') AS INTEGER) AS poblacion,
    -- Capital: corregir el dato corrupto de Brasil; el resto tal cual
    CASE WHEN TRIM(country) = 'Brazil' THEN 'Brasilia'
         ELSE NULLIF(TRIM(capital_major_city), '') END AS capital
FROM TXT_WORLD_DATA;

-- ---------------------------------------------------------------------
-- 1) DWA_DIM_CLIENTE.pais_pib  (PIB del pais del cliente)
--    Join por nombre directo o por equivalencia conocida (red defensiva).
--    Afecta a TODAS las versiones del cliente (el PIB del pais es un
--    atributo geografico, no historico del cliente).
-- ---------------------------------------------------------------------
UPDATE DWA_DIM_CLIENTE
SET pais_pib = (
    SELECT w.pib
    FROM VW_TMP_WORLD_LIMPIO w
    WHERE w.pais_origen = DWA_DIM_CLIENTE.cliente_pais
       OR w.pais_origen = (
            CASE DWA_DIM_CLIENTE.cliente_pais
                WHEN 'USA'     THEN 'United States'
                WHEN 'UK'      THEN 'United Kingdom'
                WHEN 'Ireland' THEN 'Republic of Ireland'
                WHEN 'MX'      THEN 'Mexico'
                ELSE DWA_DIM_CLIENTE.cliente_pais
            END)
    LIMIT 1
)
WHERE EXISTS (
    SELECT 1 FROM VW_TMP_WORLD_LIMPIO w
    WHERE w.pais_origen = DWA_DIM_CLIENTE.cliente_pais
       OR w.pais_origen = (
            CASE DWA_DIM_CLIENTE.cliente_pais
                WHEN 'USA' THEN 'United States' WHEN 'UK' THEN 'United Kingdom'
                WHEN 'Ireland' THEN 'Republic of Ireland' WHEN 'MX' THEN 'Mexico'
                ELSE DWA_DIM_CLIENTE.cliente_pais END)
);

-- ---------------------------------------------------------------------
-- 2) DWA_DIM_GEOGRAFIA.capital y .poblacion
-- ---------------------------------------------------------------------
UPDATE DWA_DIM_GEOGRAFIA
SET capital = (
        SELECT w.capital FROM VW_TMP_WORLD_LIMPIO w
        WHERE w.pais_origen = DWA_DIM_GEOGRAFIA.pais
           OR w.pais_origen = (CASE DWA_DIM_GEOGRAFIA.pais
                WHEN 'USA' THEN 'United States' WHEN 'UK' THEN 'United Kingdom'
                WHEN 'Ireland' THEN 'Republic of Ireland' WHEN 'MX' THEN 'Mexico'
                ELSE DWA_DIM_GEOGRAFIA.pais END)
        LIMIT 1
    ),
    poblacion = (
        SELECT w.poblacion FROM VW_TMP_WORLD_LIMPIO w
        WHERE w.pais_origen = DWA_DIM_GEOGRAFIA.pais
           OR w.pais_origen = (CASE DWA_DIM_GEOGRAFIA.pais
                WHEN 'USA' THEN 'United States' WHEN 'UK' THEN 'United Kingdom'
                WHEN 'Ireland' THEN 'Republic of Ireland' WHEN 'MX' THEN 'Mexico'
                ELSE DWA_DIM_GEOGRAFIA.pais END)
        LIMIT 1
    );

-- ---------------------------------------------------------------------
-- Huella de la correccion puntual del dato corrupto (capital de Brasil)
-- ---------------------------------------------------------------------
DELETE FROM DQM_CONTROL_CAMPO WHERE ingesta = 2 AND tipo_control = 'CORRECCION'
  AND campo = 'capital_major_city (Brazil)';
INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
VALUES
 (2, 'TXT_WORLD_DATA', 'capital_major_city (Brazil)', 'CORRECCION',
  1, 1, 100.0, 100.0, 'ACEPTAR', datetime('now'),
  'Capital de Brasil corrupta en origen (encoding) -> corregida a Brasilia al cargar en DIM_GEOGRAFIA.');

-- ---------------------------------------------------------------------
-- Huella en DQM_DWA_CARGA + log
-- ---------------------------------------------------------------------
INSERT INTO DQM_DWA_CARGA (ingesta, tabla_dwa, filas_origen, filas_cargadas, pct_carga, resultado, fecha, detalle)
VALUES
 (2, 'DWA_DIM_CLIENTE.pais_pib',
    (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1),
    (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1 AND pais_pib IS NOT NULL),
    ROUND(100.0 * (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1 AND pais_pib IS NOT NULL)
          / NULLIF((SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1), 0), 2),
    'EXITO', datetime('now'), 'Enriquecimiento PIB del pais (world-data-2023)'),
 (2, 'DWA_DIM_GEOGRAFIA (capital/poblacion)',
    (SELECT COUNT(*) FROM DWA_DIM_GEOGRAFIA),
    (SELECT COUNT(*) FROM DWA_DIM_GEOGRAFIA WHERE capital IS NOT NULL AND poblacion IS NOT NULL),
    ROUND(100.0 * (SELECT COUNT(*) FROM DWA_DIM_GEOGRAFIA WHERE capital IS NOT NULL AND poblacion IS NOT NULL)
          / NULLIF((SELECT COUNT(*) FROM DWA_DIM_GEOGRAFIA), 0), 2),
    'EXITO', datetime('now'), 'Enriquecimiento capital y poblacion (world-data-2023)');

INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S35', datetime('now'), datetime('now'), 'EXITO',
       (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1 AND pais_pib IS NOT NULL),
       'world-data-2023 incorporada: PIB en '
       || (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1 AND pais_pib IS NOT NULL) || '/'
       || (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1) || ' clientes vigentes; capital+poblacion en '
       || (SELECT COUNT(*) FROM DWA_DIM_GEOGRAFIA WHERE capital IS NOT NULL) || '/'
       || (SELECT COUNT(*) FROM DWA_DIM_GEOGRAFIA) || ' paises. Capital de Brasil corregida (dato corrupto en origen).';

-- Limpieza de la vista auxiliar
DROP VIEW IF EXISTS VW_TMP_WORLD_LIMPIO;
