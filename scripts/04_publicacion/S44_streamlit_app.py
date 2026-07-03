from __future__ import annotations

# =====================================================================
# S44_streamlit_app.py  ·  Etapa 04 - Publicacion
# Tablero de explotacion del Northwind DWA  (paso S44, posterior a S43_DER).
#
# DOBLE ROL (el lanzador vive dentro de este mismo archivo, ver __main__):
#   streamlit run S44_streamlit_app.py   -> renderiza el tablero
#   python S44_streamlit_app.py          -> corre el pipeline completo y luego
#                                           abre el tablero (lanzador integrado)
#
# Consume EXCLUSIVAMENTE los productos de datos publicados
# (DP01_VENTAS, DP02_CLIENTES, DP03_PRODUCTOS) y las tablas del DQM
# (calidad / trazabilidad). No accede a las capas internas del DWA.
#
# Caracteristicas:
#   * Capas separadas: acceso a datos -> transformacion -> vista.
#   * Graficos Plotly con tema unificado y paleta accesible (Okabe-Ito).
#   * Layout responsive: se reacomoda en una sola columna en smartphone.
#   * Resolucion de ruta robusta (no depende del cwd) + override por env.
#   * Cache con TTL y manejo de columnas/tablas ausentes.
#
# Ver el bloque __main__ al final para los modos de ejecucion.
# =====================================================================

import os
import sqlite3
import threading
import webbrowser
from pathlib import Path

import pandas as pd
import plotly.express as px
import plotly.graph_objects as go
import streamlit as st


# ---------------------------------------------------------------------
# 1. RESOLUCION DE RUTA A LA BASE  (robusta, no depende del cwd)
# ---------------------------------------------------------------------
# La app vive en scripts/04_publicacion/ pero la base esta en la raiz del
# proyecto (northwind-dwa/db/). Subimos buscando db/northwind_dwa.db.
def _resolve_db_path() -> Path:
    env = os.environ.get("NORTHWIND_DB")
    if env:
        return Path(env).expanduser().resolve()
    here = Path(__file__).resolve()
    for base in [here.parent, *here.parents]:
        candidate = base / "db" / "northwind_dwa.db"
        if candidate.exists():
            return candidate
    # fallback al comportamiento clasico (raiz del proyecto, 2 niveles arriba)
    return here.parents[2] / "db" / "northwind_dwa.db"


DB_PATH = _resolve_db_path()


# ---------------------------------------------------------------------
# 2. CONFIG DE PAGINA
# ---------------------------------------------------------------------
st.set_page_config(
    page_title="Northwind DWA · Tablero",
    page_icon=" ",
    layout="wide",
    initial_sidebar_state="expanded",
)


# ---------------------------------------------------------------------
# 3. PALETA Y TEMA  (paleta nueva profesional, accesible)
# ---------------------------------------------------------------------
# Categorica Okabe-Ito: segura para daltonismo, ideal para entrega academica.
PALETTE = [
    "#0072B2", "#E69F00", "#009E73", "#CC79A7",
    "#56B4E9", "#D55E00", "#F0E442", "#999999",
]
PRIMARY = "#0B6E99"        # azul oceano (marca)
ACCENT = "#0E9F6E"         # verde esmeralda (acento)
LIGHTBLUE = "#7FBEDC"      # celeste claro (barras secundarias)
INK = "#0F172A"            # texto
MUTED = "#64748B"          # texto secundario
GRID = "rgba(15,23,42,0.08)"
SURFACE = "#FFFFFF"

# Escala semantica de segmentos (de mayor a menor valor + sin dato).
SEGMENT_COLORS = {
    "ALTO": "#0B6E99",
    "MEDIO": "#3FA7D6",
    "BAJO": "#9FCFE6",
    "SIN_DATOS": "#CBD5E1",
}

# Orden cualitativo para mostrar siempre los segmentos en este orden.
SEGMENT_ORDER = ["ALTO", "MEDIO", "BAJO", "SIN_DATOS"]


def ordenar_segmento(df, col):
    """Devuelve el df con la columna de segmento como categorica ordenada
    (ALTO, MEDIO, BAJO, SIN_DATOS), para que graficos y tablas respeten ese orden."""
    if col in df.columns:
        df = df.copy()
        df[col] = pd.Categorical(df[col], categories=SEGMENT_ORDER, ordered=True)
        df = df.sort_values(col)
    return df
# Decisiones de control de calidad.
DECISION_COLORS = {
    "ACEPTAR": "#0E9F6E",
    "CORRECCION": "#F59E0B",
    "CORRECCIÓN": "#F59E0B",
    "RECHAZAR": "#E5484D",
}
# Niveles de alerta.
NIVEL_COLORS = {
    "CRITICO": "#B42318",
    "ALTO": "#DC6803",
    "MEDIO": "#CA8A04",
    "BAJO": "#64748B",
}

PLOTLY_CONFIG = {"displayModeBar": False, "responsive": True}


CSS = """
<style>
    :root {
        --bg: #f4f7fb;
        --panel: #ffffff;
        --text: #0f172a;
        --muted: #64748b;
        --primary: #0b6e99;
        --accent: #0e9f6e;
        --border: rgba(15, 23, 42, 0.08);
        --shadow: 0 6px 20px rgba(15, 23, 42, 0.06);
    }

    /* ---------- BLINDAJE DE TEMA CLARO ----------
       Fuerza fondos claros y texto oscuro aunque el navegador/SO esten en
       modo oscuro. Asi el tablero se ve siempre como fue disenado y ningun
       texto queda invisible (oscuro sobre oscuro). */
    .stApp, [data-testid="stAppViewContainer"], [data-testid="stHeader"] {
        background-color: var(--bg);
        color: var(--text);
    }
    /* Texto general y titulos de Streamlit (markdown, headers, labels) */
    .stApp, .stApp p, .stApp li, .stApp span, .stApp label,
    .stApp h1, .stApp h2, .stApp h3, .stApp h4, .stApp h5, .stApp h6,
    [data-testid="stMarkdownContainer"] {
        color: var(--text);
    }
    /* Barra lateral: fondo claro y su texto oscuro */
    section[data-testid="stSidebar"],
    section[data-testid="stSidebar"] * {
        color: var(--text);
    }
    /* Encabezado superior de Streamlit en claro */
    [data-testid="stHeader"] { background: rgba(255,255,255,0.85); }

    .stApp {
        background:
            radial-gradient(1200px 400px at 0% -10%, rgba(11,110,153,0.07), transparent 60%),
            radial-gradient(1000px 400px at 100% -10%, rgba(14,159,110,0.07), transparent 55%),
            linear-gradient(180deg, var(--bg) 0%, #ffffff 60%);
    }

    .block-container { padding-top: 1.4rem; padding-bottom: 3rem; max-width: 1320px; }

    .hero {
        display: flex; justify-content: space-between; gap: 1.25rem;
        align-items: flex-start; padding: 1.3rem 1.5rem; margin: 0 0 1rem 0;
        border: 1px solid var(--border); border-radius: 20px;
        background: linear-gradient(135deg, #ffffff, #f3f9fc);
        box-shadow: var(--shadow);
    }
    .hero h1 { margin: 0; font-size: 1.75rem; line-height: 1.12; color: var(--text); letter-spacing: -0.02em; }
    .hero p  { margin: 0.55rem 0 0 0; max-width: 64ch; color: var(--muted); font-size: 0.95rem; }

    .eyebrow {
        display: inline-flex; align-items: center; gap: 0.4rem;
        padding: 0.3rem 0.7rem; border-radius: 999px;
        background: rgba(11,110,153,0.10); color: var(--primary);
        font-weight: 700; font-size: 0.72rem; letter-spacing: 0.06em;
        text-transform: uppercase; margin-bottom: 0.7rem;
    }

    .status-card {
        min-width: 230px; padding: 0.9rem 1.05rem; border-radius: 16px;
        background: #ffffff; border: 1px solid var(--border); box-shadow: var(--shadow);
    }
    .status-card .label { color: var(--muted); font-size: 0.74rem; text-transform: uppercase; letter-spacing: 0.05em; }
    .status-card .value { margin-top: 0.3rem; font-size: 1.05rem; font-weight: 800; color: var(--text); }
    .status-card .hint  { margin-top: 0.2rem; color: var(--muted); font-size: 0.85rem; }
    .dot { display:inline-block; width:.55rem; height:.55rem; border-radius:50%; margin-right:.35rem; }

    .section-title { margin: 0.6rem 0 0.6rem 0; font-size: 2rem; font-weight: 800; color: var(--text); letter-spacing: -0.01em; }
    .section-subtitle { margin-bottom: 0.8rem; color: var(--muted); font-size: 0.92rem; }
    .small-note { color: var(--muted); font-size: 0.82rem; }

    /* KPI cards */
    div[data-testid="stMetric"] {
        background: #ffffff; border: 1px solid var(--border);
        padding: 0.8rem 0.95rem; border-radius: 14px; box-shadow: var(--shadow);
    }
    div[data-testid="stMetricLabel"] p { color: var(--muted); font-size: 0.95rem; font-weight: 700; }
    div[data-testid="stMetricValue"] { color: var(--primary); font-size: 2.1rem; font-weight: 800; }

    /* Chips de los filtros multiselect: fondo teal suave, texto oscuro legible */
    section[data-testid="stSidebar"] span[data-baseweb="tag"] {
        background-color: #d8ecf3 !important;
        color: #0b3a4d !important;
        border: 1px solid #aed4e2 !important;
        font-weight: 600;
    }
    section[data-testid="stSidebar"] span[data-baseweb="tag"] span { color: #0b3a4d !important; }
    /* La "x" de cada chip tambien en color oscuro */
    section[data-testid="stSidebar"] span[data-baseweb="tag"] svg { fill: #0b3a4d !important; }

    section[data-testid="stSidebar"] {
        background: linear-gradient(180deg, #ffffff 0%, #f3f9fc 100%);
        border-right: 1px solid var(--border);
    }

    .panel-card {
        background: #ffffff; border: 1px solid var(--border);
        border-radius: 16px; padding: 0.9rem 1rem 0.6rem 1rem;
        box-shadow: var(--shadow); margin-bottom: 1rem;
    }
    .panel-card h3, .panel-card .stSubheader { margin-top: 0.2rem; }

    /* Estilo de tarjeta para el contenedor nativo con borde (st.container(border=True)).
       Reemplaza al viejo .panel-card y se ve igual: fondo blanco, sombra, redondeado. */
    div[data-testid="stVerticalBlockBorderWrapper"] {
        background: #ffffff;
        border: 1px solid var(--border) !important;
        border-radius: 16px;
        box-shadow: var(--shadow);
        padding: 0.5rem 0.4rem;
        margin-bottom: 0.4rem;
    }

    /* ---------- RESPONSIVE: smartphone ---------- */
    @media (max-width: 640px) {
        .block-container { padding-left: 0.6rem; padding-right: 0.6rem; }
        /* columnas en una sola pila */
        div[data-testid="stHorizontalBlock"] { flex-direction: column; gap: 0.5rem; }
        div[data-testid="stHorizontalBlock"] > div[data-testid="column"] {
            width: 100% !important; flex: 1 1 100% !important; min-width: 100% !important;
        }
        .hero { flex-direction: column; }
        .hero h1 { font-size: 1.35rem; }
        .status-card { min-width: 100%; }
        div[data-testid="stMetricValue"] { font-size: 1.2rem; }
    }
</style>
"""


