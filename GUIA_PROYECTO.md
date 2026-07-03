# Guía del Proyecto: Northwind DWA (Data Warehouse Analítico)

## ¿Qué se construyó?

Se armó una **base de datos analítica** (Data Warehouse) a partir de los datos de Northwind,
usando **SQLite** como motor. El proyecto transforma datos crudos en CSV hacia un modelo
dimensional limpio y enriquecido, que se explota con un **tablero interactivo en Streamlit**.

El pipeline tiene **4 etapas** y **29 pasos** que se ejecutan en orden: **25 scripts SQL**
más **4 scripts Python** (`S12_load_csv.py` para Ingesta 1, `S30_load_ingesta2_txt.py` para
Ingesta 2, `S43_generate_der.py` que genera los diagramas DER, y `S44_streamlit_app.py` que
es el tablero de explotación). Todo el pipeline se puede correr de una sola vez con el
orquestador **`run_pipeline.py`** (en la raíz del proyecto), que además abre el tablero al final.

> **Estado de avance (actualizado):** las Etapas **00 (Inicialización)**, **01 (Adquisición)**,
> **02 (Ingeniería)**, **03 (Actualización)** y **04 (Publicación)** están **escritas, ejecutadas
> y persistidas** en `db/northwind_dwa.db`. Esto cubre los puntos 1 a 13 de la consigna
> (adquisición + modelado + carga inicial + actualización con Ingesta 2 + las dos tablas externas
> + los productos de datos + la explotación con el tablero). El tablero de Streamlit (S44) cubre
> tanto el punto 13a (visualización del producto de datos) como el 13b (navegación del DQM).
> En la base, el log (`DQM_LOG_EJECUCION`) registra `S00`→`S44` en `EXITO`.

---

## Estructura de carpetas

```
northwind-dwa/
│
├── db/                          ← contiene northwind_dwa.db (ya creada, con sqlite3 directo)
│
├── data/
│   ├── ingesta1/                ← los CSV originales de Northwind
│   │   ├── categories.csv
│   │   ├── customers.csv
│   │   ├── employees.csv
│   │   ├── suppliers.csv
│   │   ├── products.csv
│   │   ├── shippers.csv
│   │   ├── orders.csv
│   │   ├── order_details.csv
│   │   ├── territories.csv
│   │   ├── regions.csv
│   │   └── employee_territories.csv
│   │
│   └── ingesta2/                        ← actualizaciones y enriquecimiento
│       ├── orders - novedades.csv       ← órdenes nuevas o modificadas
│       ├── order_details - novedades.csv← líneas de órdenes nuevas o modificadas
│       ├── customers - novedades.csv    ← clientes nuevos o modificados
│       ├── products - novedades.csv     ← productos nuevos o modificados
│       ├── world-data-2023.csv          ← datos socioeconómicos por país
│       └── customers_score.csv          ← score de lealtad por cliente
│
└── scripts/
    ├── 00_init/                 ← inicialización de la base
    ├── 01_adquisicion/          ← carga y validación de datos crudos (incluye el loader S12_load_csv.py)
    ├── 02_ingenieria/           ← construcción del modelo dimensional
    ├── 03_actualizacion/        ← segunda ingesta y enriquecimiento
    └── 04_publicacion/          ← productos de datos finales + diagramas DER + tablero Streamlit
```

> En la raíz del proyecto está **`run_pipeline.py`** (orquestador que corre todo el pipeline y abre el tablero). Al correr `S43` se genera además una carpeta `docs/` con los diagramas DER (subcarpeta `mermaid/` con los Mermaid, subcarpeta `png/` con los PNG), los diagramas de linaje de datos de los productos (subcarpeta `linaje/` con SVG), y un `.md` combinado suelto en la raíz de `docs/`.

---

## Las capas de la base de datos

Todas las tablas viven en **un solo archivo `.db`** pero se diferencian por prefijo:

| Prefijo | Nombre       | Para qué sirve                                      |
|---------|--------------|-----------------------------------------------------|
| `TXT_`  | Raw / Crudo  | Datos cargados tal cual del CSV, todo texto         |
| `TMP_`  | Tipado       | Mismos datos pero con tipos correctos (INT, REAL)   |
| `DWA_`  | Dimensional  | Modelo estrella: dimensiones + tabla de hechos      |
| `DWM_`  | Memoria      | Historial de cambios (quién cambió qué y cuándo)   |
| `DQM_`  | Calidad      | Logs, alertas y controles de calidad del proceso    |
| `MET_`  | Metadatos    | Documentación de tablas, campos y procesos ETL      |
| `DP0x_` | Productos    | Tablas finales para el tablero (ventas, clientes)  |

---

## Cómo ejecutar el proyecto (paso a paso)

### PASO 1 — Crear la base de datos vacía

> ✅ **Ya creada.** El archivo `.db` se generó directo con `sqlite3` (el archivo se crea solo al apuntar `sqlite3` a una ruta que no existe y ejecutar el primer comando) — no hizo falta abrir SQLiteStudio. Si preferís el camino visual, podés hacerlo igual así:

1. Abrí **SQLiteStudio**
2. Menú: Database → Add a database → Create new database
3. Guardala como `northwind-dwa/db/northwind_dwa.db`

---

### PASO 2 — Inicialización (ejecutar en SQLiteStudio)

