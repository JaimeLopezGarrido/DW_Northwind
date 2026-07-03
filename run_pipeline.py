#!/usr/bin/env python3
# =====================================================================
# run_pipeline.py
# Orquestador del pipeline completo del Northwind DWA.
#
# Ejecuta TODOS los scripts del proyecto en orden, de una sola vez, sin
# tener que correrlos uno por uno en la terminal. Pensado para lanzarse
# directamente desde VS Code con el boton "Run" (o con: python run_pipeline.py).
#
# Que hace:
#   1. Borra la base anterior y la crea de cero (corrida limpia y reproducible;
#      necesario porque hay scripts que cambian la estructura, p. ej. S00/S22).
#   2. Ejecuta en orden los scripts de las 4 etapas (S00 -> S43):
#        * los .sql  -> con el modulo sqlite3 de Python (no requiere el
#          ejecutable sqlite3 instalado).
#        * los .py   -> como subproceso, con sus argumentos (--db, --ingesta).
#   3. Si un script falla, FRENA e informa cual fue y el error (no sigue con
#      una base a medio construir).
#   4. Al terminar, ABRE EL TABLERO (S44) con Streamlit. Para cerrarlo y
#      recuperar la terminal: Ctrl+C.
#
# Uso:
#   python run_pipeline.py                 -> pipeline completo + abre el tablero
#   python run_pipeline.py --no-tablero    -> solo construye la base (no abre el tablero)
#   python run_pipeline.py --no-der        -> omite S43 (sin diagramas)
#   python run_pipeline.py --no-png        -> genera DER pero sin imagenes PNG
# =====================================================================
import os
import sys
import sqlite3
import subprocess
import argparse
from datetime import datetime

# --- Rutas (todas relativas a la ubicacion de este archivo: la raiz del proyecto)
PROJECT_ROOT = os.path.dirname(os.path.abspath(__file__))
SCRIPTS_DIR = os.path.join(PROJECT_ROOT, 'scripts')
DB_PATH = os.path.join(PROJECT_ROOT, 'db', 'northwind_dwa.db')

# --- Definicion del pipeline: orden exacto y tipo de cada paso ---------
# Cada entrada: (carpeta, archivo, tipo, args_extra)
#   tipo 'sql' -> se ejecuta con sqlite3 de Python
#   tipo 'py'  -> se ejecuta como subproceso (python archivo args...)
PIPELINE = [
    # Etapa 0 - Inicializacion
    ('00_init', 'S00_create_infrastructure.sql', 'sql', []),
    ('00_init', 'S01_populate_inventory.sql',    'sql', []),
    # Etapa 1 - Adquisicion
    ('01_adquisicion', 'S10_create_txt_tables.sql',     'sql', []),
    ('01_adquisicion', 'S11_create_tmp_tables.sql',     'sql', []),
    ('01_adquisicion', 'S12_load_csv.py',               'py',  ['--ingesta', '1']),
    ('01_adquisicion', 'S13_validate_txt_format.sql',   'sql', []),
    ('01_adquisicion', 'S14_validate_pk.sql',           'sql', []),
    ('01_adquisicion', 'S15_profiling.sql',             'sql', []),
    ('01_adquisicion', 'S16_txt_to_tmp.sql',            'sql', []),
    ('01_adquisicion', 'S17_validate_referential.sql',  'sql', []),
    # Etapa 2 - Ingenieria
    ('02_ingenieria', 'S20_create_metadata.sql',   'sql', []),
    ('02_ingenieria', 'S21_populate_metadata.sql', 'sql', []),
    ('02_ingenieria', 'S22_create_dwa_model.sql',  'sql', []),
    ('02_ingenieria', 'S23_create_dwm_memory.sql', 'sql', []),
    ('02_ingenieria', 'S24_create_enrichment.sql', 'sql', []),
    ('02_ingenieria', 'S25_create_dqm_full.sql',   'sql', []),
    ('02_ingenieria', 'S26_initial_load.sql',      'sql', []),
    # Etapa 3 - Actualizacion (Ingesta 2)
    ('03_actualizacion', 'S30_load_ingesta2_txt.py',   'py',  []),
    ('03_actualizacion', 'S31_validate_ingesta2.sql',  'sql', []),
    ('03_actualizacion', 'S32_update_dwa.sql',         'sql', []),
    ('03_actualizacion', 'S33_update_memory.sql',      'sql', []),
    ('03_actualizacion', 'S34_update_enrichment.sql',  'sql', []),
    ('03_actualizacion', 'S35_add_world_data.sql',     'sql', []),
    ('03_actualizacion', 'S36_add_customer_score.sql', 'sql', []),
    # Etapa 4 - Publicacion (los DP + los DER; el tablero S44 se lanza aparte)
    ('04_publicacion', 'S40_create_dp_ventas.sql',    'sql', []),
    ('04_publicacion', 'S41_create_dp_clientes.sql',  'sql', []),
    ('04_publicacion', 'S42_create_dp_productos.sql', 'sql', []),
    ('04_publicacion', 'S43_generate_der.py',         'py',  []),  # args de DER se agregan abajo
]


def log(msg, simbolo='  '):
    print(f"{simbolo} {msg}", flush=True)


def ejecutar_sql(ruta):
    """Ejecuta un archivo .sql con el modulo sqlite3 de Python."""
    with open(ruta, 'r', encoding='utf-8') as f:
        script = f.read()
    con = sqlite3.connect(DB_PATH)
    try:
        con.executescript(script)
        con.commit()
    finally:
        con.close()


