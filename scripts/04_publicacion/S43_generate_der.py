# =====================================================================
# S43_generate_der.py
# Etapa 04 - Publicacion (documentacion)
#
# Genera automaticamente los diagramas Entidad-Relacion (DER) del DWA
# LEYENDO EL ESQUEMA VIVO de la base (sqlite_master + PRAGMA), de modo
# que el diagrama SIEMPRE coincide con lo que crearon los scripts.
#
# Estetica: cada diagrama lleva una paleta de colores propia (azul para
# el modelo relacional, verde para el dimensional) aplicada a las tablas
# y a los conectores, y una LEYENDA de referencias embebida (PK/FK
# y la notacion pie de gallo) para facilitar la interpretacion.
#
# Produce, en la carpeta de salida (default: <proyecto>/docs):
#   * mermaid/DER_relacional_TMP.mermaid  + png/DER_relacional_TMP.png   -> capa TMP_
#   * mermaid/DER_dimensional_DWA.mermaid + png/DER_dimensional_DWA.png   -> capa DWA_ (estrella)
#   * mermaid/DER_publicacion_DP.mermaid  + png/DER_publicacion_DP.png    -> productos de datos
#   * mermaid/DER_calidad_DQM.mermaid     + png/DER_calidad_DQM.png       -> calidad (DQM)
#   * DER_Northwind_DWA.md                 -> documento combinado + Referencias (suelto en docs/)
#   * linaje/LINAJE_DP01_VENTAS.svg   + DP02 + DP03  -> linaje de datos de cada producto
#                                          (producto al centro, tablas fuente con sus columnas)
#
# El PNG se renderiza con el servicio publico https://mermaid.ink (no
# requiere Node ni Chromium). Si no hay internet, deja los .mermaid/.md
# y avisa. Para desactivar el PNG usar --no-png.
#
# Uso (desde la raiz del proyecto):
#   python scripts/04_publicacion/S43_generate_der.py --db db/northwind_dwa.db
#   (opcional)  --out docs      carpeta de salida
#   (opcional)  --no-png       no generar las imagenes PNG
# =====================================================================
import sqlite3
import os
import argparse
import base64
import json
import zlib
import urllib.request
from datetime import datetime

parser = argparse.ArgumentParser(description="Genera los DER (Mermaid + PNG) del DWA desde el esquema vivo.")
parser.add_argument('--db', required=True)
parser.add_argument('--out', default=None, help="Carpeta de salida (default: <proyecto>/docs)")
parser.add_argument('--no-png', action='store_true', help="No generar las imagenes PNG")
args = parser.parse_args()

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, '..', '..'))
OUT_DIR = args.out if args.out else os.path.join(PROJECT_ROOT, 'docs')
# Subcarpetas para ordenar: los .mermaid en mermaid/, los .png en png/,
# los SVG de linaje de datos en linaje/.
# El documento combinado .md queda suelto en la raiz de docs/.
MMD_DIR = os.path.join(OUT_DIR, 'mermaid')
PNG_DIR = os.path.join(OUT_DIR, 'png')
LIN_DIR = os.path.join(OUT_DIR, 'linaje')
os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(MMD_DIR, exist_ok=True)
os.makedirs(PNG_DIR, exist_ok=True)
os.makedirs(LIN_DIR, exist_ok=True)

conn = sqlite3.connect(args.db)
cur = conn.cursor()

# Paletas (fill = relleno, border = borde, text = texto, line = conectores,
# odd/even = filas de atributos alternadas)
PALETA_AZUL = {"fill": "#CFE0F7", "border": "#1F4E79", "text": "#13243B",
               "line": "#2E5E9E", "odd": "#EEF4FC", "even": "#FFFFFF"}
PALETA_VERDE = {"fill": "#CDEBDD", "border": "#1E6B52", "text": "#0F3528",
                "line": "#2E8B6F", "odd": "#EDF7F1", "even": "#FFFFFF"}
# Ambar -> productos de datos (capa de publicacion DP0x). Gris pizarra -> DQM (calidad).
PALETA_AMBAR = {"fill": "#FBE3C0", "border": "#B45309", "text": "#4A2D08",
                "line": "#C2740E", "odd": "#FDF3E3", "even": "#FFFFFF"}