> ✅ **Ya escritos y ejecutados.** `S00` y `S01` se redactaron y corrieron directo con `sqlite3` sobre el `.db` (no hizo falta abrir SQLiteStudio).
>
> `S00` quedó como el punto de partida de **toda** la infraestructura: crea (con `CREATE TABLE IF NOT EXISTS`, así que es repetible sin romper nada) las **12 tablas `TXT_`** de Ingesta 1 -- mismas columnas, tipos, PK y FK que ya tenía `northwind_dwa.db` -- más las **5 tablas `DQM_`**. De este modo, si alguna vez hay que reconstruir el pipeline desde una base vacía, alcanza con correr `S00` y después cargar los CSV (PASO 3 / `S12`): no hace falta ninguna herramienta visual para crear tablas a mano.

Si querés volver a ejecutarlos manualmente desde SQLiteStudio, abrí cada script y corré con F9 o el botón "Run":

```
scripts/00_init/S00_create_infrastructure.sql   ← crea las 12 tablas TXT_ (capa cruda, calcadas del DER) + 5 tablas DQM_ (inventario, log, controles, perfilado, alertas)
scripts/00_init/S01_populate_inventory.sql       ← registra los 29 pasos del pipeline en el inventario
```

---

### PASO 3 — Cargar los CSV de Ingesta 1 (ejecutar en Terminal) — paso `S12` del pipeline

> ✅ **Ya escrito y ejecutado para Ingesta 1.** El loader ahora vive en `scripts/01_adquisicion/S12_load_csv.py` (antes estaba en `loaders/load_csv.py`). Es el **paso `S12`** de la etapa de Adquisición: baja los CSV de `data/ingesta1/` a las tablas `TXT_`, detecta el delimitador (`,` o `;` — `customers.csv` usa `;`) y queda **registrado en el inventario** (`DQM_INVENTARIO_SCRIPTS`) y en el **log** (`DQM_LOG_EJECUCION`, con `script_id = 'S12'`). Carga **solo Ingesta 1**: si se lo invoca con `--ingesta 2` sale con un mensaje que redirige a `S30` (la carga de Ingesta 2 vive en la Etapa 3).
>
> Las **12 tablas `TXT_` de Ingesta 1 ya las crea `S00_create_infrastructure.sql`** (PASO 2) con su estructura definitiva (columnas en snake_case, tipos, PK y FK del DER). `S12_load_csv.py` detecta que esas tablas ya existen y carga los datos **respetando sus columnas reales y por posición** (el header del CSV solo define el orden, no los nombres de columna -- por eso no importa que vengan en camelCase como `categoryID`). `S12` se usa **solo para Ingesta 1**; la carga de Ingesta 2 la hace `S30` en la Etapa 3 (ver PASO 6).
>
> Acepta `--ingesta 1` (valor por defecto) y `--db`. La ruta de los CSV (`data/ingesta1`) se resuelve respecto de la raíz del proyecto (dos niveles arriba del script), así que el loader funciona **sin importar el directorio de trabajo** desde donde se lo invoque. La corrida cargó los 11 CSV disponibles -- 3.311 filas en total -- en sus 11 tablas correspondientes (`S12` → EXITO). La doceava tabla, `TXT_US_STATES`, queda creada por `S00` pero vacía: no hay un CSV de origen para ella en `data/ingesta1/`.

Para repetir la carga de Ingesta 1, corré el loader Python **desde la raíz del proyecto**:

```bash
cd northwind-dwa
python scripts/01_adquisicion/S12_load_csv.py --ingesta 1 --db db/northwind_dwa.db
```
Opción con ruta completa al intérprete:

```bash
cd northwind-dwa
C:\Users\corebi\anaconda3\python.exe scripts/01_adquisicion/S12_load_csv.py --ingesta 1 --db db/northwind_dwa.db
```

> Si no tenés Python instalado: no requiere librerías extra, solo Python 3.

---

### PASO 4 — Adquisición: crear tablas y validar (SQLiteStudio)

> ✅ **Ya escritos y ejecutados** (corridos directo con `sqlite3` sobre el `.db`, igual que el PASO 2 — si querés repetirlos manualmente desde SQLiteStudio, abrí cada script y corré con F9).
>
> Nota: las tablas `TXT_` ya las crea **`S00_create_infrastructure.sql`** en el PASO 2 (12 en total, calcadas del DER), así que `S10` no las crea — las **verifica** una por una y deja una alerta crítica si falta alguna. La carga de los CSV a esas tablas `TXT_` es el paso **`S12`** (loader Python, ver PASO 3). Las 8 tablas `TMP_` cubren `categories, suppliers, shippers, customers, employees, products, orders, order_details`; quedan afuera (solo como respaldo en `TXT_`) `regions`, `territories`, `employee_territories` y `us_states`, que son geografía/organización interna y no se usan en el modelo DWA.
>
> **Por qué `suppliers` entra a TMP aunque NO vaya al DWA:** TMP y DWA responden a preguntas distintas. TMP es la zona de *staging validado* (entidades de negocio con tipos, PK/FK e integridad referencial chequeada), mientras que el DWA es la capa *dimensional*, donde se elige solo lo relevante para el caso de negocio. `products` tiene una FK a `suppliers` (`supplier_id`), así que para validar correctamente esa relación en `S17` necesitamos `suppliers` tipada y con PK en TMP — sacarla dejaría una FK sin poder validar. En cambio, al modelar el DWA (caso de negocio = análisis de ventas) el proveedor del producto no aporta a las preguntas de ventas, por lo que `suppliers` **no se promueve a dimensión** (consigna pto 21). El embudo es: **TXT (12, crudo) → TMP (8 entidades de negocio validadas) → DWA (solo las dimensiones del caso de ventas)**.