# ---------------------------------------------------------------------
# 4. HELPERS DE FORMATO
# ---------------------------------------------------------------------
def fmt_money(value: float | int | None, decimals: int = 0) -> str:
    if value is None or pd.isna(value):
        return "$0"
    s = f"{value:,.{decimals}f}"
    return "$" + s.replace(",", "X").replace(".", ",").replace("X", ".")


def fmt_int(value: float | int | None) -> str:
    if value is None or pd.isna(value):
        return "0"
    return f"{int(round(value)):,}".replace(",", ".")


def fmt_decimal(value: float | int | None, digits: int = 1) -> str:
    if value is None or pd.isna(value):
        return "0"
    return f"{value:,.{digits}f}".replace(",", "X").replace(".", ",").replace("X", ".")


def style_fig(fig: go.Figure, height: int = 320, legend: bool = False) -> go.Figure:
    """Aplica el tema unificado a cualquier figura Plotly."""
    fig.update_layout(
        template="plotly_white",
        height=height,
        margin=dict(l=10, r=10, t=10, b=10),
        font=dict(family="Inter, Segoe UI, sans-serif", color=INK, size=12),
        paper_bgcolor="rgba(0,0,0,0)",
        plot_bgcolor="rgba(0,0,0,0)",
        showlegend=legend,
        legend=dict(orientation="h", yanchor="bottom", y=1.0, xanchor="left", x=0,
                    bgcolor="rgba(0,0,0,0)", font=dict(size=11)),
        hoverlabel=dict(
            bgcolor="#0f172a",                       # fondo oscuro
            bordercolor="#0f172a",
            font=dict(size=14, color="#ffffff",      # texto mas grande y claro
                      family="Inter, Segoe UI, sans-serif"),
        ),
    )
    fig.update_xaxes(showgrid=False, zeroline=False, linecolor=GRID, tickfont=dict(color=MUTED))
    fig.update_yaxes(showgrid=True, gridcolor=GRID, zeroline=False, tickfont=dict(color=MUTED))
    return fig


def plot(fig: go.Figure) -> None:
    st.plotly_chart(fig, use_container_width=True, config=PLOTLY_CONFIG)


# ---------------------------------------------------------------------
# CROSS-FILTERING (estilo Power BI)
# Un grafico "maestro" captura el clic (on_select) y devuelve el valor
# seleccionado; los demas graficos de la pagina filtran su dataframe por
# ese valor. La seleccion se guarda en st.session_state para que persista.
# ---------------------------------------------------------------------
def plot_selectable(fig: go.Figure, key: str, campo="y"):
    """Renderiza un grafico Plotly seleccionable con el clic (cross-filtering).

    `campo` indica de donde leer el valor de categoria segun el tipo de grafico:
      - barras horizontales (categoria en el eje Y) -> "y"
      - barras verticales   (categoria en el eje X) -> "x"
      - treemap / pie       (categoria en la etiqueta) -> "label"
    Devuelve la lista de valores seleccionados (vacia si no hay seleccion).
    """
    event = st.plotly_chart(
        fig, use_container_width=True, config=PLOTLY_CONFIG,
        key=key, on_select="rerun", selection_mode=("points", "box", "lasso"),
    )
    seleccion = []
    try:
        pts = event["selection"]["points"]
    except (KeyError, TypeError):
        pts = []

    # Etiquetas del trace (para resolver treemaps/pies por indice si hace falta)
    etiquetas_trace = []
    try:
        d0 = fig.data[0]
        if getattr(d0, "labels", None) is not None:
            etiquetas_trace = list(d0.labels)
        elif getattr(d0, "ids", None) is not None:
            etiquetas_trace = list(d0.ids)
    except Exception:
        etiquetas_trace = []

    for p in pts:
        val = p.get(campo)
        if val is None and campo == "label":
            # El treemap/pie puede exponer la etiqueta como 'label', 'id',
            # o solo el indice del punto -> lo resolvemos contra el trace.
            val = p.get("id") or p.get("text")
            if val is None:
                idx = p.get("pointNumber")
                if idx is None:
                    idx = p.get("point_number")
                if idx is not None and 0 <= idx < len(etiquetas_trace):
                    val = etiquetas_trace[idx]
        if val is not None and val not in seleccion:
            seleccion.append(val)
    return seleccion


def aviso_filtro(seleccion, etiqueta):
    """Muestra un chip indicando el filtro activo por seleccion en grafico."""
    if seleccion:
        valores = ", ".join(str(s) for s in seleccion)
        st.caption(f"🔗 Filtrando por {etiqueta}: **{valores}**  ·  hacé clic en un área vacía del gráfico para quitar el filtro.")


def section(title: str, subtitle: str = "") -> None:
    # El subtitulo se ignora a proposito: las paginas muestran solo el titulo grande.
    st.markdown(f'<div class="section-title">{title}</div>', unsafe_allow_html=True)


class card:
    """Context manager que envuelve contenido en una tarjeta.

    Usa el contenedor nativo de Streamlit (st.container con borde), que SI
    agrupa correctamente el contenido. El enfoque anterior, inyectar
    '<div>' y '</div>' con dos llamadas separadas a st.markdown, no funciona:
    Streamlit cierra cada markdown en su propio bloque, por lo que el div
    quedaba vacio y el contenido se renderizaba afuera. El estilo visual de
    la tarjeta (.panel-card) se aplica via CSS al contenedor con borde.
    """
    def __enter__(self):
        self._cm = st.container(border=True)
        self._ctx = self._cm.__enter__()
        return self._ctx
    def __exit__(self, *exc):
        return self._cm.__exit__(*exc)


# ---------------------------------------------------------------------
# 4b. HELPERS ANALITICOS  (KPIs de mayor potencia)
# ---------------------------------------------------------------------
def yoy_same_period(ventas: pd.DataFrame) -> str | None:
    """Variacion del ultimo anio vs el anterior comparando SOLO los meses
    presentes en el ultimo anio (evita el sesgo de anios parciales).
    Devuelve un texto tipo '+12,3% vs mismo periodo 1997' o None."""
    if ventas.empty or "anio" not in ventas or "mes" not in ventas:
        return None
    anios = sorted(ventas["anio"].dropna().astype(int).unique().tolist())
    if len(anios) < 2:
        return None
    y, prev = anios[-1], anios[-2]
    if prev != y - 1:
        return None
    meses = ventas.loc[ventas["anio"] == y, "mes"].dropna().unique().tolist()
    cur = ventas[(ventas["anio"] == y) & (ventas["mes"].isin(meses))]["monto_neto"].sum()
    old = ventas[(ventas["anio"] == prev) & (ventas["mes"].isin(meses))]["monto_neto"].sum()
    if not old:
        return None
    pct = 100.0 * (cur - old) / old
    signo = "+" if pct >= 0 else "-"
    return f"{signo}{fmt_decimal(abs(pct), 1)}% vs mismo periodo {prev}"


def clientes_en_riesgo(clientes: pd.DataFrame, meses: int = 3) -> tuple[int, int]:
    """Clientes activos sin comprar hace mas de `meses`, respecto de la ultima
    compra observada en la seleccion (proxy de recencia / fuga). Devuelve
    (en_riesgo, base_activos)."""
    if clientes.empty or "ultima_compra" not in clientes:
        return 0, 0
    activos = clientes[clientes["ultima_compra"].notna()]
    if activos.empty:
        return 0, 0
    ref = activos["ultima_compra"].max()
    corte = ref - pd.DateOffset(months=meses)
    return int((activos["ultima_compra"] < corte).sum()), int(len(activos))


def pct_dentro_sla(ventas: pd.DataFrame, dias: int = 7) -> float | None:
    """% de lineas entregadas dentro del SLA (<= `dias`) sobre las que tienen
    fecha de entrega."""
    if ventas.empty or "dias_entrega" not in ventas:
        return None
    d = ventas["dias_entrega"].dropna()
    return None if d.empty else 100.0 * (d <= dias).mean()


