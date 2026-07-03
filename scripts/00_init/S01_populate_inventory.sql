-- =====================================================================
-- S01_populate_inventory.sql
-- Etapa 00 - Inicialización
-- Registra los 29 scripts del pipeline en DQM_INVENTARIO_SCRIPTS,
-- con su etapa, descripción y orden de ejecución.
--
-- Nota: la Etapa 01 (Adquisición) incorpora como paso S12 el loader
-- Python S12_load_csv.py (antes loaders/load_csv.py), que baja los CSV
-- a las tablas TXT_. Por eso los scripts de validación/copia de esa
-- etapa quedaron renumerados de forma correlativa a partir de S13.
-- =====================================================================

INSERT INTO DQM_INVENTARIO_SCRIPTS (script_id, etapa, nombre_archivo, descripcion, orden) VALUES
('S00', '00_init',         'S00_create_infrastructure.sql', 'Crea la infraestructura completa: 12 tablas TXT_ (capa cruda) + 5 tablas DQM_ (inventario, log, controles, perfilado y alertas)', 1),
('S01', '00_init',         'S01_populate_inventory.sql',    'Registra los 29 scripts del pipeline en el inventario',                     2),

('S10', '01_adquisicion',  'S10_create_txt_tables.sql',     'Verifica que existan las 12 tablas TXT_ creadas por S00 y alerta si falta alguna', 3),
('S11', '01_adquisicion',  'S11_create_tmp_tables.sql',     'Crea 8 tablas TMP_ con tipos de datos y claves primarias',                  4),
('S12', '01_adquisicion',  'S12_load_csv.py',               'Baja (carga) los CSV de Ingesta 1 a las tablas TXT_ -- loader Python; deja huella en DQM_LOG_EJECUCION', 5),
('S13', '01_adquisicion',  'S13_validate_txt_format.sql',   'Valida formato campo a campo en las tablas TXT_',                           6),
('S14', '01_adquisicion',  'S14_validate_pk.sql',           'Valida unicidad de claves primarias antes de pasar a TMP_',                 7),
('S15', '01_adquisicion',  'S15_profiling.sql',             'Perfilado estadístico: nulos, distintos, mínimos y máximos',                8),
('S16', '01_adquisicion',  'S16_txt_to_tmp.sql',            'Copia datos de TXT_ a TMP_ aplicando CAST y filtros de calidad',            9),
('S17', '01_adquisicion',  'S17_validate_referential.sql',  'Valida integridad referencial (FK) sobre las tablas TMP_',                 10),

('S20', '02_ingenieria',   'S20_create_metadata.sql',       'Crea las tablas de metadatos (MET_)',                                       11),
('S21', '02_ingenieria',   'S21_populate_metadata.sql',     'Documenta entidades, atributos y procesos ETL en la metadata',              12),
('S22', '02_ingenieria',   'S22_create_dwa_model.sql',      'Crea el modelo estrella DWA_ (dimensiones y tabla de hechos)',              13),
('S23', '02_ingenieria',   'S23_create_dwm_memory.sql',     'Crea las tablas de historial de cambios DWM_ (memoria, SCD tipo 2)',        14),
('S24', '02_ingenieria',   'S24_create_enrichment.sql',     'Crea las vistas analíticas de enriquecimiento para los tableros',               15),
('S25', '02_ingenieria',   'S25_create_dqm_full.sql',       'Extiende el DQM con resúmenes y vistas de alertas',                         16),
('S26', '02_ingenieria',   'S26_initial_load.sql',          'Carga inicial: TMP_ hacia dimensiones y tabla de hechos',                   17),

('S30', '03_actualizacion','S30_load_ingesta2_txt.py',      'Baja (carga) los CSV de Ingesta 2 a tablas TXT_ con nombres limpios -- loader Python', 18),
('S31', '03_actualizacion','S31_validate_ingesta2.sql',     'Valida Ingesta 2: formato, PK, integridad, cobertura, faltantes, conflicto', 19),
('S32', '03_actualizacion','S32_update_dwa.sql',            'Aplica al DWA: resuelve huerfana, normaliza paises, SCD2, altas, derivados', 20),
('S33', '03_actualizacion','S33_update_memory.sql',         'Puebla la Memoria DWM_ con el historial campo-a-campo (SCD tipo 2)',         21),
('S34', '03_actualizacion','S34_update_enrichment.sql',     'Verifica la consistencia de los derivados (montos, dias_entrega)',           22),
('S35', '03_actualizacion','S35_add_world_data.sql',        'Incorpora world-data: PIB, capital y poblacion; corrige capital de Brasil',  23),
('S36', '03_actualizacion','S36_add_customer_score.sql',    'Incorpora el score y deriva el segmento; resuelve el conflicto de MEREP',    24),

('S40', '04_publicacion',  'S40_create_dp_ventas.sql',      'Crea el producto de datos DP01_VENTAS (grain linea de venta, dimensiones unidas)', 25),
('S41', '04_publicacion',  'S41_create_dp_clientes.sql',    'Crea el producto de datos DP02_CLIENTES (perfil por cliente con enriquecimiento Ingesta 2)', 26),
('S42', '04_publicacion',  'S42_create_dp_productos.sql',   'Crea el producto de datos DP03_PRODUCTOS (catalogo con ranking y seguimiento de cambio de precio)', 27),
('S43', '04_publicacion',  'S43_generate_der.py',           'Genera los diagramas DER (Mermaid + PNG) desde el esquema vivo de la base -- loader Python', 28),
('S44', '04_publicacion',  'S44_streamlit_app.py',          'Tablero de explotacion en Streamlit (DP0x + DQM): ventas, clientes, productos y calidad -- app Python', 29);

-- Deja huella de su propia ejecución
INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
VALUES ('S01', datetime('now'), datetime('now'), 'EXITO',
        (SELECT COUNT(*) FROM DQM_INVENTARIO_SCRIPTS),
        'Inventario poblado con los 29 scripts del pipeline');