PALETA_GRIS = {"fill": "#E2E8F0", "border": "#475569", "text": "#1E293B",
               "line": "#64748B", "odd": "#F1F5F9", "even": "#FFFFFF"}


def init_directive(p):
    # 'background' fuerza el lienzo en blanco; el resto define la paleta de
    # tablas (cabecera, borde, texto, filas) y el color de los conectores.
    tv = {"primaryColor": p["fill"], "primaryBorderColor": p["border"],
          "primaryTextColor": p["text"], "lineColor": p["line"],
          "attributeBackgroundColorOdd": p["odd"],
          "attributeBackgroundColorEven": p["even"],
          "background": "#FFFFFF", "fontSize": "14px"}
    return "%%{init: " + json.dumps({"theme": "base", "themeVariables": tv}) + "}%%"


def listar_tablas(prefijo):
    return [r[0] for r in cur.execute(
        "SELECT name FROM sqlite_master WHERE type='table' AND name LIKE ? ORDER BY name",
        (prefijo + '%',))]


def bloque_leyenda():
    """Devuelve una entidad 'REFERENCIAS' que actua como leyenda del diagrama.
    Mermaid no permite cajas de leyenda flotantes; el patron estandar es una
    entidad extra. Explica PK/FK y los simbolos de los extremos de las relaciones."""
    return [
        '    REFERENCIAS {',
        '        clave PK "identifica la fila"',
        '        clave FK "apunta a otra tabla"',
        '        simbolo lado_uno "doble raya = UNO"',
        '        simbolo lado_muchos "pata de gallo = MUCHOS"',
        '    }',
    ]


def construir_erdiagram(tablas, titulo_comentario, paleta, rel_extra=None, titulo_visible=None):
    """Arma el texto Mermaid erDiagram (con paleta + leyenda) derivando
    columnas/PK de table_info y relaciones de foreign_key_list."""
    if not tablas:
        return None
    lineas = [
              init_directive(paleta),
              f"%% {titulo_comentario}",
              f"%% Generado automaticamente por S43_generate_der.py el "
              f"{datetime.now().strftime('%Y-%m-%d %H:%M')} a partir del esquema vivo.",
              "erDiagram"]
    relaciones = []
    tablas_set = set(tablas)
    for t in tablas:
        cols = cur.execute(f'PRAGMA table_info("{t}")').fetchall()
        fks = cur.execute(f'PRAGMA foreign_key_list("{t}")').fetchall()
        fk_cols = {fk[3]: (fk[2], fk[4]) for fk in fks}
        lineas.append(f"    {t} {{")
        for c in cols:
            nombre, tipo, pk = c[1], (c[2] or 'TEXT'), c[5]
            claves = []
            if pk and pk > 0:
                claves.append("PK")
            if nombre in fk_cols:
                claves.append("FK")
            marca = (" " + ",".join(claves)) if claves else ""
            tipo = tipo.split('(')[0].upper() or 'TEXT'
            lineas.append(f"        {tipo} {nombre}{marca}")
        lineas.append("    }")
        for from_col, (ref_tabla, _to) in fk_cols.items():
            if ref_tabla in tablas_set:
                relaciones.append(f'    {ref_tabla} ||--o{{ {t} : "{from_col}"')
    # Relaciones logicas adicionales (no declaradas como FK fisica en la base).
    # Ej.: en el modelo estrella, DWA_DIM_CLIENTE se vincula a DWA_DIM_GEOGRAFIA
    # por el nombre de pais (cliente_pais = pais), sin FK fisica.
    for uno, muchos, etiqueta in (rel_extra or []):
        if uno in tablas_set and muchos in tablas_set:
            relaciones.append(f'    {uno} ||--o{{ {muchos} : "{etiqueta}"')
    lineas.append("")
    for rel in sorted(set(relaciones)):
        lineas.append(rel)
    return "\n".join(lineas) + "\n"