```
scripts/01_adquisicion/S10_create_txt_tables.sql    ← verifica que existan las 12 tablas TXT_ (creadas por S00)
scripts/01_adquisicion/S11_create_tmp_tables.sql    ← crea las 8 tablas TMP_ con tipos y PK/FK
scripts/01_adquisicion/S12_load_csv.py              ← (Python) baja los CSV de Ingesta 1 a las tablas TXT_  [ver PASO 3]
scripts/01_adquisicion/S13_validate_txt_format.sql  ← valida formato/tipo campo a campo en TXT_ (umbral 95%)
scripts/01_adquisicion/S14_validate_pk.sql          ← valida que no haya duplicados de PK (umbral 100%)
scripts/01_adquisicion/S15_profiling.sql            ← perfila (totales, nulos, distintos, min/max) + detecta OUTLIERS (IQR) + clasifica FALTANTES (esperado/problemático)
scripts/01_adquisicion/S16_txt_to_tmp.sql           ← copia TXT_ → TMP_ con CAST y conversión de 'NULL' a NULL real
scripts/01_adquisicion/S17_validate_referential.sql ← valida 8 relaciones FK sin huérfanos (umbral 100%)
```

> Orden lógico de la etapa: primero se verifican/crean las estructuras (`S10`, `S11`), después se **bajan los CSV** con `S12`, y recién entonces corren las validaciones sobre datos reales (`S13`–`S17`).

> **Controles de calidad de Ingesta 1 (consigna pto 3.f "outliers, faltantes").** `S15` no solo perfila: también deja persistido en el DQM lo siguiente, sin frenar el pipeline (los valores se conservan, las decisiones quedan documentadas):
> - **Outliers** por método IQR sobre los campos numéricos clave (`unit_price`, `quantity`, `freight`): 98 + 87 + 66 + 4 detectados. Son valores extremos **legítimos** (productos premium, pedidos mayoristas, fletes lejanos), no errores, por lo que se conservan (`decision = ACEPTAR`) con su explicación en el detalle.
> - **Faltantes clasificados** en `DQM_CONTROL_CAMPO`: *esperados* (nullable con sentido de negocio, como `shipped_date` en órdenes no despachadas → ACEPTAR con explicación) vs *problemáticos* (campos obligatorios como `customer_id`, `order_id`, `quantity` → RECHAZAR si aparecieran; los datos dan 0).

---

### PASO 5 — Ingeniería: construir el modelo dimensional (SQLiteStudio)

> ✅ **Ya escritos y ejecutados** (corridos directo con `sqlite3` sobre el `.db`, igual que los PASOS 2 y 4 — si querés repetirlos manualmente desde SQLiteStudio, abrí cada script y corré con F9). Los 7 scripts cubren los puntos 5 a 8 de la consigna: soporte de Metadata, modelo dimensional documentado, capa de Memoria, capa de Enriquecimiento, extensión del DQM para procesos del DWA y la carga inicial con compuerta de calidad.
>
> Estado verificado en la base: `MET_TABLA` documenta 37 entidades, `MET_CAMPO` 46 campos clave y `MET_PROCESO` los 27 procesos del pipeline. El modelo estrella quedó cargado desde Ingesta 1 — **2.155** filas en `DWA_FACT_VENTAS`, 91 clientes, 77 productos, 9 empleados, 6 transportistas, 22 países, 830 órdenes y 480 fechas. Las tablas de memoria (`DWM_CLIENTE_HIST`, `DWM_PRODUCTO_HIST`) quedan **vacías a propósito**: se pueblan en la Etapa 3 cuando Ingesta 2 traiga modificaciones. Las columnas de enriquecimiento (`score`, `segmento`, `pais_pib`, `capital`, `poblacion`) se crean ahora pero quedan en `NULL` hasta que las cargue la Etapa 3 (`S35`/`S36`).

> **Nota sobre re-ejecución:** `S22` agrega la columna `dias_entrega` a `DWA_DIM_ORDEN`. Como `S22` usa `CREATE TABLE IF NOT EXISTS`, si la tabla ya existe de una corrida anterior **no** se le agregará la columna automáticamente. Por eso, si actualizás estos scripts sobre una base ya creada, lo más limpio es **reconstruir desde cero** (volver a correr `S00` → … → `S26`, luego la Etapa 3). Alternativamente, un `ALTER TABLE DWA_DIM_ORDEN ADD COLUMN dias_entrega INTEGER` antes de `S26`.

```
scripts/02_ingenieria/S21_populate_metadata.sql  ← documenta entidades, campos clave y procesos ETL (re-ejecutable: limpia MET_ antes de cargar)
scripts/02_ingenieria/S22_create_dwa_model.sql   ← crea el modelo estrella: 7 dimensiones (incl. DIM_ORDEN degenerada) + DWA_FACT_VENTAS
scripts/02_ingenieria/S23_create_dwm_memory.sql  ← crea las 2 tablas de historial SCD2 (vacías hasta Etapa 3)
scripts/02_ingenieria/S24_create_enrichment.sql  ← crea 3 vistas analíticas para los tableros (re-ejecutable: DROP VIEW antes de CREATE)
scripts/02_ingenieria/S25_create_dqm_full.sql    ← agrega DQM_DWA_CARGA + vistas VW_DQM_RESUMEN y VW_DWA_RESUMEN
scripts/02_ingenieria/S26_initial_load.sql       ← carga inicial TMP_ → dimensiones + fact, con compuerta de calidad (re-ejecutable: vacía el DWA antes de recargar)
```