def concentracion_top(ventas: pd.DataFrame, n: int = 10) -> float | None:
    """% del ingreso neto que aportan los `n` mayores clientes (riesgo de
    dependencia)."""
    if ventas.empty or "customer_id" not in ventas:
        return None
    cli = ventas.groupby("customer_id")["monto_neto"].sum().sort_values(ascending=False)
    total = cli.sum()
    return None if not total else 100.0 * cli.head(n).sum() / total


# ---------------------------------------------------------------------
# 5. CAPA DE ACCESO A DATOS
# ---------------------------------------------------------------------
@st.cache_data(ttl=300, show_spinner=False)
def load_table(table_name: str) -> pd.DataFrame:
    if not DB_PATH.exists():
        return pd.DataFrame()
    try:
        with sqlite3.connect(DB_PATH) as connection:
            return pd.read_sql_query(f"SELECT * FROM {table_name}", connection)
    except Exception:
        return pd.DataFrame()


@st.cache_data(ttl=300, show_spinner=False)
def load_all_data() -> dict[str, pd.DataFrame]:
    return {
        "ventas": load_table("DP01_VENTAS"),
        "clientes": load_table("DP02_CLIENTES"),
        "productos": load_table("DP03_PRODUCTOS"),
        "cargas": load_table("DQM_DWA_CARGA"),
        "controles": load_table("DQM_CONTROL_CAMPO"),
        "alertas": load_table("DQM_ALERTA"),
        "logs": load_table("DQM_LOG_EJECUCION"),
        "inventario": load_table("DQM_INVENTARIO_SCRIPTS"),
        "hist_cliente": load_table("DWM_CLIENTE_HIST"),
        "hist_producto": load_table("DWM_PRODUCTO_HIST"),
    }


def normalize_frames(frames: dict[str, pd.DataFrame]) -> dict[str, pd.DataFrame]:
    normalized = {name: frame.copy() for name, frame in frames.items()}

    datetime_columns = {
        "ventas": ["order_date"],
        "clientes": ["primera_compra", "ultima_compra"],
        "cargas": ["fecha"],
        "controles": ["fecha_control"],
        "logs": ["fecha_inicio", "fecha_fin"],
    }
    for frame_name, columns in datetime_columns.items():
        frame = normalized.get(frame_name, pd.DataFrame())
        for column in columns:
            if column in frame.columns:
                frame[column] = pd.to_datetime(frame[column], errors="coerce")

    numeric_columns = {
        "ventas": ["anio", "trimestre", "mes", "dias_entrega", "unidades", "precio_unitario", "descuento", "monto_bruto", "monto_neto"],
        "clientes": ["score", "pais_pib", "pais_poblacion", "cant_ordenes", "total_unidades", "total_comprado", "ticket_promedio_linea", "dias_entrega_promedio"],
        "productos": ["discontinued", "precio_actual", "precio_anterior", "pct_cambio_precio", "ventas_a_precio_nuevo", "cant_ventas", "total_unidades", "ingresos", "descuento_promedio", "ranking_ingresos"],
        "cargas": ["ingesta", "filas_origen", "filas_cargadas", "pct_carga"],
        "controles": ["ingesta", "valores_evaluados", "valores_validos", "pct_calidad", "umbral_aceptacion"],
        "alertas": ["resuelta"],
        "logs": ["filas_afectadas"],
    }
    for frame_name, columns in numeric_columns.items():
        frame = normalized.get(frame_name, pd.DataFrame())
        for column in columns:
            if column in frame.columns:
                frame[column] = pd.to_numeric(frame[column], errors="coerce")

    return normalized


# ---------------------------------------------------------------------
# 6. SIDEBAR / FILTROS
# ---------------------------------------------------------------------
def sidebar_filters(frames: dict[str, pd.DataFrame]) -> dict:
    ventas = frames["ventas"]
    clientes = frames["clientes"]
    productos = frames["productos"]

    with st.sidebar:
        st.markdown("## Northwind DWA")
        st.caption("Tablero de explotación de datos. Maestría en Ciencia de Datos "
                   "Cohorte 25-26, Universidad Austral. Introducción a DataWarehousing. Grupo 8.")
        st.markdown("---")

        pages = ["Resumen", "Ventas", "Clientes", "Productos", "Calidad del dato"]
        page = st.radio("Navegación", pages, index=0)

        st.markdown("---")
        st.markdown("### Filtros globales")

        years = sorted(ventas["anio"].dropna().astype(int).unique().tolist()) if not ventas.empty else []
        selected_years = st.multiselect("Años", years, default=years)

        segments = sorted(clientes["segmento"].dropna().astype(str).unique().tolist()) if not clientes.empty else []
        selected_segments = st.multiselect("Segmentos", segments, default=segments)

        categories = sorted(productos["category_name"].dropna().astype(str).unique().tolist()) if not productos.empty else []
        selected_categories = st.multiselect("Categorias", categories, default=categories)

        countries = sorted(ventas["cliente_pais"].dropna().astype(str).unique().tolist()) if not ventas.empty else []
        selected_countries = st.multiselect("Paises", countries, default=countries)

        st.markdown("---")
        st.markdown(
            "<div class='small-note'>Los filtros actuan sobre la vista; no modifican la base. "
            "La pagina <b>Calidad del dato</b> es transversal y no se filtra.</div>",
            unsafe_allow_html=True,
        )

    return {
        "page": page,
        "years": selected_years,
        "segments": selected_segments,
        "categories": selected_categories,
        "countries": selected_countries,
    }


def filter_sales(frames, filters) -> pd.DataFrame:
    ventas = frames["ventas"].copy()
    if ventas.empty:
        return ventas
    if filters["years"]:
        ventas = ventas[ventas["anio"].astype("Int64").isin(filters["years"])]
    if filters["segments"] and "cliente_segmento" in ventas:
        ventas = ventas[ventas["cliente_segmento"].astype(str).isin(filters["segments"])]
    if filters["categories"] and "category_name" in ventas:
        ventas = ventas[ventas["category_name"].astype(str).isin(filters["categories"])]
    if filters["countries"] and "cliente_pais" in ventas:
        ventas = ventas[ventas["cliente_pais"].astype(str).isin(filters["countries"])]
    return ventas


def filter_clients(frames, filters) -> pd.DataFrame:
    clientes = frames["clientes"].copy()
    if clientes.empty:
        return clientes
    if filters["segments"] and "segmento" in clientes:
        clientes = clientes[clientes["segmento"].astype(str).isin(filters["segments"])]
    if filters["countries"] and "cliente_pais" in clientes:
        clientes = clientes[clientes["cliente_pais"].astype(str).isin(filters["countries"])]
    return clientes


def filter_products(frames, filters) -> pd.DataFrame:
    """Productos a mostrar segun los filtros del panel.

    DP03_PRODUCTOS esta a nivel de producto y solo conoce la categoria; el resto
    de los filtros (anio, pais, segmento) viven a nivel de venta. Para que la
    pagina respete SIEMPRE y de forma CONSISTENTE todos los filtros, derivamos
    las metricas de cada producto desde las VENTAS ya filtradas (filter_sales
    aplica los 4 filtros). Asi no hay caminos distintos segun la combinacion.
    """
    productos = frames["productos"].copy()
    if productos.empty:
        return productos

    ventas = filter_sales(frames, filters)
    if ventas.empty:
        return productos.iloc[0:0]

    agg = (ventas.groupby(["product_id", "product_name", "category_name"], as_index=False)
           .agg(cant_ventas=("order_id", "nunique"),
                total_unidades=("unidades", "sum"),
                ingresos=("monto_neto", "sum"),
                descuento_promedio=("descuento", "mean")))
    # Traer atributos a nivel producto (precio actual/anterior, cambio, etc.)
    cols_attr = [c for c in ["product_id", "discontinued", "precio_actual", "precio_anterior",
                             "pct_cambio_precio", "ventas_a_precio_nuevo"] if c in productos.columns]
    agg = agg.merge(productos[cols_attr], on="product_id", how="left")
    agg["ranking_ingresos"] = agg["ingresos"].rank(ascending=False, method="min").astype(int)
    return agg


# ---------------------------------------------------------------------
# 7. HERO
# ---------------------------------------------------------------------
def show_hero(frames: dict[str, pd.DataFrame]) -> None:
    st.markdown(
        """
        <div class="hero">
            <div>
                <h1>Northwind DWA</h1>
            </div>
        </div>
        """,
        unsafe_allow_html=True,
    )


def calcular_estado_base(frames):
    """Devuelve el estado de salud de la base para el panel de DQM.

    OPCION B: un control en RECHAZAR cuyo problema ya tiene una alerta RESUELTA
    cuenta como OK (es una deteccion ya corregida, no una falla pendiente). Asi
    el % de calidad refleja el estado FINAL del dato y es coherente con el conteo
    de alertas abiertas. Si quedara alguna alerta sin resolver, el % bajaria.
    """
    controles = frames["controles"]
    alertas = frames["alertas"]

    pendientes = int((alertas["resuelta"].fillna(0) == 0).sum()) if not alertas.empty else 0

    calidad_ok = 0.0
    if not controles.empty and "decision" in controles:
        dec = controles["decision"].fillna("").str.upper()
        ok_directo = dec.isin(["ACEPTAR", "CORRECCION", "CORRECCIÓN"])
        # Los RECHAZAR se consideran resueltos si no quedan alertas pendientes
        # (las 3 detecciones tienen su alerta resuelta). Si hubiera pendientes,
        # los RECHAZAR siguen contando como no-OK.
        rechazos_resueltos = dec.eq("RECHAZAR") & (pendientes == 0)
        ok = int((ok_directo | rechazos_resueltos).sum())
        calidad_ok = round(100.0 * ok / len(controles), 1)

    estado = "Disponible" if DB_PATH.exists() else "No encontrada"
    fecha_base = (
        pd.Timestamp.fromtimestamp(DB_PATH.stat().st_mtime).strftime("%Y-%m-%d %H:%M")
        if DB_PATH.exists() else "—"
    )
    return estado, fecha_base, pendientes, calidad_ok