def ejecutar_py(ruta, args_extra):
    """Ejecuta un script .py como subproceso, con --db y sus argumentos."""
    cmd = [sys.executable, ruta, '--db', DB_PATH] + args_extra
    # cwd = raiz del proyecto, para que las rutas relativas de los scripts funcionen
    res = subprocess.run(cmd, cwd=PROJECT_ROOT)
    if res.returncode != 0:
        raise RuntimeError(f"el subproceso termino con codigo {res.returncode}")


def registrar_tablero():
    """Registra en DQM_LOG_EJECUCION que el tablero S44 quedo publicado.

    El S44 es una app interactiva (streamlit run), no un script batch, por eso
    no se auto-registra como los demas. Aca dejamos UNA sola huella de que la
    fase de tablero quedo lista, evitando reentradas duplicadas si el pipeline
    se corre mas de una vez sobre la misma base.
    """
    ahora = datetime.now().strftime('%Y-%m-%d %H:%M:%S')
    try:
        with sqlite3.connect(DB_PATH) as con:
            con.execute("DELETE FROM DQM_LOG_EJECUCION WHERE script_id = 'S44'")
            con.execute(
                "INSERT INTO DQM_LOG_EJECUCION "
                "(script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje) "
                "VALUES (?, ?, ?, 'EXITO', 0, ?)",
                ('S44', ahora, ahora,
                 'Tablero de explotacion (Streamlit) publicado: ventas, clientes, '
                 'productos y calidad del dato (DP0x + DQM).'))
            con.commit()
    except Exception as exc:
        # No frenamos el pipeline por un fallo de registro del tablero
        print(f"  (aviso) no se pudo registrar S44 en el log: {exc}")


def main():
    parser = argparse.ArgumentParser(description="Orquestador del pipeline Northwind DWA.")
    parser.add_argument('--no-tablero', action='store_true', help="Solo construye la base; no abre el tablero Streamlit.")
    parser.add_argument('--no-der', action='store_true', help="Omite S43 (no genera diagramas DER).")
    parser.add_argument('--no-png', action='store_true', help="Genera los DER pero sin imagenes PNG.")
    args = parser.parse_args()

    inicio = datetime.now()
    print("=" * 64)
    print("  PIPELINE NORTHWIND DWA  -  corrida completa")
    print("=" * 64)

    # 1) Base limpia: borrar la anterior y asegurar la carpeta db/
    os.makedirs(os.path.dirname(DB_PATH), exist_ok=True)
    if os.path.exists(DB_PATH):
        os.remove(DB_PATH)
        log("Base anterior eliminada (corrida desde cero).", "::")
    else:
        log("No habia base previa; se crea nueva.", "::")

    # 2) Ejecutar cada paso en orden
    total = len(PIPELINE)
    for i, (carpeta, archivo, tipo, args_extra) in enumerate(PIPELINE, start=1):
        # Omitir S43 si se pidio --no-der
        if args.no_der and archivo.startswith('S43'):
            log(f"[{i:02}/{total}] {archivo}  -> OMITIDO (--no-der)", "--")
            continue

        ruta = os.path.join(SCRIPTS_DIR, carpeta, archivo)
        if not os.path.exists(ruta):
            print(f"\n[ERROR] No se encuentra el script: {ruta}")
            sys.exit(1)

        # Para S43, pasar --no-png si corresponde
        extra = list(args_extra)
        if archivo.startswith('S43') and args.no_png:
            extra.append('--no-png')

        etiqueta = f"[{i:02}/{total}] {archivo}"
        try:
            if tipo == 'sql':
                ejecutar_sql(ruta)
            else:
                ejecutar_py(ruta, extra)
            log(f"{etiqueta}  OK", "OK")
        except Exception as e:
            print(f"\n[ERROR] Fallo en {archivo}:\n  {e}")
            print("\nEl pipeline se detuvo. Revisa el script indicado y volve a correr.")
            sys.exit(1)

    # 3) Cierre
    dur = (datetime.now() - inicio).total_seconds()
    print("=" * 64)
    print(f"  PIPELINE COMPLETO OK  ({dur:.1f} s)")
    print(f"  Base generada en: {DB_PATH}")
    print("=" * 64)

    # Registrar en el log que el tablero S44 queda publicado (en ambos modos)
    registrar_tablero()

    tablero = os.path.join(SCRIPTS_DIR, '04_publicacion', 'S44_streamlit_app.py')
    if args.no_tablero:
        print("\nBase lista. Para abrir el tablero cuando quieras:")
        print(f"  streamlit run {os.path.relpath(tablero, PROJECT_ROOT)}")
        return

    # Abrir el tablero con Streamlit. Queda corriendo hasta que se cierra con Ctrl+C.
    print("\nAbriendo el tablero (Streamlit)...")
    print("Cuando quieras cerrarlo y recuperar la terminal: Ctrl+C\n")
    try:
        subprocess.run(
            [sys.executable, '-m', 'streamlit', 'run', tablero,
             '--server.headless=false',
             '--browser.gatherUsageStats=false'],
            cwd=PROJECT_ROOT,
        )
    except KeyboardInterrupt:
        print("\nTablero cerrado. Terminal disponible.")
    except FileNotFoundError:
        print("[AVISO] No se encontro Streamlit. Instalalo con: pip install streamlit plotly pandas")
        print(f"Luego abri el tablero con: streamlit run {os.path.relpath(tablero, PROJECT_ROOT)}")


if __name__ == '__main__':
    main()