> **Decisiones de modelado** (consigna pto 21, "no es necesario pasar todos los atributos"): el grain de la fact es una fila por línea de orden (`order_id × product_id`); las dimensiones usan clave subrogada (SK) autoincremental y conservan la clave natural (NK) del origen; `DIM_CLIENTE` y `DIM_PRODUCTO` quedan preparadas para SCD tipo 2 (columnas `vigente` / `fecha_desde` / `fecha_hasta`); `DIM_ORDEN` es degenerada. `suppliers` queda fuera del DWA por no aportar al caso de negocio de ventas (aunque sí pasa por TMP para validar la FK de `products`, ver PASO 4); `regions`, `territories` y `employee_territories` quedan fuera ya desde TMP (geografía/organización interna).
>
> **Datos derivados (enriquecimiento) que nacen en esta etapa.** El modelo incluye métricas calculadas a partir de otros campos (consigna pto 6, "capa de Enriquecimiento — datos derivados"): en la fact, `monto_bruto` (= precio × unidades) y `monto_neto` (= bruto × (1 − descuento)); y en `DIM_ORDEN`, **`dias_entrega`** (= `shipped_date` − `order_date`, en días; `NULL` si la orden aún no fue despachada). Las tres se calculan en la carga inicial (`S26`) y luego, para las novedades de Ingesta 2, en `S32`. `dias_entrega` habilita análisis de velocidad de despacho en los tableros.
>
> **Compuerta de calidad en S26** (consigna pto 8c, "siempre y cuando se superen los umbrales"): cada `INSERT` solo corre si NO hay ningún control con decisión `RECHAZAR` para Ingesta 1 en `DQM_CONTROL_CAMPO`. Si lo hubiera, la carga se aborta (tablas vacías), se registra una alerta crítica en `DQM_ALERTA` y el log queda en `ERROR`. Cada entidad cargada deja huella en `DQM_DWA_CARGA` (filas de origen vs. cargadas, % y resultado).
>
> Orden lógico de la etapa: primero la metadata (`S20`, `S21`), después las estructuras del DWA, memoria y enriquecimiento (`S22`–`S25`), y al final la carga inicial (`S26`).

---

### PASO 6 — Cargar los CSV de Ingesta 2 (Terminal)

> La carga de Ingesta 2 la hace **`S30_load_ingesta2_txt.py`** (primer paso de la Etapa 3), no `S12`. Es un loader propio porque los CSV de Ingesta 2 tienen nombres con espacios (`customers - novedades.csv`, etc.) que generarían tablas inválidas; `S30` usa un mapeo explícito a nombres limpios (`TXT_CUSTOMERS_NOV`, `TXT_ORDERS_NOV`, `TXT_SCORE`, `TXT_WORLD_DATA`…) y sanitiza las columnas a snake_case. Se corre desde la raíz del proyecto:

```bash
cd northwind-dwa
python scripts/03_actualizacion/S30_load_ingesta2_txt.py --db db/northwind_dwa.db
```

> `S30` recrea sus tablas en cada corrida (por defecto), así que la Etapa 3 se puede re-ejecutar limpia. Ver el detalle de toda la Etapa 3 en el PASO 7.

---

### PASO 7 — Actualización: aplicar Ingesta 2

> ✅ **Ya escritos, ejecutados y verificados.** Los 7 scripts cubren los puntos 9 a 11 de la consigna: altas/bajas/modificaciones con orden de prevalencia, historial en la Memoria, actualización del enriquecimiento, y la incorporación de las dos tablas externas (world-data y customer_score).
>
> **`S30` es un loader Python** (como `S12`), no SQL: baja los CSV de Ingesta 2 a tablas TXT con **nombres limpios** (`TXT_CUSTOMERS_NOV`, `TXT_ORDERS_NOV`, `TXT_ORDER_DETAILS_NOV`, `TXT_PRODUCTS_NOV`, `TXT_SCORE`, `TXT_WORLD_DATA`), sanitizando las columnas a snake_case para que coincidan con la convención de Ingesta 1. Se corre desde la raíz del proyecto:
> ```bash
> python scripts/03_actualizacion/S30_load_ingesta2_txt.py --db db/northwind_dwa.db
> ```
> Los demás (`S31`–`S36`) son SQL que se ejecutan en orden desde SQLiteStudio (F9).

```
scripts/03_actualizacion/S30_load_ingesta2_txt.py   ← (Python) baja los CSV de Ingesta 2 a TXT_ con nombres limpios
scripts/03_actualizacion/S31_validate_ingesta2.sql  ← valida Ingesta 2 (6 tipos de control, ver abajo)
scripts/03_actualizacion/S32_update_dwa.sql         ← aplica al DWA: resuelve huérfana, normaliza países, SCD2, altas
scripts/03_actualizacion/S33_update_memory.sql      ← puebla la Memoria DWM_ (historial campo-a-campo)
scripts/03_actualizacion/S34_update_enrichment.sql  ← verifica consistencia de derivados (montos, dias_entrega)
scripts/03_actualizacion/S35_add_world_data.sql     ← incorpora world-data (PIB, capital, población)
scripts/03_actualizacion/S36_add_customer_score.sql ← incorpora score y deriva el segmento
```

