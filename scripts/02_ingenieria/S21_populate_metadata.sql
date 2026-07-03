-- =====================================================================
-- S21_populate_metadata.sql
-- Etapa 02 - Ingenieria
--
-- Documenta en la METADATA (MET_) las entidades del DWA: cada capa
-- (TXT_, TMP_, DWA_, DWM_, DQM_, MET_, DP0x_), los campos clave del
-- modelo dimensional y los procesos ETL del pipeline. Forward-documenta
-- el diseno (el modelo estrella se crea en S22) para cumplir el punto 6
-- de la consigna: "documentar el diseno en la Metadata".
--
-- Re-ejecutable: limpia MET_ antes de volver a cargar.
-- =====================================================================

DELETE FROM MET_CAMPO;
DELETE FROM MET_PROCESO;
DELETE FROM MET_TABLA;

-- ---------------------------------------------------------------------
-- MET_TABLA: inventario de entidades por capa
-- ---------------------------------------------------------------------
INSERT INTO MET_TABLA (tabla, capa, tipo, descripcion, origen) VALUES
-- Capa cruda
('TXT_CATEGORIES',    'TXT', 'cruda', 'Categorias de producto, todo TEXT, calcada del DER', 'data/ingesta1/categories.csv'),
('TXT_CUSTOMERS',     'TXT', 'cruda', 'Clientes, todo TEXT', 'data/ingesta1/customers.csv'),
('TXT_EMPLOYEES',     'TXT', 'cruda', 'Empleados, todo TEXT', 'data/ingesta1/employees.csv'),
('TXT_PRODUCTS',      'TXT', 'cruda', 'Productos, todo TEXT', 'data/ingesta1/products.csv'),
('TXT_SUPPLIERS',     'TXT', 'cruda', 'Proveedores, todo TEXT', 'data/ingesta1/suppliers.csv'),
('TXT_SHIPPERS',      'TXT', 'cruda', 'Transportistas, todo TEXT', 'data/ingesta1/shippers.csv'),
('TXT_ORDERS',        'TXT', 'cruda', 'Cabecera de ordenes, todo TEXT', 'data/ingesta1/orders.csv'),
('TXT_ORDER_DETAILS', 'TXT', 'cruda', 'Lineas de orden, todo TEXT', 'data/ingesta1/order_details.csv'),
-- Capa tipada
('TMP_CATEGORIES',    'TMP', 'tipada', 'Categorias con tipos y PK', 'S16_txt_to_tmp.sql'),
('TMP_CUSTOMERS',     'TMP', 'tipada', 'Clientes con tipos y PK', 'S16_txt_to_tmp.sql'),
('TMP_EMPLOYEES',     'TMP', 'tipada', 'Empleados con tipos y PK', 'S16_txt_to_tmp.sql'),
('TMP_PRODUCTS',      'TMP', 'tipada', 'Productos con tipos, PK y FK', 'S16_txt_to_tmp.sql'),
('TMP_SUPPLIERS',     'TMP', 'tipada', 'Proveedores con tipos y PK', 'S16_txt_to_tmp.sql'),
('TMP_SHIPPERS',      'TMP', 'tipada', 'Transportistas con tipos y PK', 'S16_txt_to_tmp.sql'),
('TMP_ORDERS',        'TMP', 'tipada', 'Cabecera de ordenes con tipos, PK y FK', 'S16_txt_to_tmp.sql'),
('TMP_ORDER_DETAILS', 'TMP', 'tipada', 'Lineas de orden con tipos, PK compuesta y FK', 'S16_txt_to_tmp.sql'),
-- Modelo dimensional
('DWA_DIM_TIEMPO',    'DWA', 'dimension', 'Dimension de tiempo derivada de order_date', 'S26_initial_load.sql'),
('DWA_DIM_CLIENTE',   'DWA', 'dimension', 'Dimension cliente (SCD2) + enriquecimiento score/segmento/pib', 'TMP_CUSTOMERS + Ingesta2'),
('DWA_DIM_PRODUCTO',  'DWA', 'dimension', 'Dimension producto (SCD2 por precio) + categoria', 'TMP_PRODUCTS + TMP_CATEGORIES'),
('DWA_DIM_EMPLEADO',  'DWA', 'dimension', 'Dimension empleado (vendedor)', 'TMP_EMPLOYEES'),
('DWA_DIM_SHIPPER',   'DWA', 'dimension', 'Dimension transportista', 'TMP_SHIPPERS'),
('DWA_DIM_GEOGRAFIA', 'DWA', 'dimension', 'Dimension geografica por pais (capital, poblacion)', 'TMP_CUSTOMERS + world-data-2023'),
('DWA_DIM_ORDEN',     'DWA', 'dimension', 'Dimension degenerada con atributos de la orden', 'TMP_ORDERS'),
('DWA_FACT_VENTAS',   'DWA', 'hecho', 'Tabla de hechos: una fila por linea de orden (order_id x product_id)', 'TMP_ORDER_DETAILS'),
-- Memoria
('DWM_CLIENTE_HIST',  'DWM', 'memoria', 'Historial SCD2 de cambios en clientes', 'S33_update_memory.sql'),
('DWM_PRODUCTO_HIST', 'DWM', 'memoria', 'Historial SCD2 de cambios de precio en productos', 'S33_update_memory.sql'),
-- Calidad
('DQM_INVENTARIO_SCRIPTS', 'DQM', 'control', 'Inventario de scripts del pipeline', 'S01_populate_inventory.sql'),
('DQM_LOG_EJECUCION',      'DQM', 'control', 'Log de ejecucion de cada script', 'todos los scripts'),
('DQM_CONTROL_CAMPO',      'DQM', 'control', 'Controles de calidad por campo/tabla', 'S13/S14/S17/S31'),
('DQM_PERFILADO',          'DQM', 'control', 'Perfilado (totales de control) por campo', 'S15_profiling.sql'),
('DQM_ALERTA',             'DQM', 'control', 'Alertas de calidad', 'varios scripts'),
('DQM_DWA_CARGA',          'DQM', 'control', 'Huella de cada carga de entidad del DWA', 'S25/S26'),
-- Metadata
('MET_TABLA',   'MET', 'metadata', 'Inventario de entidades del DWA', 'S21_populate_metadata.sql'),
('MET_CAMPO',   'MET', 'metadata', 'Diccionario de datos (campos)', 'S21_populate_metadata.sql'),
('MET_PROCESO', 'MET', 'metadata', 'Catalogo de procesos ETL', 'S21_populate_metadata.sql');
-- Nota: las tablas de productos de datos (DP01_VENTAS, DP02_CLIENTES,
-- DP03_PRODUCTOS) NO se registran aqui: se crean en la Etapa 4 y cada
-- script (S40/S41/S42) documenta su propia tabla en MET_TABLA al ejecutarse.

