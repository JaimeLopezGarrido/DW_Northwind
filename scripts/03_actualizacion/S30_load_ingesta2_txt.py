# =====================================================================
# S30_load_ingesta2_txt.py
# Etapa 03 - Actualizacion
#
# Baja (carga) los CSV de Ingesta 2 hacia un juego propio de tablas TXT_
# de novedades/externas, con NOMBRES LIMPIOS de tabla. Es el hermano de
# S12_load_csv.py (Etapa 1), pero especializado en Ingesta 2:
#
#   * S12 carga SOLO Ingesta 1 (--ingesta 1) a las 12 tablas TXT_ que
#     ya crea S00. La Ingesta 2 NO entra en la Etapa 1.
#   * S30 es el primer paso de la Etapa 3 y carga SOLO Ingesta 2.
#
# Por que un loader aparte y no reusar S12 con --ingesta 2:
#   Los CSV de Ingesta 2 se llaman "customers - novedades.csv",
#   "orders - novedades.csv", "world-data-2023.csv", etc. Con la logica
#   de S12 (TXT_ + nombre de archivo en mayuscula) generarian tablas con
#   espacios y guiones ("TXT_CUSTOMERS - NOVEDADES"), invalidas/incomodas
#   en SQL. S30 usa un MAPEO EXPLICITO archivo -> tabla para producir
#   nombres limpios y estables que el resto de la Etapa 3 (S31-S36) puede
#   referenciar sin comillas:
#
#     customers - novedades.csv      -> TXT_CUSTOMERS_NOV
#     orders - novedades.csv         -> TXT_ORDERS_NOV
#     order_details - novedades.csv  -> TXT_ORDER_DETAILS_NOV
#     products - novedades.csv       -> TXT_PRODUCTS_NOV
#     customers_score.csv            -> TXT_SCORE
#     world-data-2023.csv            -> TXT_WORLD_DATA
#
# Todas las tablas se crean con TODAS las columnas en TEXT (capa cruda,
# igual que la filosofia de TXT_ en Ingesta 1: primero bajar tal cual,
# tipar y validar despues). El nombre de columna se sanitiza a snake_case
# para que sea utilizable desde SQL. Se registra una huella en el LOG
# (DQM_LOG_EJECUCION, script_id 'S30').
#
# Uso (recomendado: ejecutar desde la raiz del proyecto):
#   python scripts/03_actualizacion/S30_load_ingesta2_txt.py --db db/northwind_dwa.db
#
# La ruta de los CSV (data/ingesta2) se resuelve respecto de la raiz del
# proyecto (dos niveles arriba de este script), asi el loader funciona
# sin importar el directorio de trabajo desde donde se lo invoque.
# =====================================================================
import sqlite3
import csv
import os
import re
import argparse
from datetime import datetime

# ---------------------------------------------------------------------
# Mapeo explicito: archivo CSV de Ingesta 2 -> nombre de tabla TXT_ limpio
# ---------------------------------------------------------------------
MAPEO_TABLAS = {
    'customers - novedades.csv':     'TXT_CUSTOMERS_NOV',
    'orders - novedades.csv':        'TXT_ORDERS_NOV',
    'order_details - novedades.csv': 'TXT_ORDER_DETAILS_NOV',
    'products - novedades.csv':      'TXT_PRODUCTS_NOV',
    'customers_score.csv':           'TXT_SCORE',
    'world-data-2023.csv':           'TXT_WORLD_DATA',
}


def sanitizar_columna(nombre, posicion):
    """Convierte un header de CSV en un nombre de columna SQL valido.

    - pasa a minusculas y reemplaza todo lo que no sea alfanumerico por '_'
    - colapsa '_' repetidos y recorta los de los extremos
    - si queda vacio (p. ej. headers con solo simbolos o saltos de linea,
      como pasa en world-data-2023.csv), usa 'col_<posicion>'.
    """
    limpio = nombre.strip()
    # Quebrar camelCase / PascalCase: customerID -> customer ID, shipVia -> ship Via
    limpio = re.sub(r'(?<=[a-z0-9])(?=[A-Z])', ' ', limpio)
    limpio = re.sub(r'(?<=[A-Z])(?=[A-Z][a-z])', ' ', limpio)
    limpio = limpio.lower()
    # Todo lo que no sea alfanumerico pasa a '_'
    limpio = re.sub(r'[^0-9a-z]+', '_', limpio)
    limpio = re.sub(r'_+', '_', limpio).strip('_')
    if not limpio:
        limpio = f'col_{posicion}'
    return limpio