**Qué trae Ingesta 2 y cómo se procesa** (resultados verificados sobre la base):

- **6 órdenes nuevas** (11078–11083) + 14 líneas de detalle → altas en `DWA_DIM_ORDEN` y `DWA_FACT_VENTAS` (la fact pasa de 2.155 a **2.169** líneas).
- **2 clientes modificados** (ALFKI: nombre y ciudad; ANATR: ciudad) y **3 productos** con cambio de precio (6, 7, 12) → versionado **SCD tipo 2** en `S32` (la versión vieja queda `vigente=0` con `fecha_hasta`; la nueva `vigente=1`). Quedan **2 clientes y 3 productos históricos**.
- **world-data-2023** → PIB en `DIM_CLIENTE` (91/91 clientes) y capital + población en `DIM_GEOGRAFIA` (21/21 países).
- **customers_score** → `score` (82/91) y `segmento` derivado: **18 ALTO, 47 MEDIO, 17 BAJO, 9 SIN_DATOS**.

**Tres inconsistencias de los datos que el pipeline detecta y resuelve** (todas con huella en el DQM):

1. **Orden huérfana 11078**: viene con `customer_id = 'XXXXX'` (inexistente). `S31` la detecta (control INTEGRIDAD); `S32` la **reasigna a `OLDWO`** (Old World Delicatessen) por coincidencia de `ship_name` + `ship_city`, en lugar de descartarla (consigna pto 9e). 
2. **Países con nombres distintos** entre el DWA y world-data (`USA`/`United States`, `UK`, `Ireland`, `MX`): `S31` lo mide (control COBERTURA) y `S32` los **normaliza** a los nombres completos como corrección de calidad **SCD tipo 1** (UPDATE sin versionar, porque es estandarización de formato, no cambio de negocio). La normalización se aplica de forma uniforme a los tres lugares donde aparece el país — `DIM_CLIENTE.cliente_pais`, `DIM_ORDEN.ship_country` y `DIM_GEOGRAFIA.pais` — para que un mismo país no quede escrito de dos formas distintas en el DWA. Gracias a esto, el enriquecimiento de `S35` cubre el 100% de los clientes.
3. **Conflicto de score (MEREP)**: aparece dos veces con valores contradictorios (4 y 0). Al ser extremos opuestos no desempatables, `S36` lo trata como **`SIN_DATOS`** (no inventa un valor) y lo documenta en `DQM_CONTROL_CAMPO` como una fila de tipo `CORRECCION` (decisión `ACEPTAR`), siguiendo el mismo patrón que las otras resoluciones (orden huérfana, normalización de países, capital de Brasil). Se distingue de los 8 clientes que simplemente no tienen score.

> **Trazabilidad de la calidad — patrón detección → corrección.** El DQM cuenta la historia completa de cada problema en dos lugares complementarios:
> - **`DQM_CONTROL_CAMPO`** registra cada control como una *medición*: las **detecciones** quedan con decisión `RECHAZAR` (lo que `S31` encontró: PK duplicada, integridad rota, score contradictorio) y las **correcciones** con tipo `CORRECCION` / decisión `ACEPTAR` (cómo se resolvió cada una). Las filas de detección no se modifican: son el registro fiel de lo que se midió.
> - **`DQM_ALERTA`** hace el *seguimiento*: cada alerta abierta por `S31` se cierra cuando el problema se resuelve, dejando `resuelta = 1` y registrando en `resuelta_por` qué script la resolvió y en `resolucion` cómo y cuándo. Así el tablero de calidad puede mostrar "detectados vs. resueltos" con trazabilidad completa.

**Los 6 tipos de control de calidad que persiste `S31`** (consigna pto 9b, simetría con Ingesta 1): FORMATO, PK, INTEGRIDAD, COBERTURA (de países), FALTANTE (esperado/problemático) y CONSISTENCIA (conflicto de score). Outliers también, por IQR.

**Decisión de alcance ante errores** (consigna pto 9d): se optó por **corrección in situ** (resolver lo recuperable) en lugar de una compuerta de bloqueo como la de la carga inicial. En una actualización incremental los errores se corrigen caso por caso; todo queda con huella en el DQM.

> **La Memoria registra solo modificaciones, no altas.** `DWM_CLIENTE_HIST` y `DWM_PRODUCTO_HIST` guardan el historial campo-a-campo de lo que **cambió** (3 cambios de cliente + 3 de producto). Los datos *nuevos* (órdenes, líneas) no van a Memoria: su primera aparición ya queda en el DWA con su fecha. Tampoco se registran las normalizaciones de país (Tipo 1), porque no son cambios de negocio.

---

### PASO 8 — Publicación: crear los productos de datos (SQLiteStudio)

> ✅ **Ya escritos, ejecutados y verificados.** Los 3 scripts crean los productos de datos (consigna pto 12). Cada uno genera una **tabla física** `DP0x_` (con `DROP TABLE` + `CREATE TABLE AS`, por lo que son re-ejecutables), deja huella en el DQM (`DQM_DWA_CARGA`) y se auto-documenta en la Metadata (`MET_TABLA`).