def construir_erdiagram_logico(tablas, titulo_comentario, paleta,
                               pk_map=None, fk_map=None, rel_specs=None, titulo_visible=None):
    """Como construir_erdiagram pero para capas SIN PK/FK fisicas (p. ej. los
    productos de datos DP0x, creados con CREATE TABLE AS SELECT). Las columnas
    se leen del esquema vivo (table_info); la PK y las relaciones se declaran
    de forma LOGICA via pk_map / fk_map / rel_specs."""
    pk_map = pk_map or {}
    fk_map = fk_map or {}
    rel_specs = rel_specs or []
    presentes = [t for t in tablas if cur.execute(
        "SELECT 1 FROM sqlite_master WHERE type='table' AND name=?", (t,)).fetchone()]
    if not presentes:
        return None
    lineas = [
              init_directive(paleta),
              f"%% {titulo_comentario}",
              f"%% Generado automaticamente por S43_generate_der.py el "
              f"{datetime.now().strftime('%Y-%m-%d %H:%M')} (claves y relaciones logicas).",
              "erDiagram"]
    for t in presentes:
        cols = cur.execute(f'PRAGMA table_info("{t}")').fetchall()
        pks = pk_map.get(t, set())
        fks = fk_map.get(t, {})
        lineas.append(f"    {t} {{")
        for c in cols:
            nombre, tipo = c[1], (c[2] or 'TEXT')
            claves = []
            if (c[5] and c[5] > 0) or nombre in pks:
                claves.append("PK")
            if nombre in fks:
                claves.append("FK")
            marca = (" " + ",".join(claves)) if claves else ""
            tipo = tipo.split('(')[0].upper() or 'TEXT'
            lineas.append(f"        {tipo} {nombre}{marca}")
        lineas.append("    }")
    lineas.append("")
    presentes_set = set(presentes)
    for uno, muchos, etiqueta in rel_specs:
        if uno in presentes_set and muchos in presentes_set:
            lineas.append(f'    {uno} ||--o{{ {muchos} : "{etiqueta}"')
    return "\n".join(lineas) + "\n"


def render_png(codigo_mermaid, out_path):
    """Renderiza a PNG sin instalar Node/Chromium. Intenta primero Kroki
    (POST de texto plano, sin encoding -> muy robusto) y, si falla, cae a
    mermaid.ink (pako). Devuelve True/False sin cortar el script."""
    # 1) mermaid.ink (pako) con fondo blanco explicito (bgColor)
    try:
        payload = json.dumps({"code": codigo_mermaid, "mermaid": {"theme": "base"}}).encode("utf-8")
        encoded = base64.urlsafe_b64encode(zlib.compress(payload, 9)).decode("ascii").rstrip("=")
        url = "https://mermaid.ink/img/pako:" + encoded + "?type=png&bgColor=FFFFFF"
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (S43_generate_der)"})
        with urllib.request.urlopen(req, timeout=60) as resp:
            data = resp.read()
        with open(out_path, "wb") as f:
            f.write(data)
        return True
    except Exception as e_ink:
        # 2) Respaldo: Kroki (POST de texto plano)
        try:
            req = urllib.request.Request(
                "https://kroki.io/mermaid/png",
                data=codigo_mermaid.encode("utf-8"),
                headers={"Content-Type": "text/plain", "User-Agent": "Mozilla/5.0 (S43_generate_der)"})
            with urllib.request.urlopen(req, timeout=60) as resp:
                data = resp.read()
            with open(out_path, "wb") as f:
                f.write(data)
            return True
        except Exception as e_kroki:
            print(f"  AVISO: no se pudo generar {os.path.basename(out_path)} "
                  f"(mermaid.ink: {e_ink}; kroki: {e_kroki})")
            return False


tablas_rel = listar_tablas('TMP_') or listar_tablas('TXT_')
tablas_dwa = listar_tablas('DWA_')
der_rel = construir_erdiagram(tablas_rel, "DER - Modelo relacional (capa TMP_ validada, Etapa 1)", PALETA_AZUL,
                              titulo_visible="DER 1 - Modelo relacional (capa TMP - Adquisicion)")
der_dwa = construir_erdiagram(tablas_dwa, "DER - Modelo dimensional estrella (capa DWA_, Etapa 2)", PALETA_VERDE,
                              rel_extra=[("DWA_DIM_GEOGRAFIA", "DWA_DIM_CLIENTE", "pais")],
                              titulo_visible="DER 2 - Modelo dimensional estrella (capa DWA - Ingenieria)")