# ---------------------------------------------------------------------
# 8. PAGINA · RESUMEN
# ---------------------------------------------------------------------
def show_summary(frames, filters) -> None:
    ventas = filter_sales(frames, filters)
    clientes = filter_clients(frames, filters)
    productos = filter_products(frames, filters)

    section("Tablero de Ventas, Clientes y Productos", "Los indicadores clave del negocio en un vistazo.")

    if ventas.empty:
        st.info("No hay datos para los filtros seleccionados.")
        return

    # --- KPIs principales ---
    ventas_kusd = ventas["monto_neto"].sum() / 1000
    n_ordenes = ventas["order_id"].nunique()
    n_paises = ventas["cliente_pais"].nunique()
    n_clientes = ventas["customer_id"].nunique()
    k1, k2, k3, k4 = st.columns(4)
    k1.metric("Ventas totales [KUSD]", f"{ventas_kusd:,.0f}")
    k2.metric("Cantidad de órdenes", f"{n_ordenes:,}")
    k3.metric("Países", f"{n_paises:,}")
    k4.metric("Clientes con compras", f"{n_clientes:,}")

    # --- Ventas: evolucion mensual (arriba, ancho completo) ---
    with card():
        st.subheader("Evolución mensual de ventas netas [KUSD]")
        sm = (
            ventas.assign(periodo=ventas["order_date"].dt.to_period("M").dt.to_timestamp())
            .groupby("periodo", as_index=False).agg(ventas=("monto_neto", "sum"))
            .sort_values("periodo")
        )
        sm["ventas_k"] = sm["ventas"] / 1000
        fig = go.Figure()
        fig.add_trace(go.Scatter(
            x=sm["periodo"], y=sm["ventas_k"], mode="lines", name="Ventas",
            line=dict(color=PRIMARY, width=2.5), fill="tozeroy",
            fillcolor="rgba(11,110,153,0.12)",
            hovertemplate="%{x|%b %Y}<br>%{y:,.1f} KUSD<extra></extra>",
        ))
        fig.update_yaxes(title="Ventas [KUSD]")
        plot(style_fig(fig, height=300))

    # --- Clientes (izquierda) y Productos (derecha), siguiendo el orden del menu ---
    left, right = st.columns(2)
    with left, card():
        st.subheader("Segmento de cliente por score")
        bs = (ventas.groupby("cliente_segmento", as_index=False).agg(ventas=("monto_neto", "sum")))
        bs = ordenar_segmento(bs, "cliente_segmento")
        fig = px.pie(bs, names="cliente_segmento", values="ventas", hole=0.55,
                     color="cliente_segmento", color_discrete_map=SEGMENT_COLORS,
                     category_orders={"cliente_segmento": SEGMENT_ORDER})
        fig.update_traces(textposition="outside", texttemplate="%{label}<br>%{percent}",
                          hovertemplate="%{label}<br>%{value:,.0f} USD<extra></extra>",
                          sort=False)
        plot(style_fig(fig, height=320, legend=False))
    with right, card():
        st.subheader("Ventas por categoría de producto [KUSD]")
        bc = (productos.groupby("category_name", as_index=False).agg(ventas=("ingresos", "sum")))
        bc["ventas_k"] = bc["ventas"] / 1000
        bc = bc.sort_values("ventas_k")
        fig = px.bar(bc, x="ventas_k", y="category_name", orientation="h",
                     color_discrete_sequence=[PRIMARY])
        fig.update_traces(hovertemplate="%{y}<br>%{x:,.1f} KUSD<extra></extra>")
        fig.update_yaxes(title=None)
        fig.update_xaxes(title="Ventas [KUSD]")
        plot(style_fig(fig, height=320))


# ---------------------------------------------------------------------
# 9. PAGINA · VENTAS
# ---------------------------------------------------------------------
def show_sales(frames, filters) -> None:
    ventas = filter_sales(frames, filters)
    section("Ventas", "Comportamiento comercial, estacionalidad y mix de negocio.")

    if ventas.empty:
        st.info("No hay ventas para los filtros seleccionados.")
        return

    # Cross-filtering: los graficos maestros "Ventas por país" y "Ventas por
    # vendedor" filtran TODA la pagina, y tambien se filtran ENTRE SI.
    sel_paises = st.session_state.get("xf_sel_paises", [])
    sel_vend = st.session_state.get("xf_sel_vendedor", [])
    ventas_full = ventas  # set completo (sin ningun filtro de seleccion)
    # Para que cada maestro refleje la seleccion del OTRO maestro:
    #  - el grafico de pais se calcula sobre las ventas filtradas por vendedor
    #  - el grafico de vendedor se calcula sobre las ventas filtradas por pais
    ventas_para_pais = ventas[ventas["empleado_nombre"].isin(sel_vend)] if sel_vend else ventas
    ventas_para_vend = ventas[ventas["cliente_pais"].isin(sel_paises)] if sel_paises else ventas
    if sel_paises:
        ventas = ventas[ventas["cliente_pais"].isin(sel_paises)]
    if sel_vend:
        ventas = ventas[ventas["empleado_nombre"].isin(sel_vend)]

    # --- KPIs principales ---
    brutas_k = ventas["monto_bruto"].sum() / 1000
    netas_k = ventas["monto_neto"].sum() / 1000
    pct_desc = (1 - ventas["monto_neto"].sum() / ventas["monto_bruto"].sum()) * 100 if ventas["monto_bruto"].sum() else 0
    n_ordenes = ventas["order_id"].nunique()
    dias_prom = ventas["dias_entrega"].dropna().mean()
    k1, k2, k3, k4, k5 = st.columns(5)
    k1.metric("Ventas brutas [KUSD]", f"{brutas_k:,.0f}")
    k2.metric("Ventas netas [KUSD]", f"{netas_k:,.0f}")
    k3.metric("Descuento total", f"{pct_desc:,.1f}%")
    k4.metric("Órdenes", f"{n_ordenes:,}")
    k5.metric("Días entrega prom.", f"{dias_prom:,.1f}" if pd.notna(dias_prom) else "—")

    if sel_paises:
        aviso_filtro(sel_paises, "país")
    if sel_vend:
        aviso_filtro(sel_vend, "vendedor")

    left, right = st.columns(2)
    with left, card():
        st.subheader("Ventas por mes y año [KUSD]")
        my = (ventas.assign(periodo=ventas["order_date"].dt.to_period("M").dt.to_timestamp())
              .groupby("periodo", as_index=False).agg(ventas=("monto_neto", "sum")))
        my["ventas_k"] = my["ventas"] / 1000
        fig = px.area(my, x="periodo", y="ventas_k", color_discrete_sequence=[PRIMARY])
        fig.update_traces(line=dict(width=2.2), fillcolor="rgba(11,110,153,0.12)",
                          hovertemplate="%{x|%b %Y}<br>%{y:,.1f} KUSD<extra></extra>")
        fig.update_xaxes(title=None); fig.update_yaxes(title="Ventas [KUSD]")
        plot(style_fig(fig, height=300))
    with right, card():
        st.subheader("Estacionalidad por mes y año [KUSD]")
        heat = ventas.groupby(["anio", "mes"], as_index=False).agg(ventas=("monto_neto", "sum"))
        pivot = heat.pivot(index="mes", columns="anio", values="ventas").sort_index()
        meses = ["Ene", "Feb", "Mar", "Abr", "May", "Jun", "Jul", "Ago", "Sep", "Oct", "Nov", "Dic"]
        fig = go.Figure(go.Heatmap(
            z=pivot.values / 1000,
            x=[str(int(c)) for c in pivot.columns],
            y=[meses[int(m) - 1] for m in pivot.index],
            colorscale=[[0, "#eef6fb"], [1, PRIMARY]],
            hovertemplate="%{y} %{x}<br>%{z:,.1f} KUSD<extra></extra>",
            colorbar=dict(thickness=10),
        ))
        plot(style_fig(fig, height=300))

    # --- Grafico MAESTRO 1: Ventas por pais (todos, con scroll) ---
    left, right = st.columns(2)
    with left, card():
        st.subheader("Ventas por país [KUSD]")
        st.caption("Hacé clic en un país para filtrar el resto de la página.")
        bc = (ventas_para_pais.groupby("cliente_pais", as_index=False).agg(ventas=("monto_neto", "sum"))
              .sort_values("ventas"))
        bc["ventas_k"] = bc["ventas"] / 1000
        fig = px.bar(bc, x="ventas_k", y="cliente_pais", orientation="h",
                     color_discrete_sequence=[ACCENT])
        fig.update_traces(hovertemplate="%{y}<br>%{x:,.1f} KUSD<extra></extra>")
        fig.update_xaxes(title="Ventas [KUSD]"); fig.update_yaxes(title=None)
        nueva_sel = plot_selectable(style_fig(fig, height=440), key="xf_ventas_pais", campo="y")
        if nueva_sel != sel_paises:
            st.session_state["xf_sel_paises"] = nueva_sel
            st.rerun()
    with right, card():
        st.subheader("Top 15 ventas por producto [KUSD]")
        tp = (ventas.groupby(["product_name", "category_name"], as_index=False)
              .agg(ventas=("monto_neto", "sum"))
              .sort_values("ventas", ascending=False).head(15))
        tp["ventas_k"] = tp["ventas"] / 1000
        tp = tp.sort_values("ventas_k")  # ascendente para el dibujo de barras
        # Plotly invierte el category_orders al renderizar; por eso lo pasamos
        # en orden DESCENDENTE (mayor a menor) para que el de mas ventas quede ARRIBA.
        orden_desc = tp.sort_values("ventas_k", ascending=False)["product_name"].tolist()
        fig = px.bar(tp, x="ventas_k", y="product_name", orientation="h",
                     color="category_name", color_discrete_sequence=PALETTE,
                     category_orders={"product_name": orden_desc})
        fig.update_traces(hovertemplate="%{y}<br>%{x:,.1f} KUSD<extra></extra>")
        fig.update_xaxes(title="Ventas [KUSD]")
        fig.update_yaxes(title=None, tickfont=dict(size=13))
        plot(style_fig(fig, height=440, legend=True))

    left, right = st.columns(2)
    with left, card():
        st.subheader("Mapa de ventas por país [KUSD]")
        gc = ventas.groupby("cliente_pais", as_index=False).agg(ventas=("monto_neto", "sum"))
        gc["ventas_k"] = gc["ventas"] / 1000
        fig = px.choropleth(gc, locations="cliente_pais", locationmode="country names",
                            color="ventas_k", color_continuous_scale=["#eef6fb", PRIMARY])
        fig.update_traces(hovertemplate="%{location}<br>%{z:,.1f} KUSD<extra></extra>")
        fig.update_geos(showframe=False, showcoastlines=False, projection_type="natural earth",
                        bgcolor="rgba(0,0,0,0)")
        fig.update_layout(margin=dict(l=0, r=0, t=0, b=0),
                          coloraxis_colorbar=dict(thickness=10, title="KUSD"))
        plot(style_fig(fig, height=360))
    with right, card():
        # --- Grafico MAESTRO 2: Ventas por vendedor (clickeable) ---
        st.subheader("Ventas por vendedor [KUSD]")
        st.caption("Hacé clic en un vendedor para filtrar el resto de la página.")
        vd = (ventas_para_vend.groupby("empleado_nombre", as_index=False)
              .agg(ventas=("monto_neto", "sum"), ordenes=("order_id", "nunique"))
              .sort_values("ventas", ascending=False))
        vd["ventas_k"] = vd["ventas"] / 1000
        fig = go.Figure()
        fig.add_bar(x=vd["empleado_nombre"], y=vd["ventas_k"], name="Ventas [KUSD]",
                    marker_color=LIGHTBLUE,
                    hovertemplate="%{x}<br>%{y:,.1f} KUSD<extra></extra>")
        fig.add_trace(go.Scatter(x=vd["empleado_nombre"], y=vd["ordenes"], yaxis="y2",
                                 mode="lines+markers", name="Órdenes",
                                 line=dict(color=PRIMARY, width=2),
                                 hovertemplate="%{x}<br>%{y} órdenes<extra></extra>"))
        fig.update_layout(yaxis2=dict(overlaying="y", side="right", showgrid=False, title="Órdenes"))
        fig.update_xaxes(title=None); fig.update_yaxes(title="Ventas [KUSD]")
        nueva_v = plot_selectable(style_fig(fig, height=360, legend=True), key="xf_ventas_vend", campo="x")
        if nueva_v != sel_vend:
            st.session_state["xf_sel_vendedor"] = nueva_v
            st.rerun()

    # --- Tabla detalle de ventas (filtrable por el panel lateral) ---
    with card():
        st.subheader("Detalle de ventas")
        st.caption("Se filtra con el panel lateral. Montos en USD.")
        cols_show = [c for c in ["order_date", "order_id", "cliente", "cliente_pais",
                                 "product_name", "category_name", "empleado_nombre",
                                 "unidades", "precio_unitario", "descuento",
                                 "monto_bruto", "monto_neto", "dias_entrega"] if c in ventas.columns]
        det = ventas.sort_values("order_date", ascending=False)[cols_show].copy()
        if "order_date" in det:
            det["order_date"] = det["order_date"].dt.strftime("%Y-%m-%d")
        for c in ["precio_unitario", "monto_bruto", "monto_neto"]:
            if c in det:
                det[c] = det[c].round(2)
        if "descuento" in det:
            det["descuento"] = (det["descuento"] * 100).round(1)
        st.dataframe(det, use_container_width=True, hide_index=True, height=320,
                     column_config={
                         "order_date": "Fecha", "order_id": "Orden", "cliente": "Cliente",
                         "cliente_pais": "País", "product_name": "Producto",
                         "category_name": "Categoría", "empleado_nombre": "Vendedor",
                         "unidades": "Unidades", "precio_unitario": "Precio unit.",
                         "descuento": "Desc. %", "monto_bruto": "Venta bruta",
                         "monto_neto": "Venta neta", "dias_entrega": "Días entrega"})