```
scripts/04_publicacion/S40_create_dp_ventas.sql     ← crea DP01_VENTAS (grain línea de venta, dimensiones unidas)
scripts/04_publicacion/S41_create_dp_clientes.sql   ← crea DP02_CLIENTES (perfil por cliente con enriquecimiento Ingesta 2)
scripts/04_publicacion/S42_create_dp_productos.sql  ← crea DP03_PRODUCTOS (catálogo, ranking y seguimiento de cambio de precio)
scripts/04_publicacion/S43_generate_der.py          ← (Python) genera los DER de las 4 capas + el linaje de datos de los DP, desde el esquema vivo (carpeta docs/)
scripts/04_publicacion/S44_streamlit_app.py         ← (Python) tablero interactivo en Streamlit (ventas, clientes, productos y calidad/DQM)
```

> **Por qué tablas físicas y no vistas:** un producto de datos "publicado" se materializa (es la práctica estándar en un DWA y permite registrar en el DQM cuántas filas se generaron). El tablero las consume directo, sin recalcular joins en cada interacción. Como se generan al final del pipeline (después de Ingesta 2), los datos ya son los definitivos; si el DWA cambia, se regeneran volviendo a correr el script.

> **Los tres productos de datos** (tres niveles de análisis complementarios, sin solapamiento):
> - **DP01_VENTAS** (grain: línea de venta) — la tabla ancha central. Incluye `cliente_segmento` y `dias_entrega` (campos de Ingesta 2 / derivados, pto 12d).
> - **DP02_CLIENTES** (grain: cliente vigente) — perfil con todo el enriquecimiento de Ingesta 2 (score, segmento, PIB, capital, población) + métricas de compra agregadas. Incluye a los clientes sin compras (métricas en 0).
> - **DP03_PRODUCTOS** (grain: producto vigente) — rendimiento del catálogo con ranking por ingresos y seguimiento del cambio de precio (precio anterior → actual, % de cambio). El campo `ventas_a_precio_nuevo` hoy es 0 para los 3 productos que cambiaron: las ventas registradas son anteriores al cambio, por lo que el impacto del nuevo precio es **prospectivo** (se observará en ingestas futuras). Se documenta el cambio sin afirmar un impacto que los datos aún no muestran.

> **Cómo correrlos** (después de la Etapa 3, en orden):
> ```bash
> sqlite3 db\northwind_dwa.db ".read scripts\04_publicacion\S40_create_dp_ventas.sql"
> sqlite3 db\northwind_dwa.db ".read scripts\04_publicacion\S41_create_dp_clientes.sql"
> sqlite3 db\northwind_dwa.db ".read scripts\04_publicacion\S42_create_dp_productos.sql"
> python scripts\04_publicacion\S43_generate_der.py --db db\northwind_dwa.db
> streamlit run scripts\04_publicacion\S44_streamlit_app.py
> ```
> En la práctica no hace falta correrlos a mano: **`run_pipeline.py`** ejecuta todo el pipeline (S00→S43) y abre el tablero (S44) al final.

> **Explotación — tablero de Streamlit (punto 13).** El tablero (`S44_streamlit_app.py`) es una app web interactiva hecha con **Streamlit + Plotly** que se conecta directo a la base SQLite (sin drivers ni exportaciones intermedias). Tiene 5 páginas: **Resumen, Ventas, Clientes, Productos** (que cubren el punto 13a, visualización del producto de datos) y **Calidad** (punto 13b, navegación del DQM: controles, alertas y ejecuciones). La consigna permite "cualquier software de tableros", y Streamlit tiene la ventaja de ser gratis, multiplataforma (corre igual en Windows y Mac) y versionable con el resto del código.
>
> **Requisitos e instrucciones del tablero:** instalar una vez las dependencias con `pip install streamlit plotly pandas`. Para abrirlo: `streamlit run scripts\04_publicacion\S44_streamlit_app.py` (o directamente `python run_pipeline.py`, que lo abre al final). El tablero queda corriendo hasta cerrarlo con **Ctrl+C** en la terminal.
>
> **Diagramas DER (S43).** Además, `S43_generate_der.py` genera automáticamente los diagramas Entidad-Relación de las 4 capas (relacional, dimensional, productos de datos y DQM) leyendo el esquema vivo de la base, y los deja en `docs/` (Mermaid en `docs/mermaid/`, PNG en `docs/png/`, y un documento `.md` combinado suelto en `docs/`). El mismo script genera también los **diagramas de linaje de datos** de los tres productos (`docs/linaje/LINAJE_DP*.svg`): a diferencia de los DER, que muestran la *estructura*, el linaje muestra de qué tablas del DWA toma columnas cada producto (el producto al centro, las tablas fuente alrededor con el detalle de las columnas que aportan). Se generan como SVG, que es imagen vectorial lista para el informe y no depende de servicios externos.

---

## El modelo estrella (qué tablas conectan con qué)

```
                    DWA_DIM_TIEMPO
                         │
DWA_DIM_EMPLEADO ────────┤
                         │
DWA_DIM_PRODUCTO ────────┼──── DWA_FACT_VENTAS (tabla central)
                         │
DWA_DIM_CLIENTE  ────────┤
                         │
DWA_DIM_SHIPPER  ────────┘

DWA_DIM_ORDEN      ← dimensión degenerada (info de la orden + dias_entrega derivado)
DWA_DIM_GEOGRAFIA  ← enriquecimiento geográfico de clientes (capital, población)
```