# --- Capa de publicacion: productos de datos DP0x (Ventas / Clientes / Productos) ---
# Los DP se crean con CREATE TABLE AS SELECT: no tienen PK/FK fisicas. Las
# declaramos de forma logica para mostrar el caso de negocio (Ventas al centro,
# Clientes y Productos como dimensiones).
tablas_pub = ["DP01_VENTAS", "DP02_CLIENTES", "DP03_PRODUCTOS"]
pk_pub = {"DP01_VENTAS": {"venta_sk"}, "DP02_CLIENTES": {"customer_id"},
          "DP03_PRODUCTOS": {"product_id"}}
fk_pub = {"DP01_VENTAS": {"customer_id": "DP02_CLIENTES", "product_id": "DP03_PRODUCTOS"}}
rel_pub = [("DP02_CLIENTES", "DP01_VENTAS", "customer_id"),
           ("DP03_PRODUCTOS", "DP01_VENTAS", "product_id")]
der_pub = construir_erdiagram_logico(
    tablas_pub,
    "DER - Productos de datos: Ventas, Clientes y Productos (capa de publicacion, Etapa 4)",
    PALETA_AMBAR, pk_pub, fk_pub, rel_pub,
    titulo_visible="DER 3 - Productos de datos (capa de Publicacion)")

# --- Calidad del dato (DQM): inventario de scripts como hub de trazabilidad ---
tablas_dqm = ["DQM_INVENTARIO_SCRIPTS", "DQM_LOG_EJECUCION", "DQM_ALERTA",
              "DQM_DWA_CARGA", "DQM_CONTROL_CAMPO", "DQM_PERFILADO"]
fk_dqm = {"DQM_LOG_EJECUCION": {"script_id": "DQM_INVENTARIO_SCRIPTS"},
          "DQM_ALERTA": {"script_id": "DQM_INVENTARIO_SCRIPTS"}}
rel_dqm = [("DQM_INVENTARIO_SCRIPTS", "DQM_LOG_EJECUCION", "script_id"),
           ("DQM_INVENTARIO_SCRIPTS", "DQM_ALERTA", "script_id")]
der_dqm = construir_erdiagram_logico(
    tablas_dqm,
    "DER - Calidad del dato y trazabilidad (DQM, Etapa 4)",
    PALETA_GRIS, {}, fk_dqm, rel_dqm,
    titulo_visible="DER 4 - Calidad del dato y trazabilidad (DQM)")

generados = []
png_ok = 0


def emitir(codigo, base, n_entidades, etiqueta):
    global png_ok
    if not codigo:
        print(f"  AVISO: no se encontraron tablas para el modelo {etiqueta}.")
        return
    p_mmd = os.path.join(MMD_DIR, base + '.mermaid')
    with open(p_mmd, 'w', encoding='utf-8') as f:
        f.write(codigo)
    generados.append(p_mmd)
    print(f"  OK  {p_mmd}  ({n_entidades} entidades)")
    if not args.no_png:
        p_png = os.path.join(PNG_DIR, base + '.png')
        if render_png(codigo, p_png):
            generados.append(p_png)
            png_ok += 1
            print(f"  OK  {p_png}")


emitir(der_rel, 'DER_relacional_TMP', len(tablas_rel), "relacional")
emitir(der_dwa, 'DER_dimensional_DWA', len(tablas_dwa), "dimensional")
emitir(der_pub, 'DER_publicacion_DP', len(tablas_pub), "publicacion (DP0x)")
emitir(der_dqm, 'DER_calidad_DQM', len(tablas_dqm), "calidad (DQM)")

# =====================================================================
# DIAGRAMAS DE LINAJE DE DATOS de los productos (DP01/02/03)
# ---------------------------------------------------------------------
# A diferencia de los DER (que muestran ESTRUCTURA via Mermaid), estos
# muestran LINAJE: de que tablas del DWA toma columnas cada producto.
# Se generan como SVG escrito a mano (posiciones controladas: producto al
# centro, tablas fuente alrededor con las columnas que aportan). El SVG es
# la imagen final -> NO depende de mermaid.ink ni de internet.
# El linaje sale de los SELECT de S40/S41/S42 (verificado en la base).
# =====================================================================