# ---------------------------------------------------------------------
# 10. PAGINA · CLIENTES
# ---------------------------------------------------------------------
def show_clients(frames, filters) -> None:
    clientes = filter_clients(frames, filters)
    ventas = filter_sales(frames, filters)

    section("Clientes", "Perfil, valor económico, segmentación y concentración.")

    if clientes.empty:
        st.info("No hay clientes para los filtros seleccionados.")
        return

    # Cross-filtering: el grafico maestro "Clientes e ingresos por segmento"
    # filtra el resto de la pagina por el segmento seleccionado.
    sel_seg = st.session_state.get("xf_sel_segmento", [])
    clientes_full = clientes  # set completo para el grafico maestro
    if sel_seg:
        clientes = clientes[clientes["segmento"].isin(sel_seg)]
        if "cliente_segmento" in ventas.columns:
            ventas = ventas[ventas["cliente_segmento"].isin(sel_seg)]

    # --- Tarjetas: cantidad de clientes + Top 3 por compra total ---
    n_clientes = clientes["customer_id"].nunique()
    top3 = clientes.sort_values("total_comprado", ascending=False).head(3).reset_index(drop=True)
    c0, c1, c2, c3 = st.columns(4)
    with c0:
        st.metric("Clientes registrados", f"{n_clientes:,}")
    medallas = ["🥇 Top 1", "🥈 Top 2", "🥉 Top 3"]
    for i, col in enumerate([c1, c2, c3]):
        if i < len(top3):
            r = top3.iloc[i]
            compra_k = (r["total_comprado"] or 0) / 1000
            ordenes = int(r["cant_ordenes"]) if pd.notna(r["cant_ordenes"]) else 0
            col.markdown(
                f"""<div style="padding:0.2rem 0;">
                    <div style="color:#64748b;font-size:0.8rem;font-weight:600;">{medallas[i]}</div>
                    <div style="color:#0f172a;font-size:1.05rem;font-weight:800;margin:0.15rem 0;">{r['cliente']}</div>
                    <div style="color:#0b6e99;font-size:1.5rem;font-weight:800;">{compra_k:,.1f} KUSD</div>
                    <div style="color:#64748b;font-size:0.85rem;">{ordenes} órdenes</div>
                </div>""",
                unsafe_allow_html=True)

    left, right = st.columns(2)
    with left, card():
        st.subheader("Clientes y compra promedio por segmento")
        st.caption("Hacé clic en un segmento para filtrar el resto de la página.")
        seg = clientes_full.groupby("segmento", as_index=False).agg(
            clientes=("customer_id", "count"), compra=("total_comprado", "sum"))
        seg = ordenar_segmento(seg, "segmento")
        # Compra promedio POR CLIENTE del segmento (compra total / nº clientes)
        seg["compra_prom_k"] = (seg["compra"] / seg["clientes"]) / 1000
        fig = go.Figure()
        fig.add_bar(x=seg["segmento"], y=seg["clientes"], name="Clientes", marker_color=LIGHTBLUE,
                    hovertemplate="%{x}<br>%{y} clientes<extra></extra>")
        fig.add_trace(go.Scatter(x=seg["segmento"], y=seg["compra_prom_k"], yaxis="y2", mode="lines+markers",
                                 name="Compra prom./cliente [KUSD]", line=dict(color=PRIMARY, width=2),
                                 hovertemplate="%{x}<br>%{y:,.1f} KUSD/cliente<extra></extra>"))
        fig.update_layout(yaxis2=dict(overlaying="y", side="right", showgrid=False,
                                      title="Compra prom. [KUSD]"))
        fig.update_xaxes(categoryorder="array", categoryarray=SEGMENT_ORDER)
        fig.update_yaxes(title="Clientes")
        nueva_sel = plot_selectable(style_fig(fig, height=320, legend=True), key="xf_cli_segmento", campo="x")
        if nueva_sel != sel_seg:
            st.session_state["xf_sel_segmento"] = nueva_sel
            st.rerun()
    with right, card():
        st.subheader("Clientes y compra total [KUSD]")
        aviso_filtro(sel_seg, "segmento")
        cc = clientes.sort_values("total_comprado", ascending=False).reset_index(drop=True)
        cc = cc[cc["total_comprado"].fillna(0) > 0]
        if cc.empty:
            st.info("Sin compras para la selección actual.")
        else:
            cc["acum"] = 100 * cc["total_comprado"].cumsum() / cc["total_comprado"].sum()
            cc["rank"] = range(1, len(cc) + 1)
            cc["compra_k"] = cc["total_comprado"] / 1000
            fig = go.Figure()
            fig.add_bar(x=cc["rank"], y=cc["compra_k"], marker_color=LIGHTBLUE, name="Compra [KUSD]",
                        customdata=cc["cliente"],
                        hovertemplate="%{customdata}<br>%{y:,.1f} KUSD<extra></extra>")
            fig.add_trace(go.Scatter(x=cc["rank"], y=cc["acum"], yaxis="y2", mode="lines",
                                     line=dict(color=PRIMARY, width=2), name="% acumulado",
                                     customdata=cc["cliente"],
                                     hovertemplate="%{customdata}<br>%{y:.1f}% acumulado<extra></extra>"))
            fig.update_layout(yaxis2=dict(overlaying="y", side="right", range=[0, 100], ticksuffix="%",
                                          showgrid=False))
            fig.update_xaxes(title="Clientes ordenados por valor")
            fig.update_yaxes(title="Compra [KUSD]")
            plot(style_fig(fig, height=320, legend=True))

    left, right = st.columns(2)
    with left, card():
        st.subheader("Valor vs frecuencia de compra")
        act = clientes[clientes["cant_ordenes"].fillna(0) > 0].copy()
        act["compra_k"] = act["total_comprado"] / 1000
        act = ordenar_segmento(act, "segmento")
        fig = px.scatter(act, x="cant_ordenes", y="compra_k", color="segmento",
                         size="total_unidades", color_discrete_map=SEGMENT_COLORS,
                         category_orders={"segmento": SEGMENT_ORDER},
                         hover_name="cliente", size_max=28)
        fig.update_traces(hovertemplate="%{hovertext}<br>%{x} órdenes<br>%{y:,.1f} KUSD<extra></extra>")
        fig.update_xaxes(title="Órdenes"); fig.update_yaxes(title="Compra total [KUSD]")
        plot(style_fig(fig, height=340, legend=True))
    with right, card():
        st.subheader("Compra promedio por orden y órdenes por cliente")
        # Pareto vertical: top 15 clientes por compra promedio/orden, con linea de ordenes
        cl = clientes[clientes["cant_ordenes"].fillna(0) > 0].copy()
        cl["compra_prom_k"] = (cl["total_comprado"] / cl["cant_ordenes"]) / 1000
        top = cl.sort_values("compra_prom_k", ascending=False).head(15)
        fig = go.Figure()
        fig.add_bar(x=top["cliente"], y=top["compra_prom_k"], marker_color=LIGHTBLUE,
                    name="Compra prom./orden [KUSD]",
                    hovertemplate="%{x}<br>%{y:,.1f} KUSD/orden<extra></extra>")
        fig.add_trace(go.Scatter(x=top["cliente"], y=top["cant_ordenes"], yaxis="y2",
                                 mode="lines+markers", name="Órdenes",
                                 line=dict(color=PRIMARY, width=2),
                                 hovertemplate="%{x}<br>%{y} órdenes<extra></extra>"))
        fig.update_layout(yaxis2=dict(overlaying="y", side="right", showgrid=False, title="Órdenes"))
        fig.update_xaxes(title=None, tickangle=-40); fig.update_yaxes(title="Compra prom. [KUSD]")
        plot(style_fig(fig, height=340, legend=True))

    with card():
        st.subheader("Detalle de clientes")
        st.caption("Se filtra con el panel lateral. Ordenado por compra total (mayor a menor). Montos en USD.")
        base = clientes.sort_values("total_comprado", ascending=False).copy()
        # Venta promedio por orden = compra total / cantidad de ordenes del cliente
        base["venta_prom_orden"] = base.apply(
            lambda r: (r["total_comprado"] / r["cant_ordenes"])
            if pd.notna(r["cant_ordenes"]) and r["cant_ordenes"] else None, axis=1)
        cols = [c for c in ["customer_id", "cliente", "segmento", "score", "cliente_pais",
                            "cant_ordenes", "total_unidades", "total_comprado",
                            "venta_prom_orden", "dias_entrega_promedio"] if c in base.columns]
        det = base[cols].copy()
        for c in ["total_comprado", "venta_prom_orden", "dias_entrega_promedio"]:
            if c in det:
                det[c] = det[c].round(2)
        st.dataframe(det, use_container_width=True, hide_index=True, height=320,
                     column_config={
                         "customer_id": "ID", "cliente": "Cliente", "segmento": "Segmento",
                         "score": "Score", "cliente_pais": "País", "cant_ordenes": "Órdenes",
                         "total_unidades": "Unidades", "total_comprado": "Compra total",
                         "venta_prom_orden": "Venta prom. por orden",
                         "dias_entrega_promedio": "Días entrega prom."})


