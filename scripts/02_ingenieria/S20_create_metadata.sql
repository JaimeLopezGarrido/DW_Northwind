-- =====================================================================
-- S20_create_metadata.sql
-- Etapa 02 - Ingenieria
--
-- Crea el soporte de METADATA (capa MET_) que documenta el DWA:
--   * MET_TABLA   -> una fila por tabla/vista de cada capa (TXT_, TMP_,
--                    DWA_, DWM_, DQM_, MET_, DP0x_), con su rol y origen.
--   * MET_CAMPO   -> diccionario de datos: campos relevantes de cada
--                    entidad, su tipo y si son clave (PK/FK/NK).
--   * MET_PROCESO -> catalogo de procesos ETL del pipeline (entrada,
--                    salida y descripcion de cada script).
--
-- Solo crea las estructuras (CREATE TABLE IF NOT EXISTS). El contenido
-- lo carga S21_populate_metadata.sql. Es repetible sin romper nada.
-- =====================================================================

CREATE TABLE IF NOT EXISTS MET_TABLA (
    tabla        TEXT PRIMARY KEY,   -- nombre de la tabla o vista
    capa         TEXT NOT NULL,      -- TXT | TMP | DWA | DWM | DQM | MET | DP
    tipo         TEXT,               -- cruda | tipada | dimension | hecho | memoria | control | metadata | producto | vista
    descripcion  TEXT,
    origen       TEXT                -- de donde se nutre (script o tabla de origen)
);

CREATE TABLE IF NOT EXISTS MET_CAMPO (
    campo_id     INTEGER PRIMARY KEY AUTOINCREMENT,
    tabla        TEXT NOT NULL REFERENCES MET_TABLA(tabla),
    campo        TEXT NOT NULL,
    tipo_dato    TEXT,               -- INTEGER | REAL | TEXT | DATE ...
    es_clave     TEXT,               -- PK | FK | NK (natural key) | SK (surrogate) | -
    descripcion  TEXT
);

CREATE TABLE IF NOT EXISTS MET_PROCESO (
    proceso_id   TEXT PRIMARY KEY,   -- coincide con script_id del inventario
    nombre       TEXT NOT NULL,
    etapa        TEXT NOT NULL,
    entrada      TEXT,               -- tablas/archivos de entrada
    salida       TEXT,               -- tablas/vistas que produce
    descripcion  TEXT
);

-- Huella de ejecucion
INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
VALUES ('S20', datetime('now'), datetime('now'), 'EXITO', 3,
        'Creadas 3 tablas de metadata: MET_TABLA, MET_CAMPO, MET_PROCESO');
