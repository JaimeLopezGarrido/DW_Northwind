-- =====================================================================
-- S10_create_txt_tables.sql
-- Etapa 01 - Adquisicion
--
-- Las 12 tablas TXT_ de Ingesta 1 las crea S00_create_infrastructure.sql
-- (mismas columnas, tipos y relaciones FK que el DER de Northwind);
-- load_csv.py solo les carga los datos de los CSV. Este script verifica
-- que las 12 tablas esperadas existan, deja constancia en el DQM y --
-- si falta alguna -- registra una alerta critica.
-- =====================================================================

CREATE TEMP TABLE IF NOT EXISTS TMP_TXT_ESPERADAS (tabla TEXT PRIMARY KEY);
DELETE FROM TMP_TXT_ESPERADAS;
INSERT INTO TMP_TXT_ESPERADAS (tabla) VALUES
    ('TXT_CATEGORIES'), ('TXT_CUSTOMERS'), ('TXT_EMPLOYEES'),
    ('TXT_EMPLOYEE_TERRITORIES'), ('TXT_ORDERS'), ('TXT_ORDER_DETAILS'),
    ('TXT_PRODUCTS'), ('TXT_REGIONS'), ('TXT_SHIPPERS'),
    ('TXT_SUPPLIERS'), ('TXT_TERRITORIES'), ('TXT_US_STATES');

-- Alerta critica por cada tabla esperada que todavia no exista
INSERT INTO DQM_ALERTA (nivel, tabla, script_id, mensaje, fecha)
SELECT 'CRITICO', e.tabla, 'S10',
       'Falta ' || e.tabla || ' -- verificar que se ejecuto S00_create_infrastructure.sql antes de seguir con la adquisicion',
       datetime('now')
FROM TMP_TXT_ESPERADAS e
WHERE NOT EXISTS (SELECT 1 FROM sqlite_master m WHERE m.type = 'table' AND m.name = e.tabla);

-- Huella de ejecucion: EXITO si las 12 tablas existen, ERROR si falta alguna
INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S10', datetime('now'), datetime('now'),
       CASE WHEN faltantes = 0 THEN 'EXITO' ELSE 'ERROR' END,
       12 - faltantes,
       'Verificacion de tablas TXT_: ' || (12 - faltantes) || '/12 presentes'
       || CASE WHEN faltantes > 0 THEN ' -- ' || faltantes || ' faltante(s), ver DQM_ALERTA' ELSE '' END
FROM (
    SELECT COUNT(*) AS faltantes
    FROM TMP_TXT_ESPERADAS e
    WHERE NOT EXISTS (SELECT 1 FROM sqlite_master m WHERE m.type = 'table' AND m.name = e.tabla)
);

DROP TABLE TMP_TXT_ESPERADAS;