# ---------------------------------------------------------------------
# 11. PAGINA · PRODUCTOS
# ---------------------------------------------------------------------
def show_products(frames, filters) -> None:
    productos = filter_products(frames, filters)
    section("Productos", "Rendimiento del catálogo y seguimiento de cambios de precio.")

    if productos.empty:
        st.info("No hay productos para los filtros seleccionados.")
        return

    # --- KPIs principales ---
    n_productos = productos["product_id"].nunique()
    n_categorias = productos["category_name"].nunique()
    n_cambios = int(productos["precio_anterior"].notna().sum()) if "precio_anterior" in productos else 0
    k1, k2, k3 = st.columns(3)
    k1.metric("Productos en catálogo", f"{n_productos:,}")
    k2.metric("Categorías", f"{n_categorias:,}")
    k3.metric("Cambios de precio", f"{n_cambios:,}")

    left, right = st.columns(2)
    with left, card():
        st.subheader("Ventas por categoría [KUSD]")
        cat = productos.groupby("category_name", as_index=False).agg(ventas=("ingresos", "sum"))
        cat["ventas_k"] = cat["ventas"] / 1000
        fig = px.treemap(cat, path=["category_name"], values="ventas_k",
                         color="ventas_k", color_continuous_scale=["#eef6fb", PRIMARY])
        fig.update_traces(hovertemplate="%{label}<br>%{value:,.1f} KUSD<extra></extra>")
        fig.update_layout(margin=dict(l=0, r=0, t=0, b=0), coloraxis_colorbar=dict(title="KUSD"))
        plot(style_fig(fig, height=320))
    with right, card():
        st.subheader("Top 15 productos por ventas [KUSD]")
        tp = (productos.sort_values("ingresos", ascending=False).head(15).copy())
        tp["ventas_k"] = tp["ingresos"] / 1000
        tp = tp.sort_values("ventas_k")
        # Plotly invierte el category_orders; lo pasamos DESCENDENTE para que
        # el de mayores ventas quede ARRIBA del todo.
        orden_desc = tp.sort_values("ventas_k", ascending=False)["product_name"].tolist()
        fig = px.bar(tp, x="ventas_k", y="product_name", orientation="h",
                     color="category_name", color_discrete_sequence=PALETTE,
                     category_orders={"product_name": orden_desc})
        fig.update_traces(hovertemplate="%{y}<br>%{x:,.1f} KUSD<extra></extra>")
        fig.update_xaxes(title="Ventas [KUSD]")
        fig.update_yaxes(title=None, tickfont=dict(size=12))
        plot(style_fig(fig, height=400, legend=True))

    left, right = st.columns(2)
    with left, card():
        st.subheader("Precio vs volumen vendido")
        fig = px.scatter(productos, x="precio_actual", y="total_unidades", color="category_name",
                         size="ingresos", hover_name="product_name",
                         custom_data=["category_name"],
                         color_discrete_sequence=PALETTE, size_max=30)
        fig.update_traces(hovertemplate="%{hovertext}<br>Categoría: %{customdata[0]}<br>"
                                        "Precio: %{x:,.2f} USD<br>%{y:,.0f} unidades<extra></extra>")
        fig.update_xaxes(title="Precio actual [USD]"); fig.update_yaxes(title="Unidades vendidas")
        plot(style_fig(fig, height=340, legend=False))
    with right, card():
        st.subheader("Cambios de precio")
        pc = productos[productos["precio_anterior"].notna()].copy()
        if pc.empty:
            st.info("No hay cambios de precio para la selección actual.")
        else:
            cols = ["product_name", "category_name", "precio_anterior", "precio_actual",
                    "pct_cambio_precio", "ventas_a_precio_nuevo"]
            cols = [c for c in cols if c in pc.columns]
            tabla = pc[cols].sort_values("pct_cambio_precio", ascending=False).copy()
            for c in ["precio_anterior", "precio_actual", "pct_cambio_precio"]:
                if c in tabla:
                    tabla[c] = tabla[c].round(1)
            st.dataframe(tabla, use_container_width=True, hide_index=True,
                         column_config={
                             "product_name": "Producto", "category_name": "Categoría",
                             "precio_anterior": "Precio anterior", "precio_actual": "Precio actual",
                             "pct_cambio_precio": st.column_config.NumberColumn("Cambio %", format="%.1f%%"),
                             "ventas_a_precio_nuevo": st.column_config.NumberColumn("Ventas a precio nuevo", format="%d")})

    # --- Tabla detalle de productos (filtrable por el panel lateral) ---
    with card():
        st.subheader("Detalle de productos")
        st.caption("Se filtra con el panel lateral. Ordenado por ventas (mayor a menor). Montos en USD.")
        det = productos.copy()
        if "ingresos" in det:
            det["ventas_k"] = (det["ingresos"] / 1000).round(2)
        for c in ["precio_actual", "precio_anterior", "pct_cambio_precio", "descuento_promedio"]:
            if c in det:
                det[c] = det[c].round(2)
        if "descuento_promedio" in det:
            det["descuento_promedio"] = (det["descuento_promedio"] * 100).round(1)
        cols = [c for c in ["product_id", "product_name", "category_name", "cant_ventas",
                            "total_unidades", "ventas_k", "precio_actual", "precio_anterior",
                            "pct_cambio_precio", "descuento_promedio"] if c in det.columns]
        det = det.sort_values("ingresos", ascending=False)[cols]
        st.dataframe(det, use_container_width=True, hide_index=True, height=320,
                     column_config={
                         "product_id": "ID", "product_name": "Producto", "category_name": "Categoría",
                         "cant_ventas": "Órdenes", "total_unidades": "Unidades",
                         "ventas_k": "Ventas [KUSD]", "precio_actual": "Precio actual",
                         "precio_anterior": "Precio anterior",
                         "pct_cambio_precio": st.column_config.NumberColumn("Cambio precio %", format="%.1f%%"),
                         "descuento_promedio": st.column_config.NumberColumn("Desc. prom. %", format="%.1f%%")})


