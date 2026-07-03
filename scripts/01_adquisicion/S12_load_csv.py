# =====================================================================
# S12_load_csv.py
# Etapa 01 - Adquisicion
#
# Baja (carga) los CSV de INGESTA 1 hacia las 12 tablas TXT_
# (paso 3.c de la consigna: "Bajar los CSV a estas tablas TXT").
# Antes vivia en loaders/load_csv.py; ahora forma parte del pipeline
# de Adquisicion como paso S12 y queda registrado en el inventario
# (DQM_INVENTARIO_SCRIPTS) y en el log (DQM_LOG_EJECUCION).
#
# ALCANCE: este loader carga UNICAMENTE Ingesta 1. La Ingesta 2 se carga
# en la Etapa 3 con su propio loader, S30_load_ingesta2_txt.py, que usa
# nombres de tabla limpios (TXT_*_NOV, TXT_SCORE, TXT_WORLD_DATA). No se
# reutiliza S12 para Ingesta 2 porque los CSV de Ingesta 2 tienen nombres
# con espacios ("customers - novedades.csv") que generarian tablas
# invalidas/incomodas en SQL.
#
# Las 12 tablas TXT_ de Ingesta 1 ya las crea S00_create_infrastructure.sql
# con su estructura definitiva (columnas, tipos, PK y FK del DER). Este
# loader detecta que esas tablas ya existen y carga los datos respetando
# sus columnas reales y por posicion (el header del CSV solo define el
# orden, no los nombres de columna -- por eso no importa que vengan en
# camelCase como categoryID).
#
# Uso (recomendado: ejecutar desde la raiz del proyecto):
#   python scripts/01_adquisicion/S12_load_csv.py --ingesta 1 --db db/northwind_dwa.db
#
# Las rutas de los CSV (data/ingesta1) se resuelven respecto de la raiz
# del proyecto (dos niveles arriba de este script), asi el loader funciona
# sin importar el directorio de trabajo desde donde se lo invoque.
# =====================================================================
import sqlite3
import csv
import os
import sys
import argparse
from datetime import datetime

parser = argparse.ArgumentParser(description='Carga los CSV de Ingesta 1 a las tablas TXT_.')
# Acepta 1 (y tolera 2 solo para devolver un mensaje claro que redirige a S30)
parser.add_argument('--ingesta', type=int, default=1, choices=[1, 2],
                    help='Solo Ingesta 1. Para Ingesta 2 use S30_load_ingesta2_txt.py')
parser.add_argument('--db', required=True)
args = parser.parse_args()

# Guarda explicita: si alguien fuerza --ingesta 2, mensaje claro y salida.
if args.ingesta != 1:
    sys.exit('S12 carga unicamente Ingesta 1. Para Ingesta 2 use: '
             'python scripts/03_actualizacion/S30_load_ingesta2_txt.py --db <db>')

DB_PATH = args.db

# La raiz del proyecto es dos niveles arriba de este script
# (.../northwind-dwa/scripts/01_adquisicion/S12_load_csv.py -> .../northwind-dwa)
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, '..', '..'))
DATA_DIR = os.path.join(PROJECT_ROOT, 'data', 'ingesta1')

conn = sqlite3.connect(DB_PATH)
cur = conn.cursor()

csv_files = [f for f in os.listdir(DATA_DIR) if f.endswith('.csv')]
total_filas = 0

for filename in csv_files:
    filepath = os.path.join(DATA_DIR, filename)
    tabla = f'"TXT_{filename.replace(".csv", "").upper()}"'

    # Detectar delimitador (, o ;)
    with open(filepath, 'r', encoding='utf-8-sig') as f:
        sample = f.read(1024)
        delimiter = ';' if sample.count(';') > sample.count(',') else ','

    with open(filepath, 'r', encoding='utf-8-sig') as f:
        reader = csv.reader(f, delimiter=delimiter)
        headers = next(reader)
        rows = list(reader)

    # Las 12 tablas TXT_ de Ingesta 1 ya existen (las crea S00). Se vacian
    # antes de recargar (la carga de Ingesta 1 es un reemplazo completo).
    cur.execute(f'PRAGMA table_info({tabla})')
    col_info = cur.fetchall()
    n_cols = len(col_info)

    if n_cols == 0:
        # No deberia pasar en Ingesta 1: si la tabla no existe, falta correr S00.
        print(f'  [AVISO] {tabla} no existe -- ejecute primero S00_create_infrastructure.sql. Se omite.')
        continue

    cur.execute(f'DELETE FROM {tabla}')

    placeholders = ','.join(['?' for _ in range(n_cols)])
    filas_cargadas = 0
    for row in rows:
        row = row[:n_cols]  # recortar si el CSV trae mas columnas que la tabla
        cur.execute(f'INSERT OR IGNORE INTO {tabla} VALUES ({placeholders})', row)
        filas_cargadas += 1

    total_filas += filas_cargadas
    print(f'  {tabla}: {filas_cargadas} filas cargadas')

cur.execute('''
    INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
    VALUES (?, ?, ?, ?, ?, ?)
''', ('S12', datetime.now().strftime('%Y-%m-%d %H:%M:%S'), datetime.now().strftime('%Y-%m-%d %H:%M:%S'),
      'EXITO', total_filas, f'Ingesta 1: {total_filas} filas totales cargadas a las tablas TXT_'))

conn.commit()
conn.close()
print(f'\nListo! {total_filas} filas cargadas en total.')
