-- =====================================================================
-- S36_add_customer_score.sql
-- Etapa 03 - Actualizacion
--
-- Incorpora la tabla externa customers_score al DWA (consigna pto 11:
-- "considerar la tabla customer_score y vincularla con la tabla customer.
-- Modificar todos los componentes afectados"). Enriquece DWA_DIM_CLIENTE:
--   * score    <- score de lealtad (0-5) del cliente, dato crudo del CSV.
--   * segmento <- clasificacion DERIVADA del score (decision de diseño,
--                 no viene en el origen): ALTO / MEDIO / BAJO / SIN_DATOS.
--
-- CORTES DE SEGMENTO (sobre score 0-5):
--   ALTO  = 4-5    MEDIO = 2-3    BAJO = 0-1    SIN_DATOS = sin score / conflicto
--
-- MANEJO DEL CONFLICTO (MEREP):
--   El cliente MEREP aparece DOS veces en customers_score con valores
--   contradictorios (4 y 0). Al ser scores en extremos opuestos de la
--   escala de lealtad, no hay forma confiable de desempatar. En lugar de
--   elegir un valor arbitrario, se trata como dato NO CONFIABLE: score
--   queda NULL y segmento = 'SIN_DATOS'. Se documenta en el DQM que el
--   motivo es CONFLICTO (distinto de los clientes que simplemente no
--   tienen score). Criterio: ante ambiguedad irresoluble, no inventar un
--   valor (consigna pto 19: describir el tratamiento de inconsistencias).
--
-- Clientes sin score en el archivo -> segmento 'SIN_DATOS' (motivo: ausencia).
--
-- El enriquecimiento afecta a TODAS las versiones del cliente (el score es
-- un atributo actual del cliente, no historico de la venta).
--
-- Re-ejecutable: UPDATE idempotentes; el control del DQM se limpia antes.
-- Requiere que S30 haya cargado TXT_SCORE.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Conjunto de clientes con score UNICO y valido (excluye los duplicados/
-- en conflicto, que se identifican por tener mas de una fila en TXT_SCORE).
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS VW_TMP_SCORE_VALIDO;
CREATE VIEW VW_TMP_SCORE_VALIDO AS
SELECT customer_id, CAST(MIN(score) AS REAL) AS score
FROM TXT_SCORE
GROUP BY customer_id
HAVING COUNT(*) = 1;   -- solo clientes con UNA fila -> score no conflictivo

-- ---------------------------------------------------------------------
-- 1) Asignar score a los clientes con score valido (no conflictivo)
-- ---------------------------------------------------------------------
UPDATE DWA_DIM_CLIENTE
SET score = (SELECT s.score FROM VW_TMP_SCORE_VALIDO s WHERE s.customer_id = DWA_DIM_CLIENTE.customer_id)
WHERE customer_id IN (SELECT customer_id FROM VW_TMP_SCORE_VALIDO);

-- Los clientes en conflicto (MEREP) o sin score quedan con score NULL
-- (no se les asigna nada): asi 'sin dato' y 'conflicto' convergen en NULL
-- a nivel de score, y se distinguen recien en la documentacion del DQM.

-- ---------------------------------------------------------------------
-- 2) Calcular segmento a partir del score (derivado)
-- ---------------------------------------------------------------------
UPDATE DWA_DIM_CLIENTE
SET segmento = CASE
        WHEN score IS NULL          THEN 'SIN_DATOS'
        WHEN score >= 4             THEN 'ALTO'
        WHEN score >= 2             THEN 'MEDIO'
        ELSE                             'BAJO'
    END;

-- ---------------------------------------------------------------------
-- Documentacion en el DQM: el conflicto de score se registra como CORRECCION
-- (mismo patron que las otras resoluciones: huerfana, normalizacion, capital),
-- con decision ACEPTAR. La DETECCION del conflicto ya quedo en los controles
-- RECHAZAR de S31 (PK y CONSISTENCIA); esta fila documenta como se RESOLVIO.
-- ---------------------------------------------------------------------
DELETE FROM DQM_CONTROL_CAMPO WHERE ingesta = 2 AND tabla = 'TXT_SCORE'
  AND tipo_control IN ('CONFLICTO', 'CORRECCION') AND campo LIKE 'score (%';