# ---------------------------------------------------------------------
# 12. PAGINA · CALIDAD DEL DATO  (gobierno / trazabilidad)
# ---------------------------------------------------------------------
def show_quality(frames) -> None:
    cargas = frames["cargas"]
    controles = frames["controles"]
    alertas = frames["alertas"]
    logs = frames["logs"]

    section("Calidad del dato y trazabilidad",
            "Estado de cargas, controles de campo, alertas y ejecución del pipeline (DQM).")

    # --- Panel Estado de la base (movido aca desde el encabezado) ---
    estado, fecha_base, pendientes, calidad_ok = calcular_estado_base(frames)
    color_estado = ACCENT if DB_PATH.exists() else "#E5484D"
    color_alertas = "#E5484D" if pendientes else ACCENT
    st.markdown(
        f"""
        <div class="status-card" style="min-width:100%;margin-bottom:1rem;">
            <div class="label">Estado de la base</div>
            <div class="value"><span class="dot" style="background:{color_estado}"></span>{estado}
                &nbsp;·&nbsp; Actualizada: {fecha_base}</div>
            <div class="hint"><span class="dot" style="background:{color_alertas}"></span>Alertas abiertas: {pendientes}
                &nbsp;·&nbsp; Calidad OK: {fmt_decimal(calidad_ok,1)}%
                &nbsp;<span style="color:#94a3b8;">(las detecciones ya corregidas cuentan como OK)</span></div>
        </div>
        """,
        unsafe_allow_html=True,
    )

    # Diccionario estatico: que valida cada tipo de control
    DICC_CONTROLES = {
        "PK": "Clave primaria: no haya duplicados ni nulos en el identificador.",
        "FK": "Clave foránea: cada referencia exista en la tabla destino (integridad referencial).",
        "FORMATO": "El dato tenga el tipo/forma esperada (fechas, números, texto).",
        "FALTANTE": "Detecta valores ausentes (nulos) en campos obligatorios.",
        "COBERTURA": "Proporción de registros con dato presente respecto al total.",
        "CONSISTENCIA": "El dato no se contradiga consigo mismo ni entre fuentes.",
        "INTEGRIDAD": "Las relaciones entre tablas se mantengan coherentes.",
        "OUTLIER": "Detecta valores atípicos fuera del rango razonable.",
        "CORRECCION": "Registra una corrección aplicada sobre un dato detectado.",
    }

    left, right = st.columns(2)
    with left, card():
        st.subheader("Controles por tipo y decisión")
        st.caption("Fuente: DQM_CONTROL_CAMPO")
        if controles.empty:
            st.info("No hay controles en DQM_CONTROL_CAMPO.")
        else:
            cs = controles.groupby(["tipo_control", "decision"], as_index=False).agg(
                total=("control_id", "count"))
            fig = px.bar(cs, x="tipo_control", y="total", color="decision",
                         color_discrete_map=DECISION_COLORS, barmode="stack")
            fig.update_xaxes(title=None); fig.update_yaxes(title="Controles")
            plot(style_fig(fig, height=340, legend=True))
    with right, card():
        st.subheader("¿Qué valida cada control?")
        st.caption("Diccionario de referencia de los tipos de control")
        dicc_df = pd.DataFrame(
            [(k, v) for k, v in DICC_CONTROLES.items()],
            columns=["tipo", "descripcion"])
        st.dataframe(dicc_df, use_container_width=True, hide_index=True, height=340,
                     column_config={"tipo": "Tipo de control", "descripcion": "Qué verifica"})

    # --- Detalle de alertas ---
    with card():
        st.subheader("Detalle de alertas")
        st.caption("Fuente: DQM_ALERTA")
        if alertas.empty:
            st.info("No hay alertas registradas.")
        else:
            al = alertas.copy()
            al["estado"] = al["resuelta"].fillna(0).map({1: "Resuelta", 0: "Abierta"})
            cols = [c for c in ["nivel", "estado", "tabla", "script_id", "mensaje",
                                "resuelta_por", "resolucion"] if c in al.columns]
            st.dataframe(al[cols], use_container_width=True, hide_index=True,
                         column_config={
                             "nivel": "Nivel", "estado": "Estado", "tabla": "Tabla",
                             "script_id": "Detectó", "mensaje": "Problema detectado",
                             "resuelta_por": "Resolvió", "resolucion": "Resolución"})

    # --- Correcciones y decisiones de calidad ---
    with card():
        st.subheader("Correcciones y decisiones de calidad")
        st.caption("Fuente: DQM_CONTROL_CAMPO · ajustes sobre el dato y criterios de conservación, más allá de las alertas")
        if controles.empty:
            st.info("No hay controles registrados.")
        else:
            tc = controles["tipo_control"].fillna("").str.upper()
            # Correcciones: cambiaron el dato
            es_correccion = tc == "CORRECCION"
            # Decisiones sobre faltantes: campos con faltantes reales que se conservaron
            # con criterio (pct_calidad < 100). Las que estan al 100% no aportan (no falta nada).
            es_faltante_real = (tc == "FALTANTE") & (controles["pct_calidad"].fillna(100) < 100)

            sel = controles[es_correccion | es_faltante_real].copy()
            if sel.empty:
                st.info("No se registraron correcciones ni decisiones de calidad.")
            else:
                sel["tipo"] = sel["tipo_control"].fillna("").str.upper().map(
                    lambda t: "Corrección" if t == "CORRECCION" else "Decisión (faltante)")
                # Orden: primero las correcciones, luego las decisiones
                sel["_orden"] = sel["tipo"].map({"Corrección": 0, "Decisión (faltante)": 1})
                sel = sel.sort_values(["_orden", "tabla"])
                cols = [c for c in ["tipo", "tabla", "campo", "decision", "detalle"] if c in sel.columns]
                st.dataframe(sel[cols], use_container_width=True, hide_index=True,
                             column_config={
                                 "tipo": "Tipo", "tabla": "Tabla / origen", "campo": "Campo",
                                 "decision": "Decisión", "detalle": "Detalle"})
                st.markdown(
                    "<div class='small-note'><b>Corrección</b>: el dato se modificó "
                    "(ej. normalizar países, reasignar la orden huérfana). "
                    "<b>Decisión (faltante)</b>: el dato ausente se conservó con criterio "
                    "(ej. campos postales opcionales como región).</div>",
                    unsafe_allow_html=True)

    # --- Memoria de cambios SCD2 (trazabilidad de versiones) ---
    with card():
        st.subheader("Memoria de cambios (SCD2)")
        st.caption("Fuente: DWM_CLIENTE_HIST y DWM_PRODUCTO_HIST · qué cambió en la Ingesta 2 y se versionó")
        hc = frames.get("hist_cliente", pd.DataFrame()).copy()
        hp = frames.get("hist_producto", pd.DataFrame()).copy()
        partes = []
        if not hc.empty:
            hc["entidad"] = "Cliente"
            hc = hc.rename(columns={"customer_id": "id"})
            partes.append(hc)
        if not hp.empty:
            hp["entidad"] = "Producto"
            hp = hp.rename(columns={"product_id": "id"})
            partes.append(hp)
        if not partes:
            st.info("No hay cambios versionados registrados.")
        else:
            mem = pd.concat(partes, ignore_index=True)
            cols = [c for c in ["entidad", "id", "campo_modificado", "valor_anterior",
                                "valor_nuevo", "ingesta"] if c in mem.columns]
            mem = mem[cols].sort_values(["entidad", "id"])
            st.dataframe(mem, use_container_width=True, hide_index=True,
                         column_config={
                             "entidad": "Entidad", "id": "ID",
                             "campo_modificado": "Campo modificado",
                             "valor_anterior": "Valor anterior", "valor_nuevo": "Valor nuevo",
                             "ingesta": "Ingesta"})
            st.markdown(
                "<div class='small-note'>Cada fila es un atributo que cambió en un cliente o "
                "producto durante la Ingesta 2. La dimensión conserva ambas versiones (vigente "
                "e histórica); el tablero analiza siempre bajo la versión vigente.</div>",
                unsafe_allow_html=True)

    # --- Aporte de cada ingesta + % de carga por tabla ---
    def torta_ingesta(titulo, i1, i2, label1, label2):
        """Dibuja una torta Ingesta 1 vs Ingesta 2 con los valores dados."""
        st.subheader(titulo)
        dft = pd.DataFrame({
            "ingesta": [label1, label2],
            "filas": [i1, i2],
        })
        fig = px.pie(dft, names="ingesta", values="filas", hole=0.5,
                     color="ingesta",
                     color_discrete_map={label1: PRIMARY, label2: ACCENT})
        fig.update_traces(textposition="outside", texttemplate="%{label}<br>%{value} (%{percent})",
                          hovertemplate="%{label}<br>%{value} filas (%{percent})<extra></extra>",
                          sort=False)
        plot(style_fig(fig, height=300, legend=False))

    # Valores reales de aporte por ingesta (de DQM_DWA_CARGA)
    fv = cargas[cargas["tabla_dwa"] == "DWA_FACT_VENTAS"]
    fact_i1 = int(fv[fv["ingesta"] == 1]["filas_cargadas"].sum())
    fact_i2 = int(fv[fv["ingesta"] == 2]["filas_cargadas"].sum())

    ord_i1 = int(cargas[(cargas["tabla_dwa"] == "DWA_DIM_ORDEN") & (cargas["ingesta"] == 1)]["filas_cargadas"].sum())
    ord_i2 = int(cargas[(cargas["tabla_dwa"] == "DWA_DIM_ORDEN") & (cargas["ingesta"] == 2)]["filas_cargadas"].sum())

    cli_i1 = int(cargas[cargas["tabla_dwa"] == "DWA_DIM_CLIENTE"]["filas_cargadas"].sum())
    cli_i2 = int(cargas[cargas["tabla_dwa"] == "DWA_DIM_CLIENTE (SCD2)"]["filas_cargadas"].sum())

    prod_i1 = int(cargas[cargas["tabla_dwa"] == "DWA_DIM_PRODUCTO"]["filas_cargadas"].sum())
    prod_i2 = int(cargas[cargas["tabla_dwa"] == "DWA_DIM_PRODUCTO (SCD2)"]["filas_cargadas"].sum())

    # Fila superior: torta de FACT_VENTAS (izq) + % de carga por tabla (der)
    left, right = st.columns([2, 3])
    with left, card():
        if cargas.empty:
            st.info("No hay registros de carga.")
        else:
            torta_ingesta("Ventas (FACT) por ingesta", fact_i1, fact_i2,
                          "Ingesta 1 (carga inicial)", "Ingesta 2 (altas)")
            st.caption("Líneas de venta aportadas por cada ingesta · Fuente: DQM_DWA_CARGA")
    with right, card():
        st.subheader("% de carga por tabla del DWA")
        st.caption("Fuente: DQM_DWA_CARGA · ordenado por orden de carga (flujo del pipeline)")
        if cargas.empty:
            st.info("No hay registros en DQM_DWA_CARGA.")
        else:
            # Agrupamos por tabla (una tabla puede cargarse en 2 ingestas) sumando filas,
            # y conservamos el orden de carga usando el carga_id minimo de cada tabla.
            cg = (cargas.groupby("tabla_dwa", as_index=False)
                  .agg(filas_origen=("filas_origen", "sum"),
                       filas_cargadas=("filas_cargadas", "sum"),
                       orden=("carga_id", "min"),
                       resultado=("resultado", lambda s: "ERROR" if (s == "ERROR").any() else "EXITO")))
            cg["pct_real"] = (100.0 * cg["filas_cargadas"] /
                              cg["filas_origen"].replace(0, pd.NA)).round(1)
            cg["pct_grafico"] = cg["pct_real"].clip(upper=100)
            cg = cg.sort_values("orden")
            # Plotly invierte el category_orders: lo pasamos en orden de carga para
            # que la primera tabla cargada quede arriba.
            orden_desc = cg["tabla_dwa"].tolist()
            fig = px.bar(cg, x="pct_grafico", y="tabla_dwa", orientation="h",
                         color="resultado", custom_data=["pct_real", "filas_cargadas", "filas_origen"],
                         color_discrete_map={"EXITO": ACCENT, "ERROR": "#E5484D"},
                         category_orders={"tabla_dwa": orden_desc})
            fig.update_traces(hovertemplate="%{y}<br>%{customdata[1]}/%{customdata[2]} filas "
                                            "· %{customdata[0]:.1f}%<extra></extra>")
            fig.update_xaxes(title="% carga", range=[0, 105]); fig.update_yaxes(title=None)
            plot(style_fig(fig, height=440, legend=True))

    # Fila inferior: 3 tortas (Órdenes, Clientes, Productos)
    c1, c2, c3 = st.columns(3)
    with c1, card():
        torta_ingesta("Órdenes por ingesta", ord_i1, ord_i2,
                      "Ingesta 1", "Ingesta 2 (altas)")
        st.caption("Órdenes nuevas en la Ingesta 2")
    with c2, card():
        torta_ingesta("Clientes por ingesta", cli_i1, cli_i2,
                      "Ingesta 1 (base)", "Ingesta 2 (versiones SCD2)")
        st.caption("La Ingesta 2 versiona clientes (no agrega nuevos)")
    with c3, card():
        torta_ingesta("Productos por ingesta", prod_i1, prod_i2,
                      "Ingesta 1 (base)", "Ingesta 2 (versiones SCD2)")
        st.caption("La Ingesta 2 versiona productos (no agrega nuevos)")

    # --- Ejecuciones del pipeline (todas) ---
    with card():
        st.subheader("Ejecuciones del pipeline")
        st.caption("Fuente: DQM_LOG_EJECUCION · en orden de ejecución")
        if logs.empty:
            st.info("No hay logs de ejecución.")
        else:
            cols = [c for c in ["log_id", "script_id", "fecha_inicio", "resultado",
                                "filas_afectadas", "mensaje"] if c in logs.columns]
            # Ordenamos por log_id (secuencial = orden real de ejecucion). Ordenar por
            # fecha como texto fallaba porque los scripts Python (S12, S30) la guardan
            # en formato ISO con "T" y microsegundos, distinto a los scripts SQL.
            orden_col = "log_id" if "log_id" in logs.columns else "fecha_inicio"
            lg = logs.sort_values(orden_col)[cols].copy()
            if "fecha_inicio" in lg:
                lg["fecha_inicio"] = lg["fecha_inicio"].dt.strftime("%Y-%m-%d %H:%M")
                lg["fecha_inicio"] = lg["fecha_inicio"].fillna("—")
            if "log_id" in lg:
                lg = lg.drop(columns=["log_id"])
            st.dataframe(lg, use_container_width=True, hide_index=True, height=320,
                         column_config={
                             "script_id": "Script", "fecha_inicio": "Inicio",
                             "resultado": "Resultado", "filas_afectadas": "Filas",
                             "mensaje": "Mensaje"})

    # --- Inventario de scripts ---
    with card():
        st.subheader("Inventario de scripts del pipeline")
        st.caption("Fuente: DQM_INVENTARIO_SCRIPTS")
        inventario = frames.get("inventario", pd.DataFrame())
        if inventario.empty:
            st.info("No hay inventario de scripts registrado.")
        else:
            cols = [c for c in ["orden", "etapa", "script_id", "nombre_archivo", "descripcion"]
                    if c in inventario.columns]
            inv = inventario.sort_values("orden")[cols] if "orden" in inventario else inventario[cols]
            st.dataframe(inv, use_container_width=True, hide_index=True, height=320,
                         column_config={
                             "orden": "#", "etapa": "Etapa", "script_id": "ID",
                             "nombre_archivo": "Archivo", "descripcion": "Descripción"})


