# Diagramas Entidad-Relacion - Northwind DWA

> Generado automaticamente por `S43_generate_der.py` a partir del esquema vivo de la base (`sqlite_master` + `PRAGMA`). Siempre coincide con lo que crean los scripts.
> Vista rapida: abrir este `.md` y previsualizarlo (Ctrl+Shift+V). Tambien se generan PNG en esta carpeta.

## Referencias (como leer el diagrama)

| Marca | Significado |
|-------|-------------|
| **PK** | Clave primaria (identifica la fila) |
| **FK** | Clave foranea (apunta a la PK de otra tabla) |
| **`||--o{`** | Relacion uno-a-muchos (pie de gallo): `||` = lado 'uno', `o{` = lado 'muchos' |

**Prefijos de capa:** `TMP_` = modelo relacional validado · `DWA_DIM_` = dimensiones · `DWA_FACT_` = tabla de hechos (centro del modelo estrella).
**Colores:** relacional = azul · dimensional = verde · productos de datos (publicacion) = ambar · calidad DQM = gris. En la capa de publicacion las claves y relaciones son LOGICAS (los DP no tienen PK/FK fisicas).

## 1) Modelo relacional - capa TMP_ (Adquisicion)

```mermaid
%%{init: {"theme": "base", "themeVariables": {"primaryColor": "#CFE0F7", "primaryBorderColor": "#1F4E79", "primaryTextColor": "#13243B", "lineColor": "#2E5E9E", "attributeBackgroundColorOdd": "#EEF4FC", "attributeBackgroundColorEven": "#FFFFFF", "background": "#FFFFFF", "fontSize": "14px"}}}%%
%% DER - Modelo relacional (capa TMP_ validada, Etapa 1)
%% Generado automaticamente por S43_generate_der.py el 2026-07-01 20:26 a partir del esquema vivo.
erDiagram
    TMP_CATEGORIES {
        INTEGER category_id PK
        TEXT category_name
        TEXT description
    }
    TMP_CUSTOMERS {
        TEXT customer_id PK
        TEXT company_name
        TEXT contact_name
        TEXT contact_title
        TEXT city
        TEXT region
        TEXT postal_code
        TEXT country
        TEXT phone
    }
    TMP_EMPLOYEES {
        INTEGER employee_id PK
        TEXT last_name
        TEXT first_name
        TEXT title
        TEXT title_of_courtesy
        TEXT birth_date
        TEXT hire_date
        TEXT city
        TEXT country
        INTEGER reports_to FK
    }
    TMP_ORDERS {
        INTEGER order_id PK
        TEXT customer_id FK
        INTEGER employee_id FK
        TEXT order_date
        TEXT required_date
        TEXT shipped_date
        INTEGER ship_via FK
        REAL freight
        TEXT ship_city
        TEXT ship_country
    }
    TMP_ORDER_DETAILS {
        INTEGER order_id PK,FK
        INTEGER product_id PK,FK
        REAL unit_price
        INTEGER quantity
        REAL discount
    }
    TMP_PRODUCTS {
        INTEGER product_id PK
        TEXT product_name
        INTEGER supplier_id FK
        INTEGER category_id FK
        TEXT quantity_per_unit
        REAL unit_price
        INTEGER units_in_stock
        INTEGER discontinued
    }
    TMP_SHIPPERS {
        INTEGER shipper_id PK
        TEXT company_name
        TEXT phone
    }
    TMP_SUPPLIERS {
        INTEGER supplier_id PK
        TEXT company_name
        TEXT contact_name
        TEXT contact_title
        TEXT city
        TEXT country
        TEXT phone
    }

    TMP_CATEGORIES ||--o{ TMP_PRODUCTS : "category_id"
    TMP_CUSTOMERS ||--o{ TMP_ORDERS : "customer_id"
    TMP_EMPLOYEES ||--o{ TMP_EMPLOYEES : "reports_to"
    TMP_EMPLOYEES ||--o{ TMP_ORDERS : "employee_id"
    TMP_ORDERS ||--o{ TMP_ORDER_DETAILS : "order_id"
    TMP_PRODUCTS ||--o{ TMP_ORDER_DETAILS : "product_id"
    TMP_SHIPPERS ||--o{ TMP_ORDERS : "ship_via"
    TMP_SUPPLIERS ||--o{ TMP_PRODUCTS : "supplier_id"
```

## 2) Modelo dimensional estrella - capa DWA_ (Ingenieria)