**Grain de la FACT:** una fila por cada línea de orden (order_id × product_id)

---

## Los tres productos de datos (para el tablero)

### DP01_VENTAS — grain: línea de venta (2.169 filas)
Tabla ancha de ventas con todas las dimensiones unidas. Columnas principales:
- Tiempo: `anio`, `trimestre`, `mes`, `nombre_mes`, `order_date`
- Producto: `product_name`, `category_name`
- Cliente: `cliente`, `cliente_ciudad`, `cliente_pais`, `cliente_segmento`
- Otros: `empleado_nombre`, `transportista`, `ship_country`, `dias_entrega`
- Métricas: `unidades`, `precio_unitario`, `descuento`, `monto_bruto`, `monto_neto`

### DP02_CLIENTES — grain: cliente vigente (91 filas)
Perfil del cliente con enriquecimiento de Ingesta 2 y métricas de compra. Columnas principales:
- Ficha: `customer_id`, `cliente`, `contacto`, `ciudad`, `cliente_pais`
- Enriquecimiento (Ingesta 2): `score`, `segmento`, `pais_pib`, `pais_capital`, `pais_poblacion`
- Métricas: `cant_ordenes`, `total_unidades`, `total_comprado`, `ticket_promedio_linea`, `dias_entrega_promedio`
- Actividad: `primera_compra`, `ultima_compra`

### DP03_PRODUCTOS — grain: producto vigente (77 filas)
Rendimiento del catálogo con seguimiento de cambio de precio. Columnas principales:
- Ficha: `product_id`, `product_name`, `category_name`, `discontinued`
- Precio: `precio_actual`, `precio_anterior`, `pct_cambio_precio`, `ventas_a_precio_nuevo`
- Métricas: `cant_ventas`, `total_unidades`, `ingresos`, `descuento_promedio`, `ranking_ingresos`

---

## El enriquecimiento (datos derivados)

La capa de enriquecimiento tiene dos orígenes: **derivados internos** (calculados a partir de campos del propio DWA, nacen en la Etapa 2) y **derivados por integración externa** (de las tablas de Ingesta 2).

**Derivados internos** (calculados en `S26` carga inicial / `S32` Ingesta 2):

| Dato derivado     | Cálculo                              | Columna en DWA           |
|-------------------|--------------------------------------|--------------------------|
| Monto bruto       | precio × unidades                    | `FACT_VENTAS.monto_bruto`|
| Monto neto        | bruto × (1 − descuento)              | `FACT_VENTAS.monto_neto` |
| Días de entrega   | shipped_date − order_date (NULL si no despachada) | `DIM_ORDEN.dias_entrega` |

**Derivados por integración externa** (Ingesta 2, cargados en `S35`/`S36`):

| Dato agregado         | Fuente CSV             | Columnas en DWA                   |
|-----------------------|------------------------|-----------------------------------|
| Score de lealtad      | `customers_score.csv`  | `DIM_CLIENTE.score`               |
| Segmento (derivado del score) | `customers_score.csv` | `DIM_CLIENTE.segmento` (ALTO/MEDIO/BAJO/SIN_DATOS) |
| PIB del país          | `world-data-2023.csv`  | `DIM_CLIENTE.pais_pib`            |
| Capital del país      | `world-data-2023.csv`  | `DIM_GEOGRAFIA.capital`           |
| Población del país    | `world-data-2023.csv`  | `DIM_GEOGRAFIA.poblacion`         |

> El `segmento` no viene en el CSV: es una clasificación que derivamos del `score` (decisión de diseño, consigna pto 6/21) para facilitar el análisis de negocio en los tableros.

---

## Cómo monitorear la calidad

Después de correr los scripts, podés consultar:

```sql
-- Ver todos los controles de calidad
SELECT tabla, campo, tipo_control, pct_calidad, decision
FROM DQM_CONTROL_CAMPO
ORDER BY pct_calidad ASC;

-- Ver alertas y su estado de resolución (trazabilidad)
SELECT nivel, tabla, mensaje, resuelta, resuelta_por, resolucion FROM DQM_ALERTA ORDER BY resuelta, nivel;

-- Ver el log de ejecución de scripts
SELECT script_id, resultado, mensaje FROM DQM_LOG_EJECUCION ORDER BY log_id;

-- Ver el resumen global de calidad
SELECT * FROM VW_DQM_RESUMEN;
```

---

## Historial de cambios (SCD Tipo 2)

Si un cliente cambió de ciudad o un producto cambió de precio entre Ingesta 1 e Ingesta 2,
el cambio queda registrado **campo por campo** en la capa de Memoria (`S33`). Con los datos
actuales: **3 cambios de cliente** (ALFKI cambió nombre y ciudad; ANATR cambió ciudad) y
**3 de producto** (precios de los productos 6, 7 y 12). Las altas (órdenes nuevas) y las
normalizaciones de formato (países Tipo 1) **no** se registran como cambios.

```sql
-- Ver cambios en clientes
SELECT customer_id, campo_modificado, valor_anterior, valor_nuevo, fecha_desde
FROM DWM_CLIENTE_HIST
ORDER BY fecha_desde DESC;

-- Ver cambios en precios de productos
SELECT product_id, campo_modificado, valor_anterior, valor_nuevo
FROM DWM_PRODUCTO_HIST;
```