# Cada DP define: subtitulo y lista de fuentes. Cada fuente: (tabla, color, columnas-que-aporta).
# color: 'fact' (verde), 'dim' (azul), 'mem' (coral).
LINAJES = {
    "DP01_VENTAS": {
        "subtitulo": "tabla ancha · 1 fila por linea de venta",
        "fuentes": [
            ("DWA_FACT_VENTAS",  "fact", "venta_sk, order_id, unidades, precio_unitario, descuento, monto_bruto, monto_neto"),
            ("DWA_DIM_TIEMPO",   "dim",  "anio, trimestre, mes, nombre_mes"),
            ("DWA_DIM_PRODUCTO", "dim",  "product_id, product_name, category_name"),
            ("DWA_DIM_CLIENTE",  "dim",  "customer_id, cliente, cliente_ciudad, cliente_pais, cliente_segmento"),
            ("DWA_DIM_EMPLEADO", "dim",  "empleado_nombre"),
            ("DWA_DIM_SHIPPER",  "dim",  "transportista"),
            ("DWA_DIM_ORDEN",    "dim",  "order_date, ship_country, dias_entrega"),
        ],
    },
    "DP02_CLIENTES": {
        "subtitulo": "1 fila por cliente vigente · metricas de compra",
        "fuentes": [
            ("DWA_DIM_CLIENTE",   "dim",  "customer_id, cliente, contacto, ciudad, cliente_pais, score, segmento, pais_pib"),
            ("DWA_DIM_GEOGRAFIA", "dim",  "pais_capital, pais_poblacion"),
            ("DWA_FACT_VENTAS",   "fact", "cant_ordenes, total_unidades, total_comprado, ticket_promedio_linea"),
            ("DWA_DIM_ORDEN",     "dim",  "dias_entrega_promedio, primera_compra, ultima_compra"),
        ],
    },
    "DP03_PRODUCTOS": {
        "subtitulo": "1 fila por producto · rendimiento y precio",
        "fuentes": [
            ("DWA_DIM_PRODUCTO",  "dim",  "product_id, product_name, category_name, discontinued, precio_actual"),
            ("DWA_FACT_VENTAS",   "fact", "cant_ventas, total_unidades, ingresos, descuento_promedio, ventas_a_precio_nuevo"),
            ("DWM_PRODUCTO_HIST", "mem",  "precio_anterior, pct_cambio_precio"),
        ],
        "derivados": "ranking_ingresos (calculado en el DP, ordenando por ingresos)",
    },
}

# Paleta de los SVG de linaje (coherente con los DER: verde hechos, azul dim, coral memoria, ambar producto)
COL_LINAJE = {
    "fact": {"fill": "#CDEBDD", "border": "#1E6B52", "text": "#0F3528"},
    "dim":  {"fill": "#CFE0F7", "border": "#1F4E79", "text": "#13243B"},
    "mem":  {"fill": "#F5D9CC", "border": "#9E4423", "text": "#4A1B0C"},
}
COL_PROD = {"fill": "#FBE3C0", "border": "#B45309", "text": "#4A2D08"}
COL_LINE = "#7A7A75"