```mermaid
%%{init: {"theme": "base", "themeVariables": {"primaryColor": "#CDEBDD", "primaryBorderColor": "#1E6B52", "primaryTextColor": "#0F3528", "lineColor": "#2E8B6F", "attributeBackgroundColorOdd": "#EDF7F1", "attributeBackgroundColorEven": "#FFFFFF", "background": "#FFFFFF", "fontSize": "14px"}}}%%
%% DER - Modelo dimensional estrella (capa DWA_, Etapa 2)
%% Generado automaticamente por S43_generate_der.py el 2026-07-01 20:26 a partir del esquema vivo.
erDiagram
    DWA_DIM_CLIENTE {
        INTEGER cliente_sk PK
        TEXT customer_id
        TEXT company_name
        TEXT contact_name
        TEXT ciudad
        TEXT region
        TEXT cliente_pais
        REAL score
        TEXT segmento
        REAL pais_pib
        INTEGER vigente
        TEXT fecha_desde
        TEXT fecha_hasta
    }
    DWA_DIM_EMPLEADO {
        INTEGER empleado_sk PK
        INTEGER employee_id
        TEXT empleado_nombre
        TEXT titulo
        TEXT ciudad
        TEXT pais
    }
    DWA_DIM_GEOGRAFIA {
        INTEGER geografia_sk PK
        TEXT pais
        TEXT capital
        REAL poblacion
    }
    DWA_DIM_ORDEN {
        INTEGER order_id PK
        TEXT order_date
        TEXT required_date
        TEXT shipped_date
        REAL freight
        TEXT ship_city
        TEXT ship_country
        INTEGER dias_entrega
    }
    DWA_DIM_PRODUCTO {
        INTEGER producto_sk PK
        INTEGER product_id
        TEXT product_name
        INTEGER category_id
        TEXT category_name
        REAL precio_unitario
        INTEGER discontinued
        INTEGER vigente
        TEXT fecha_desde
        TEXT fecha_hasta
    }
    DWA_DIM_SHIPPER {
        INTEGER shipper_sk PK
        INTEGER shipper_id
        TEXT company_name
    }
    DWA_DIM_TIEMPO {
        INTEGER tiempo_id PK
        TEXT fecha
        INTEGER anio
        INTEGER trimestre
        INTEGER mes
        TEXT nombre_mes
        INTEGER dia
    }
    DWA_FACT_VENTAS {
        INTEGER venta_sk PK
        INTEGER tiempo_id FK
        INTEGER cliente_sk FK
        INTEGER producto_sk FK
        INTEGER empleado_sk FK
        INTEGER shipper_sk FK
        INTEGER order_id FK
        INTEGER product_id
        INTEGER unidades
        REAL precio_unitario
        REAL descuento
        REAL monto_bruto
        REAL monto_neto
    }

    DWA_DIM_CLIENTE ||--o{ DWA_FACT_VENTAS : "cliente_sk"
    DWA_DIM_EMPLEADO ||--o{ DWA_FACT_VENTAS : "empleado_sk"
    DWA_DIM_GEOGRAFIA ||--o{ DWA_DIM_CLIENTE : "pais"
    DWA_DIM_ORDEN ||--o{ DWA_FACT_VENTAS : "order_id"
    DWA_DIM_PRODUCTO ||--o{ DWA_FACT_VENTAS : "producto_sk"
    DWA_DIM_SHIPPER ||--o{ DWA_FACT_VENTAS : "shipper_sk"
    DWA_DIM_TIEMPO ||--o{ DWA_FACT_VENTAS : "tiempo_id"
```

## 3) Productos de datos - capa de publicacion (Ventas / Clientes / Productos)

> Tablas anchas (CREATE TABLE AS SELECT) sin PK/FK fisicas; las claves y relaciones se muestran de forma LOGICA. Ventas es el centro; Clientes y Productos actuan como dimensiones.