-- ---------------------------------------------------------------------
-- MET_CAMPO: diccionario de datos del modelo dimensional (campos clave)
-- ---------------------------------------------------------------------
INSERT INTO MET_CAMPO (tabla, campo, tipo_dato, es_clave, descripcion) VALUES
-- DIM_TIEMPO
('DWA_DIM_TIEMPO', 'tiempo_id',  'INTEGER', 'PK', 'Clave subrogada con formato AAAAMMDD'),
('DWA_DIM_TIEMPO', 'fecha',      'DATE',    'NK', 'Fecha en formato YYYY-MM-DD'),
('DWA_DIM_TIEMPO', 'anio',       'INTEGER', '-',  'Anio'),
('DWA_DIM_TIEMPO', 'trimestre',  'INTEGER', '-',  'Trimestre (1-4)'),
('DWA_DIM_TIEMPO', 'mes',        'INTEGER', '-',  'Mes (1-12)'),
('DWA_DIM_TIEMPO', 'nombre_mes', 'TEXT',    '-',  'Nombre del mes en espanol'),
-- DIM_CLIENTE
('DWA_DIM_CLIENTE', 'cliente_sk',   'INTEGER', 'SK', 'Clave subrogada'),
('DWA_DIM_CLIENTE', 'customer_id',  'TEXT',    'NK', 'Clave natural del cliente'),
('DWA_DIM_CLIENTE', 'company_name', 'TEXT',    '-',  'Razon social'),
('DWA_DIM_CLIENTE', 'cliente_pais', 'TEXT',    '-',  'Pais del cliente'),
('DWA_DIM_CLIENTE', 'score',        'REAL',    '-',  'Score de lealtad (enriquecimiento Ingesta2)'),
('DWA_DIM_CLIENTE', 'segmento',     'TEXT',    '-',  'Segmento ALTO/MEDIO/BAJO/SIN_DATOS (enriquecimiento)'),
('DWA_DIM_CLIENTE', 'pais_pib',     'REAL',    '-',  'PIB del pais (enriquecimiento world-data-2023)'),
('DWA_DIM_CLIENTE', 'vigente',      'INTEGER', '-',  'SCD2: 1 vigente, 0 historico'),
-- DIM_PRODUCTO
('DWA_DIM_PRODUCTO', 'producto_sk',     'INTEGER', 'SK', 'Clave subrogada'),
('DWA_DIM_PRODUCTO', 'product_id',      'INTEGER', 'NK', 'Clave natural del producto'),
('DWA_DIM_PRODUCTO', 'product_name',    'TEXT',    '-',  'Nombre del producto'),
('DWA_DIM_PRODUCTO', 'category_name',   'TEXT',    '-',  'Nombre de categoria (desnormalizado)'),
('DWA_DIM_PRODUCTO', 'precio_unitario', 'REAL',    '-',  'Precio de lista vigente (SCD2)'),
('DWA_DIM_PRODUCTO', 'vigente',         'INTEGER', '-',  'SCD2: 1 vigente, 0 historico'),
-- DIM_EMPLEADO
('DWA_DIM_EMPLEADO', 'empleado_sk',      'INTEGER', 'SK', 'Clave subrogada'),
('DWA_DIM_EMPLEADO', 'employee_id',      'INTEGER', 'NK', 'Clave natural del empleado'),
('DWA_DIM_EMPLEADO', 'empleado_nombre',  'TEXT',    '-',  'Nombre y apellido del vendedor'),
-- DIM_SHIPPER
('DWA_DIM_SHIPPER', 'shipper_sk',   'INTEGER', 'SK', 'Clave subrogada'),
('DWA_DIM_SHIPPER', 'shipper_id',   'INTEGER', 'NK', 'Clave natural del transportista'),
('DWA_DIM_SHIPPER', 'company_name', 'TEXT',    '-',  'Nombre del transportista'),
-- DIM_GEOGRAFIA
('DWA_DIM_GEOGRAFIA', 'geografia_sk', 'INTEGER', 'SK', 'Clave subrogada'),
('DWA_DIM_GEOGRAFIA', 'pais',         'TEXT',    'NK', 'Pais'),
('DWA_DIM_GEOGRAFIA', 'capital',      'TEXT',    '-',  'Capital (enriquecimiento world-data-2023)'),
('DWA_DIM_GEOGRAFIA', 'poblacion',    'REAL',    '-',  'Poblacion (enriquecimiento world-data-2023)'),
-- DIM_ORDEN (degenerada)
('DWA_DIM_ORDEN', 'order_id',     'INTEGER', 'PK', 'Numero de orden (clave degenerada)'),
('DWA_DIM_ORDEN', 'order_date',   'DATE',    '-',  'Fecha de la orden'),
('DWA_DIM_ORDEN', 'freight',      'REAL',    '-',  'Costo de flete'),
('DWA_DIM_ORDEN', 'dias_entrega', 'INTEGER', '-',  'Enriquecimiento derivado: dias entre pedido y despacho (shipped_date - order_date); NULL si no despachada'),
-- FACT_VENTAS
('DWA_FACT_VENTAS', 'venta_sk',        'INTEGER', 'SK', 'Clave subrogada de la linea de venta'),
('DWA_FACT_VENTAS', 'tiempo_id',       'INTEGER', 'FK', 'FK a DWA_DIM_TIEMPO'),
('DWA_FACT_VENTAS', 'cliente_sk',      'INTEGER', 'FK', 'FK a DWA_DIM_CLIENTE'),
('DWA_FACT_VENTAS', 'producto_sk',     'INTEGER', 'FK', 'FK a DWA_DIM_PRODUCTO'),
('DWA_FACT_VENTAS', 'empleado_sk',     'INTEGER', 'FK', 'FK a DWA_DIM_EMPLEADO'),
('DWA_FACT_VENTAS', 'shipper_sk',      'INTEGER', 'FK', 'FK a DWA_DIM_SHIPPER'),
('DWA_FACT_VENTAS', 'order_id',        'INTEGER', 'FK', 'FK degenerada a DWA_DIM_ORDEN'),
('DWA_FACT_VENTAS', 'product_id',      'INTEGER', 'NK', 'Producto (parte del grain natural)'),
('DWA_FACT_VENTAS', 'unidades',        'INTEGER', '-',  'Cantidad vendida (metrica)'),
('DWA_FACT_VENTAS', 'precio_unitario', 'REAL',    '-',  'Precio unitario de la linea (metrica)'),
('DWA_FACT_VENTAS', 'descuento',       'REAL',    '-',  'Descuento aplicado 0-1 (metrica)'),
('DWA_FACT_VENTAS', 'monto_bruto',     'REAL',    '-',  'precio_unitario * unidades (metrica derivada)'),
('DWA_FACT_VENTAS', 'monto_neto',      'REAL',    '-',  'monto_bruto * (1 - descuento) (metrica derivada)');