def _esc(s):
    return (s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;"))


def _wrap(texto, max_chars=38):
    """Parte un texto largo de columnas en varias lineas para que entre en la caja."""
    palabras = texto.split(", ")
    lineas, actual = [], ""
    for p in palabras:
        cand = (actual + ", " + p) if actual else p
        if len(cand) > max_chars and actual:
            lineas.append(actual)
            actual = p
        else:
            actual = cand
    if actual:
        lineas.append(actual)
    return lineas


def generar_svg_linaje(nombre_dp, spec):
    """Genera un SVG (texto) con el producto al centro y sus tablas fuente
    alrededor, cada una listando las columnas que aporta. Layout controlado."""
    fuentes = spec["fuentes"]
    n = len(fuentes)
    # Layout: columna izquierda y derecha de cajas fuente, producto al centro.
    # Alto de cada caja fuente depende de cuantas lineas de columnas tenga.
    izq = fuentes[: (n + 1) // 2]
    der = fuentes[(n + 1) // 2:]
    box_w = 225
    gap_y = 16
    pad = 10
    line_h = 15
    cx_left, cx_right = 18, 422
    top = 70

    def alto_caja(cols):
        return 30 + len(_wrap(cols)) * line_h + pad

    svg = []
    # Calcular alto total necesario
    def alto_columna(col):
        h = top
        for _, _, cols in col:
            h += alto_caja(cols) + gap_y
        return h
    alto_total = max(alto_columna(izq), alto_columna(der), 360) + 90
    cx_prod = 265
    W = 680

    svg.append(f'<svg width="100%" viewBox="0 0 {W} {alto_total}" role="img" xmlns="http://www.w3.org/2000/svg">')
    svg.append(f'<title>Linaje de datos de {nombre_dp}</title>')
    svg.append(f'<desc>Tablas del DWA que aportan columnas a {nombre_dp}, con el detalle de cada aporte.</desc>')
    svg.append('<defs><marker id="arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">'
               '<path d="M2 1L8 5L2 9" fill="none" stroke="context-stroke" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/></marker></defs>')
    # Titulo
    svg.append(f'<text x="30" y="34" font-family="sans-serif" font-size="17" font-weight="600" fill="{COL_PROD["text"]}">Linaje de datos: {nombre_dp}</text>')
    svg.append(f'<text x="30" y="54" font-family="sans-serif" font-size="12" fill="#5F5E5A">De que tablas del DWA toma columnas este producto</text>')

    prod_h = 70
    prod_y = alto_total / 2 - prod_h / 2 + 10

    # Funcion para dibujar una caja fuente y su flecha al producto
    def dibujar_caja(tabla, tipo, cols, x, y):
        col = COL_LINAJE[tipo]
        cols_lineas = _wrap(cols)
        h = alto_caja(cols)
        partes = []
        partes.append(f'<rect x="{x}" y="{y}" width="{box_w}" height="{h}" rx="7" fill="{col["fill"]}" stroke="{col["border"]}" stroke-width="0.8"/>')
        partes.append(f'<text x="{x+12}" y="{y+21}" font-family="sans-serif" font-size="13" font-weight="600" fill="{col["text"]}">{_esc(tabla)}</text>')
        yy = y + 38
        for ln in cols_lineas:
            partes.append(f'<text x="{x+12}" y="{yy}" font-family="sans-serif" font-size="11" fill="{col["text"]}">{_esc(ln)}</text>')
            yy += line_h
        return "".join(partes), h

    # Dibujar columna izquierda
    cuerpos = []
    flechas = []
    y = top
    for tabla, tipo, cols in izq:
        cuerpo, h = dibujar_caja(tabla, tipo, cols, cx_left, y)
        cuerpos.append(cuerpo)
        col = COL_LINAJE[tipo]
        y_mid = y + h / 2
        flechas.append(f'<line x1="{cx_left+box_w}" y1="{y_mid}" x2="{cx_prod-4}" y2="{prod_y+prod_h/2}" stroke="{col["border"]}" stroke-width="0.7" opacity="0.8" marker-end="url(#arrow)"/>')
        y += h + gap_y
    # Dibujar columna derecha
    y = top
    for tabla, tipo, cols in der:
        cuerpo, h = dibujar_caja(tabla, tipo, cols, cx_right, y)
        cuerpos.append(cuerpo)
        col = COL_LINAJE[tipo]
        y_mid = y + h / 2
        flechas.append(f'<line x1="{cx_right}" y1="{y_mid}" x2="{cx_prod+150+4}" y2="{prod_y+prod_h/2}" stroke="{col["border"]}" stroke-width="0.7" opacity="0.8" marker-end="url(#arrow)"/>')
        y += h + gap_y

    # Flechas primero (van detras de las cajas)
    svg.extend(flechas)
    svg.extend(cuerpos)

    # Caja del producto (al centro)
    prod_w = 150
    px = cx_prod
    svg.append(f'<rect x="{px}" y="{prod_y}" width="{prod_w}" height="{prod_h}" rx="9" fill="{COL_PROD["fill"]}" stroke="{COL_PROD["border"]}" stroke-width="1.6"/>')
    svg.append(f'<text x="{px+prod_w/2}" y="{prod_y+prod_h/2+5}" font-family="sans-serif" font-size="14" font-weight="700" fill="{COL_PROD["text"]}" text-anchor="middle">{_esc(nombre_dp)}</text>')
    sublineas = _wrap(spec["subtitulo"], 30)
    yy = prod_y + prod_h + 16
    for ln in sublineas:
        svg.append(f'<text x="{px+prod_w/2}" y="{yy}" font-family="sans-serif" font-size="10.5" fill="#5F5E5A" text-anchor="middle">{_esc(ln)}</text>')
        yy += 13
    # Campos derivados dentro del propio DP (no vienen de una tabla fuente)
    if spec.get("derivados"):
        yy += 4
        for ln in _wrap("+ derivado: " + spec["derivados"], 40):
            svg.append(f'<text x="{px+prod_w/2}" y="{yy}" font-family="sans-serif" font-size="10" fill="{COL_PROD["border"]}" text-anchor="middle" font-style="italic">{_esc(ln)}</text>')
            yy += 12

    # Leyenda al pie
    ly = alto_total - 36
    svg.append(f'<rect x="30" y="{ly}" width="13" height="13" rx="3" fill="{COL_LINAJE["fact"]["fill"]}" stroke="{COL_LINAJE["fact"]["border"]}" stroke-width="0.6"/>')
    svg.append(f'<text x="48" y="{ly+11}" font-family="sans-serif" font-size="11" fill="#5F5E5A">hechos</text>')
    svg.append(f'<rect x="110" y="{ly}" width="13" height="13" rx="3" fill="{COL_LINAJE["dim"]["fill"]}" stroke="{COL_LINAJE["dim"]["border"]}" stroke-width="0.6"/>')
    svg.append(f'<text x="128" y="{ly+11}" font-family="sans-serif" font-size="11" fill="#5F5E5A">dimensiones</text>')
    svg.append(f'<rect x="218" y="{ly}" width="13" height="13" rx="3" fill="{COL_LINAJE["mem"]["fill"]}" stroke="{COL_LINAJE["mem"]["border"]}" stroke-width="0.6"/>')
    svg.append(f'<text x="236" y="{ly+11}" font-family="sans-serif" font-size="11" fill="#5F5E5A">memoria</text>')
    svg.append(f'<rect x="300" y="{ly}" width="13" height="13" rx="3" fill="{COL_PROD["fill"]}" stroke="{COL_PROD["border"]}" stroke-width="0.6"/>')
    svg.append(f'<text x="318" y="{ly+11}" font-family="sans-serif" font-size="11" fill="#5F5E5A">producto de datos</text>')

    svg.append('</svg>')
    return "\n".join(svg)


for nombre_dp, spec in LINAJES.items():
    svg_code = generar_svg_linaje(nombre_dp, spec)
    p_svg = os.path.join(LIN_DIR, f'LINAJE_{nombre_dp}.svg')
    with open(p_svg, 'w', encoding='utf-8') as f:
        f.write(svg_code)
    generados.append(p_svg)
    print(f"  OK  {p_svg}  ({len(spec['fuentes'])} fuentes)")


# --- Documento combinado .md (con seccion de Referencias) ---
referencias = [
    "## Referencias (como leer el diagrama)",
    "",
    "| Marca | Significado |",
    "|-------|-------------|",
    "| **PK** | Clave primaria (identifica la fila) |",
    "| **FK** | Clave foranea (apunta a la PK de otra tabla) |",
    "| **`||--o{`** | Relacion uno-a-muchos (pie de gallo): `||` = lado 'uno', `o{` = lado 'muchos' |",
    "",
    "**Prefijos de capa:** `TMP_` = modelo relacional validado · `DWA_DIM_` = dimensiones · "
    "`DWA_FACT_` = tabla de hechos (centro del modelo estrella).",
    "**Colores:** relacional = azul · dimensional = verde · productos de datos (publicacion) = ambar · "
    "calidad DQM = gris. En la capa de publicacion las claves y relaciones son LOGICAS "
    "(los DP no tienen PK/FK fisicas).",
    "",
]
md = ["# Diagramas Entidad-Relacion - Northwind DWA", "",
      "> Generado automaticamente por `S43_generate_der.py` a partir del esquema vivo de la base "
      "(`sqlite_master` + `PRAGMA`). Siempre coincide con lo que crean los scripts.",
      "> Vista rapida: abrir este `.md` y previsualizarlo (Ctrl+Shift+V). Tambien se generan PNG en esta carpeta.",
      ""]
md += referencias
if der_rel:
    md += ["## 1) Modelo relacional - capa TMP_ (Adquisicion)", "", "```mermaid", der_rel.strip(), "```", ""]
if der_dwa:
    md += ["## 2) Modelo dimensional estrella - capa DWA_ (Ingenieria)", "", "```mermaid", der_dwa.strip(), "```", ""]
if der_pub:
    md += ["## 3) Productos de datos - capa de publicacion (Ventas / Clientes / Productos)", "",
           "> Tablas anchas (CREATE TABLE AS SELECT) sin PK/FK fisicas; las claves y relaciones "
           "se muestran de forma LOGICA. Ventas es el centro; Clientes y Productos actuan como dimensiones.",
           "", "```mermaid", der_pub.strip(), "```", ""]
if der_dqm:
    md += ["## 4) Calidad del dato - DQM (gobierno y trazabilidad)", "",
           "> El inventario de scripts es el hub: cada script genera logs y alertas (relacion por `script_id`). "
           "Carga, Control y Perfilado registran la calidad por `ingesta` y `tabla`.",
           "", "```mermaid", der_dqm.strip(), "```", ""]
md += ["## 5) Linaje de datos de los productos (DP01 / DP02 / DP03)", "",
       "> A diferencia de los DER (que muestran *estructura*), estos diagramas muestran *linaje*: "
       "de que tablas del DWA toma columnas cada producto de datos. El producto queda al centro y las "
       "tablas fuente alrededor, cada una con las columnas que aporta. Se generan como SVG en `linaje/` "
       "(imagen vectorial lista, no dependen de servicios externos).",
       "",
       "![Linaje DP01_VENTAS](linaje/LINAJE_DP01_VENTAS.svg)", "",
       "![Linaje DP02_CLIENTES](linaje/LINAJE_DP02_CLIENTES.svg)", "",
       "![Linaje DP03_PRODUCTOS](linaje/LINAJE_DP03_PRODUCTOS.svg)", ""]
p_md = os.path.join(OUT_DIR, 'DER_Northwind_DWA.md')
with open(p_md, 'w', encoding='utf-8') as f:
    f.write("\n".join(md))
generados.append(p_md)
print(f"  OK  {p_md}")

# --- Huella en el DQM ---
cur.execute('''
    INSERT INTO DQM_LOG_EJECUCION (script_id, fecha_inicio, fecha_fin, resultado, filas_afectadas, mensaje)
    VALUES (?, ?, ?, ?, ?, ?)
''', ('S43', datetime.now().strftime('%Y-%m-%d %H:%M:%S'), datetime.now().strftime('%Y-%m-%d %H:%M:%S'), 'EXITO', len(generados),
      f'DER y linaje generados desde el esquema vivo: {len(generados)} archivo(s) ({png_ok} PNG) en '
      f'{os.path.relpath(OUT_DIR, PROJECT_ROOT)} -- 4 DER (relacional={len(tablas_rel)} ent., dimensional={len(tablas_dwa)} ent., '
      f'publicacion={len(tablas_pub)} ent., DQM={len(tablas_dqm)} ent.) + {len(LINAJES)} diagramas de linaje de los DP.'))

# --- Huella en la Metadata ---
try:
    cur.execute("DELETE FROM MET_TABLA WHERE tabla = 'DER_DIAGRAMAS'")
    cur.execute('''INSERT INTO MET_TABLA (tabla, capa, tipo, descripcion, origen)
                   VALUES ('DER_DIAGRAMAS','DOC','documentacion',
                   'Diagramas DER (Mermaid + PNG) con paleta y leyenda, autogenerados', 'S43_generate_der.py')''')
except sqlite3.OperationalError:
    pass

conn.commit()
conn.close()
print(f"\nListo! {len(generados)} archivo(s) generados en {OUT_DIR} ({png_ok} PNG).")
if args.no_png:
    print("PNG omitido (--no-png).")