# ---------------------------------------------------------------------
# 13. MAIN
# ---------------------------------------------------------------------
def main() -> None:
    st.markdown(CSS, unsafe_allow_html=True)

    if not DB_PATH.exists():
        st.error(
            f"No encuentro la base en `{DB_PATH}`. Ejecutá primero el pipeline "
            "o definí la variable de entorno NORTHWIND_DB con la ruta al .db."
        )
        st.stop()

    frames = normalize_frames(load_all_data())
    filters = sidebar_filters(frames)

    page = filters["page"]

    # Al cambiar de pagina, limpiar las selecciones de cross-filtering para que
    # no queden filtros "fantasma" activos de una pagina que ya no se ve.
    if st.session_state.get("_xf_last_page") != page:
        for k in ("xf_sel_paises", "xf_sel_vendedor", "xf_sel_segmento", "xf_sel_categoria"):
            st.session_state.pop(k, None)
        st.session_state["_xf_last_page"] = page

    if page == "Resumen":
        show_summary(frames, filters)
    elif page == "Ventas":
        show_sales(frames, filters)
    elif page == "Clientes":
        show_clients(frames, filters)
    elif page == "Productos":
        show_products(frames, filters)
    else:
        show_quality(frames)

    st.markdown(
        "<div class='small-note' style='margin-top:1.5rem;text-align:center;line-height:1.6'>"
        "Maestría en Ciencia de Datos Cohorte 25-26, Universidad Austral. "
        "Asignatura Introducción a DataWarehousing.<br>"
        "Grupo 8: Alé, Farfán, Garrido, Martina, Pereyra Huertas<br>"
        "Vista ejecutiva construida sobre los productos de datos publicados "
        "(DP01_VENTAS, DP02_CLIENTES, DP03_PRODUCTOS) y los controles del DQM. "
        "Pensado para lectura en escritorio y smartphone.</div>",
        unsafe_allow_html=True,
    )


if __name__ == "__main__":
    # Este script es SOLO el tablero. Se ejecuta siempre con Streamlit:
    #   streamlit run scripts/04_publicacion/S44_streamlit_app.py
    #
    # La orquestacion del pipeline (construir la base y, opcionalmente, abrir
    # este tablero al final) vive en run_pipeline.py, en la raiz del proyecto.
    #
    # Si se intenta correr con "python S44_streamlit_app.py" (sin Streamlit),
    # avisamos como hacerlo bien en lugar de fallar silenciosamente.
    import sys
    import traceback

    _in_streamlit = any(
        "streamlit" in (f.filename or "").lower()
        for f in traceback.extract_stack()[:-1]
    )

    if _in_streamlit:
        main()
    else:
        print("Este script es el tablero y se abre con Streamlit, no con Python directo.")
        print("Ejecutá:")
        print("  streamlit run scripts/04_publicacion/S44_streamlit_app.py")
        print("\nO bien corré todo el pipeline (que al final abre el tablero):")
        print("  python run_pipeline.py")
        sys.exit(1)