def main():
    parser = argparse.ArgumentParser(description='Carga los CSV de Ingesta 2 a tablas TXT_ con nombres limpios.')
    parser.add_argument('--db', required=True)
    # Por defecto recrea las tablas de novedades en cada corrida, para que
    # la Etapa 3 se pueda re-ejecutar limpia. --append permite acumular en
    # vez de recrear (no se usa en el flujo normal).
    parser.add_argument('--append', action='store_true')
    args = parser.parse_args()

    # La raiz del proyecto es dos niveles arriba de este script
    # (.../northwind-dwa/scripts/03_actualizacion/S30_...py -> .../northwind-dwa)
    script_dir = os.path.dirname(os.path.abspath(__file__))
    project_root = os.path.abspath(os.path.join(script_dir, '..', '..'))
    data_dir = os.path.join(project_root, 'data', 'ingesta2')

    conn = sqlite3.connect(args.db)
    cur = conn.cursor()

    inicio = datetime.now().strftime('%Y-%m-%d %H:%M:%S')
    total_filas = 0
    resumen = []

    for filename, tabla in MAPEO_TABLAS.items():
        filepath = os.path.join(data_dir, filename)
        if not os.path.exists(filepath):
            print(f'  [AVISO] no se encontro {filename}, se omite')
            resumen.append(f'{tabla}=FALTANTE')
            continue

        # Detectar delimitador (customers_score.csv usa ';')
        with open(filepath, 'r', encoding='utf-8-sig') as f:
            sample = f.read(2048)
        delimiter = ';' if sample.count(';') > sample.count(',') else ','

        with open(filepath, 'r', encoding='utf-8-sig') as f:
            reader = csv.reader(f, delimiter=delimiter)
            headers = next(reader)
            rows = list(reader)

        # Nombres de columna sanitizados (unicos: si se repiten, se sufijan)
        columnas = []
        vistos = {}
        for i, h in enumerate(headers):
            c = sanitizar_columna(h, i)
            if c in vistos:
                vistos[c] += 1
                c = f'{c}_{vistos[c]}'
            else:
                vistos[c] = 0
            columnas.append(c)
        n_cols = len(columnas)

        # Recrear la tabla desde cero salvo que se pida --append
        if not args.append:
            cur.execute(f'DROP TABLE IF EXISTS "{tabla}"')
        column_defs = ', '.join([f'"{c}" TEXT' for c in columnas])
        cur.execute(f'CREATE TABLE IF NOT EXISTS "{tabla}" ({column_defs})')

        placeholders = ','.join(['?'] * n_cols)
        filas_cargadas = 0
        for row in rows:
            # normalizar longitud de la fila al numero de columnas
            row = (row + [None] * n_cols)[:n_cols]
            cur.execute(f'INSERT INTO "{tabla}" VALUES ({placeholders})', row)
            filas_cargadas += 1

        total_filas += filas_cargadas
        resumen.append(f'{tabla}={filas_cargadas}')
        print(f'  {tabla}: {filas_cargadas} filas cargadas (delim {delimiter!r})')

    fin = datetime.now().strftime('%Y-%m-%d %H:%M:%S')

    # Huella en el log
    cur.execute('''
        INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
        VALUES (?, ?, ?, ?, ?, ?)
    ''', ('S30', inicio, fin, 'EXITO', total_filas,
          'Ingesta 2 cargada a TXT_ (nombres limpios): ' + ', '.join(resumen)))

    conn.commit()
    conn.close()
    print(f'\nListo! Ingesta 2: {total_filas} filas cargadas en total.')


if __name__ == '__main__':
    main()