```mermaid
%%{init: {"theme": "base", "themeVariables": {"primaryColor": "#FBE3C0", "primaryBorderColor": "#B45309", "primaryTextColor": "#4A2D08", "lineColor": "#C2740E", "attributeBackgroundColorOdd": "#FDF3E3", "attributeBackgroundColorEven": "#FFFFFF", "background": "#FFFFFF", "fontSize": "14px"}}}%%
%% DER - Productos de datos: Ventas, Clientes y Productos (capa de publicacion, Etapa 4)
%% Generado automaticamente por S43_generate_der.py el 2026-07-01 20:26 (claves y relaciones logicas).
erDiagram
    DP01_VENTAS {
        INT venta_sk PK
        INT order_id
        TEXT order_date
        INT anio
        INT trimestre
        INT mes
        TEXT nombre_mes
        INT product_id FK
        TEXT product_name
        TEXT category_name
        TEXT customer_id FK
        TEXT cliente
        TEXT cliente_ciudad
        TEXT cliente_pais
        TEXT cliente_segmento
        TEXT empleado_nombre
        TEXT transportista
        TEXT ship_country
        INT dias_entrega
        INT unidades
        REAL precio_unitario
        REAL descuento
        REAL monto_bruto
        REAL monto_neto
    }
    DP02_CLIENTES {
        TEXT customer_id PK
        TEXT cliente
        TEXT contacto
        TEXT ciudad
        TEXT cliente_pais
        REAL score
        TEXT segmento
        REAL pais_pib
        TEXT pais_capital
        REAL pais_poblacion
        TEXT cant_ordenes
        TEXT total_unidades
        TEXT total_comprado
        TEXT ticket_promedio_linea
        TEXT dias_entrega_promedio
        TEXT primera_compra
        TEXT ultima_compra
    }
    DP03_PRODUCTOS {
        INT product_id PK
        TEXT product_name
        TEXT category_name
        INT discontinued
        REAL precio_actual
        REAL precio_anterior
        TEXT pct_cambio_precio
        TEXT ventas_a_precio_nuevo
        TEXT cant_ventas
        TEXT total_unidades
        TEXT ingresos
        TEXT descuento_promedio
        INTEGER ranking_ingresos
    }

    DP02_CLIENTES ||--o{ DP01_VENTAS : "customer_id"
    DP03_PRODUCTOS ||--o{ DP01_VENTAS : "product_id"
```

## 4) Calidad del dato - DQM (gobierno y trazabilidad)

> El inventario de scripts es el hub: cada script genera logs y alertas (relacion por `script_id`). Carga, Control y Perfilado registran la calidad por `ingesta` y `tabla`.

```mermaid
%%{init: {"theme": "base", "themeVariables": {"primaryColor": "#E2E8F0", "primaryBorderColor": "#475569", "primaryTextColor": "#1E293B", "lineColor": "#64748B", "attributeBackgroundColorOdd": "#F1F5F9", "attributeBackgroundColorEven": "#FFFFFF", "background": "#FFFFFF", "fontSize": "14px"}}}%%
%% DER - Calidad del dato y trazabilidad (DQM, Etapa 4)
%% Generado automaticamente por S43_generate_der.py el 2026-07-01 20:26 (claves y relaciones logicas).
erDiagram
    DQM_INVENTARIO_SCRIPTS {
        TEXT script_id PK
        TEXT etapa
        TEXT nombre_archivo
        TEXT descripcion
        INTEGER orden
    }
    DQM_LOG_EJECUCION {
        INTEGER log_id PK
        TEXT script_id FK
        TEXT fecha_inicio
        TEXT fecha_fin
        TEXT resultado
        INTEGER filas_afectadas
        TEXT mensaje
    }
    DQM_ALERTA {
        INTEGER alerta_id PK
        TEXT nivel
        TEXT tabla
        TEXT script_id FK
        TEXT mensaje
        TEXT fecha
        INTEGER resuelta
        TEXT resuelta_por
        TEXT resolucion
    }
    DQM_DWA_CARGA {
        INTEGER carga_id PK
        INTEGER ingesta
        TEXT tabla_dwa
        INTEGER filas_origen
        INTEGER filas_cargadas
        REAL pct_carga
        TEXT resultado
        TEXT fecha
        TEXT detalle
    }
    DQM_CONTROL_CAMPO {
        INTEGER control_id PK
        INTEGER ingesta
        TEXT tabla
        TEXT campo
        TEXT tipo_control
        INTEGER valores_evaluados
        INTEGER valores_validos
        REAL pct_calidad
        REAL umbral_aceptacion
        TEXT decision
        TEXT fecha_control
        TEXT detalle
    }
    DQM_PERFILADO {
        INTEGER perfilado_id PK
        INTEGER ingesta
        TEXT tabla
        TEXT campo
        INTEGER total_filas
        INTEGER nulos
        INTEGER distintos
        TEXT valor_min
        TEXT valor_max
        TEXT fecha_perfilado
    }

    DQM_INVENTARIO_SCRIPTS ||--o{ DQM_LOG_EJECUCION : "script_id"
    DQM_INVENTARIO_SCRIPTS ||--o{ DQM_ALERTA : "script_id"
```

## 5) Linaje de datos de los productos (DP01 / DP02 / DP03)

> A diferencia de los DER (que muestran *estructura*), estos diagramas muestran *linaje*: de que tablas del DWA toma columnas cada producto de datos. El producto queda al centro y las tablas fuente alrededor, cada una con las columnas que aporta. Se generan como SVG en `linaje/` (imagen vectorial lista, no dependen de servicios externos).

![Linaje DP01_VENTAS](linaje/LINAJE_DP01_VENTAS.svg)

![Linaje DP02_CLIENTES](linaje/LINAJE_DP02_CLIENTES.svg)

![Linaje DP03_PRODUCTOS](linaje/LINAJE_DP03_PRODUCTOS.svg)