-- Una fila por cliente en conflicto (MEREP), documentando la correccion aplicada
INSERT INTO DQM_CONTROL_CAMPO
    (ingesta, tabla, campo, tipo_control, valores_evaluados, valores_validos, pct_calidad, umbral_aceptacion, decision, fecha_control, detalle)
SELECT 2, 'TXT_SCORE', 'score (' || customer_id || ')', 'CORRECCION',
       COUNT(*), COUNT(*),
       100.0, 100.0, 'ACEPTAR', datetime('now'),
       'Cliente ' || customer_id || ' con scores contradictorios (' || GROUP_CONCAT(score) ||
       '), valores en extremos opuestos no desempatables: corregido a SIN_DATOS (score NULL) por no inventar valor. Resuelve los controles PK y CONSISTENCIA de S31.'
FROM TXT_SCORE
GROUP BY customer_id
HAVING COUNT(*) > 1;

-- ---------------------------------------------------------------------
-- Huella en DQM_DWA_CARGA + log
-- ---------------------------------------------------------------------
INSERT INTO DQM_DWA_CARGA (ingesta, tabla_dwa, filas_origen, filas_cargadas, pct_carga, resultado, fecha, detalle)
VALUES
 (2, 'DWA_DIM_CLIENTE.score',
    (SELECT COUNT(DISTINCT customer_id) FROM TXT_SCORE),
    (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1 AND score IS NOT NULL),
    ROUND(100.0 * (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1 AND score IS NOT NULL)
          / NULLIF((SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1), 0), 2),
    'EXITO', datetime('now'), 'Enriquecimiento score de lealtad (customers_score)'),
 (2, 'DWA_DIM_CLIENTE.segmento',
    (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1),
    (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1 AND segmento IS NOT NULL),
    100.0, 'EXITO', datetime('now'), 'Segmento derivado del score (ALTO/MEDIO/BAJO/SIN_DATOS)');

INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
SELECT 'S36', datetime('now'), datetime('now'), 'EXITO',
       (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1 AND score IS NOT NULL),
       'customers_score incorporado: score en '
       || (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1 AND score IS NOT NULL) || '/'
       || (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1) || ' clientes vigentes. Segmentos: '
       || (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1 AND segmento = 'ALTO')  || ' ALTO, '
       || (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1 AND segmento = 'MEDIO') || ' MEDIO, '
       || (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1 AND segmento = 'BAJO')  || ' BAJO, '
       || (SELECT COUNT(*) FROM DWA_DIM_CLIENTE WHERE vigente = 1 AND segmento = 'SIN_DATOS') || ' SIN_DATOS '
       || '(incluye 1 cliente en conflicto: MEREP).';

-- ---------------------------------------------------------------------
-- Cerrar las alertas que S31 abrio por el conflicto de score de MEREP:
-- la de PK (score duplicado) y la de CONSISTENCIA (valores contradictorios).
-- Ambas quedaron atendidas al tratar a MEREP como SIN_DATOS en este paso.
-- ---------------------------------------------------------------------
UPDATE DQM_ALERTA
SET resuelta = 1,
    resuelta_por = 'S36',
    resolucion = 'Score de MEREP en conflicto (4 y 0) resuelto como SIN_DATOS (score NULL, segmento SIN_DATOS); documentado en DQM_CONTROL_CAMPO como CORRECCION (' || datetime('now') || ').'
WHERE script_id = 'S31'
  AND tabla = 'TXT_SCORE'
  AND (mensaje LIKE '%PK%' OR mensaje LIKE '%CONSISTENCIA%')
  AND resuelta = 0;

-- Limpieza de la vista auxiliar
DROP VIEW IF EXISTS VW_TMP_SCORE_VALIDO;