---

## Vistas analíticas de apoyo

| Vista                       | Para qué usarla                                    |
|-----------------------------|----------------------------------------------------|
| `VW_FACT_VENTAS_COMPLETA`   | Una fila por venta con todos los atributos unidos  |
| `VW_KPI_CATEGORIA_MES`      | KPIs de ventas por categoría y mes                 |
| `VW_ENRIQUECIMIENTO_STATUS` | Qué % de filas tienen datos de enriquecimiento     |
| `VW_DQM_RESUMEN`            | Calidad por tipo de control e ingesta              |

---

## Resumen de scripts por etapa

| Etapa | Script | Qué hace |
|-------|--------|----------|
| 00 | S00 | Crea las 12 tablas TXT_ (capa cruda) + 5 tablas DQM_ (logs y tablas de control) |
| 00 | S01 | Registra los 29 pasos en el inventario |
| 01 | S10 | Verifica que existan las 12 tablas TXT_ (las crea S00) y alerta si falta alguna |
| 01 | S11 | Crea 8 tablas TMP_ (con tipos y PK) |
| 01 | S12 | (Python) Baja los CSV de Ingesta 1 a las tablas TXT_ y deja huella en el LOG |
| 01 | S13 | Valida formato campo a campo en TXT_ |
| 01 | S14 | Valida unicidad de PK |
| 01 | S15 | Perfilado (nulos, min, max) + outliers (IQR) + faltantes clasificados |
| 01 | S16 | Copia TXT_ → TMP_ con CAST y conversión de 'NULL' a NULL |
| 01 | S17 | Valida integridad referencial en TMP_ |
| 02 | S20 | Crea tablas de metadatos (MET_) |
| 02 | S21 | Documenta entidades, atributos y procesos ETL (37 tablas, 46 campos, 27 procesos) |
| 02 | S22 | Crea el modelo estrella DWA_ |
| 02 | S23 | Crea tablas de historial SCD DWM_ |
| 02 | S24 | Crea vistas analíticas de apoyo para los tableros |
| 02 | S25 | Agrega DQM_DWA_CARGA + vistas VW_DQM_RESUMEN y VW_DWA_RESUMEN |
| 02 | S26 | Carga inicial TMP_ → dimensiones + fact |
| 03 | S30 | (Python) Baja los CSV de Ingesta 2 a TXT_ con nombres limpios |
| 03 | S31 | Valida Ingesta 2: formato, PK, integridad, cobertura, faltantes, conflicto |
| 03 | S32 | Aplica al DWA: resuelve huérfana, normaliza países (Tipo 1), SCD2, altas |
| 03 | S33 | Puebla la Memoria DWM_ (historial campo-a-campo de modificaciones) |
| 03 | S34 | Verifica consistencia de derivados (montos, dias_entrega) |
| 03 | S35 | Incorpora world-data (PIB, capital, población); corrige capital de Brasil |
| 03 | S36 | Incorpora score y deriva segmento; MEREP en conflicto → SIN_DATOS |
| 04 | S40 | Crea DP01_VENTAS (grain línea de venta, dimensiones unidas) |
| 04 | S41 | Crea DP02_CLIENTES (perfil con enriquecimiento Ingesta 2 + métricas) |
| 04 | S42 | Crea DP03_PRODUCTOS (catálogo, ranking, seguimiento de cambio de precio) |
| 04 | S43 | (Python) Genera los diagramas DER de las 4 capas desde el esquema vivo |
| 04 | S44 | (Python) Tablero interactivo en Streamlit (ventas, clientes, productos, calidad/DQM) |

---

## Nota sobre la reorganización de la Etapa 01

El loader de CSV (`load_csv.py`) se **movió** de `loaders/` a `scripts/01_adquisicion/` y se
renombró como **`S12_load_csv.py`**, integrándose al pipeline como un paso más (la consigna pide,
en el punto 3.c de Adquisición, "bajar los CSV a las tablas TXT"). Para mantener la numeración
correlativa, los scripts de validación y copia que antes eran `S12`–`S16` se corrieron un lugar y
pasaron a ser **`S13`–`S17`**:

| Antes                              | Ahora                               |
|------------------------------------|-------------------------------------|
| `loaders/load_csv.py`              | `01_adquisicion/S12_load_csv.py`    |
| `S12_validate_txt_format.sql`      | `S13_validate_txt_format.sql`       |
| `S13_validate_pk.sql`              | `S14_validate_pk.sql`               |
| `S14_profiling.sql`                | `S15_profiling.sql`                 |
| `S15_txt_to_tmp.sql`               | `S16_txt_to_tmp.sql`                |
| `S16_validate_referential.sql`     | `S17_validate_referential.sql`      |

Se actualizaron en consecuencia: el encabezado y el `script_id` interno (usado en `DQM_LOG_EJECUCION`
y `DQM_ALERTA`) de cada script renumerado, y el inventario `S01_populate_inventory.sql` (ahora registra
**27** pasos e incluye `S12_load_csv.py`). Para que la tabla `DQM_INVENTARIO_SCRIPTS` refleje la nueva
disposición, volvé a ejecutar `S01_populate_inventory.sql` sobre una `DQM_INVENTARIO_SCRIPTS` vacía
(o recreá la base desde `S00`).