-- ---------------------------------------------------------------------
-- MET_PROCESO: catalogo de procesos ETL del pipeline
-- ---------------------------------------------------------------------
INSERT INTO MET_PROCESO (proceso_id, nombre, etapa, entrada, salida, descripcion) VALUES
('S00', 'Crear infraestructura', '00_init', 'northwind_dwa.db', 'TXT_*, DQM_*', 'Crea 12 tablas TXT_ y 5 tablas DQM_'),
('S01', 'Poblar inventario',     '00_init', '-', 'DQM_INVENTARIO_SCRIPTS', 'Registra los 27 pasos del pipeline'),
('S10', 'Verificar TXT_',        '01_adquisicion', 'sqlite_master', 'DQM_ALERTA/LOG', 'Verifica que existan las 12 tablas TXT_'),
('S11', 'Crear TMP_',            '01_adquisicion', '-', 'TMP_*', 'Crea 8 tablas TMP_ con tipos y PK/FK'),
('S12', 'Cargar CSV',            '01_adquisicion', 'data/ingesta1/*.csv', 'TXT_*', 'Loader Python: baja los CSV de Ingesta 1 a las tablas TXT_'),
('S13', 'Validar formato',       '01_adquisicion', 'TXT_*', 'DQM_CONTROL_CAMPO', 'Valida formato campo a campo (umbral 95%)'),
('S14', 'Validar PK',            '01_adquisicion', 'TXT_*', 'DQM_CONTROL_CAMPO', 'Valida unicidad de PK (umbral 100%)'),
('S15', 'Perfilado',             '01_adquisicion', 'TXT_*', 'DQM_PERFILADO', 'Perfila totales, nulos, distintos, min/max'),
('S16', 'TXT a TMP',             '01_adquisicion', 'TXT_*', 'TMP_*', 'Copia con CAST y conversion de NULL'),
('S17', 'Validar FK',            '01_adquisicion', 'TMP_*', 'DQM_CONTROL_CAMPO', 'Valida integridad referencial (umbral 100%)'),
('S20', 'Crear metadata',        '02_ingenieria', '-', 'MET_*', 'Crea las tablas de metadata'),
('S21', 'Poblar metadata',       '02_ingenieria', '-', 'MET_*', 'Documenta entidades, campos y procesos'),
('S22', 'Crear modelo DWA',      '02_ingenieria', '-', 'DWA_*', 'Crea el modelo estrella (dimensiones + fact)'),
('S23', 'Crear memoria',         '02_ingenieria', '-', 'DWM_*', 'Crea las tablas de historial SCD2'),
('S24', 'Crear enriquecimiento', '02_ingenieria', 'DWA_*', 'VW_*', 'Crea las vistas analiticas para los tableros'),
('S25', 'Extender DQM',          '02_ingenieria', 'DQM_*', 'DQM_DWA_CARGA, VW_DQM_RESUMEN', 'Soporte de calidad de procesos sobre el DWA'),
('S26', 'Carga inicial',         '02_ingenieria', 'TMP_*', 'DWA_*, DQM_DWA_CARGA', 'Carga dimensiones y fact si supera umbrales'),
('S30', 'Cargar Ingesta2',       '03_actualizacion', 'data/ingesta2/*.csv', 'TXT_*_NOV, TXT_SCORE, TXT_WORLD_DATA', 'Loader Python: baja los CSV de Ingesta 2 a TXT_ con nombres limpios'),
('S31', 'Validar Ingesta2',      '03_actualizacion', 'TXT_*', 'DQM_CONTROL_CAMPO', 'Valida calidad de los datos de Ingesta 2'),
('S32', 'Actualizar DWA',        '03_actualizacion', 'TMP_*', 'DWA_*', 'Aplica altas/bajas/modificaciones'),
('S33', 'Actualizar memoria',    '03_actualizacion', 'DWA_*', 'DWM_*', 'Registra historial SCD2'),
('S34', 'Actualizar enriquec.',  '03_actualizacion', 'DWA_*', 'DWA_*/VW_*', 'Recalcula campos derivados'),
('S35', 'Agregar world-data',    '03_actualizacion', 'world-data-2023.csv', 'DWA_DIM_CLIENTE/GEOGRAFIA', 'Incorpora PIB, capital y poblacion'),
('S36', 'Agregar customer_score','03_actualizacion', 'customers_score.csv', 'DWA_DIM_CLIENTE', 'Incorpora score y segmento'),
('S40', 'Crear DP01_VENTAS',     '04_publicacion', 'DWA_*', 'DP01_VENTAS', 'Producto de datos de ventas'),
('S41', 'Crear DP02_CLIENTES',   '04_publicacion', 'DWA_*', 'DP02_CLIENTES', 'Producto de datos de clientes'),
('S42', 'Crear DP03_PRODUCTOS',  '04_publicacion', 'DWA_*, DWM_PRODUCTO_HIST', 'DP03_PRODUCTOS', 'Producto de datos de productos (catalogo, ranking, cambio de precio)'),
('S43', 'Generar diagramas DER', '04_publicacion', 'esquema vivo (sqlite_master, PRAGMA)', 'docs/DER_*.mermaid/.png/.md + docs/linaje/LINAJE_DP*.svg', 'Loader Python: genera los DER de las 4 capas y el linaje de los DP desde el esquema real de la base'),
('S44', 'Tablero de explotacion', '04_publicacion', 'DP0x, DQM_*', 'Tablero Streamlit (web)', 'App Python: tablero interactivo de ventas/clientes/productos y calidad (DQM)');

-- Huella de ejecucion
INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S21', datetime('now'), datetime('now'), 'EXITO',
       (SELECT COUNT(*) FROM MET_TABLA) + (SELECT COUNT(*) FROM MET_CAMPO) + (SELECT COUNT(*) FROM MET_PROCESO),
       'Metadata poblada: ' || (SELECT COUNT(*) FROM MET_TABLA) || ' tablas, '
       || (SELECT COUNT(*) FROM MET_CAMPO) || ' campos, '
       || (SELECT COUNT(*) FROM MET_PROCESO) || ' procesos documentados';
