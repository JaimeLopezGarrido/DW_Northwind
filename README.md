# Trabajo Práctico — Construcción de un Data Warehouse Analítico sobre Northwind

**Introducción a Data Warehousing — Ingeniería de Datos**
**Grupo 8** · Maestría en Ciencia de Datos (Cohorte 25-26), Universidad Austral
**Alumnos** Alé, Farfán, Lopez Garrido, Martina, Pereyra Huertas
---

## Contenido de la entrega

Esta carpeta contiene los tres componentes del trabajo:

- **Informe del Trabajo Práctico** — documento escrito con el desarrollo completo: arquitectura por capas, etapas del pipeline, control de calidad, resultados y conclusiones, junto con los diagramas Entidad-Relación y de linaje de datos.
- **Presentación (PowerPoint)** — slides para la defensa oral del trabajo.
- **Código del proyecto** — el pipeline completo, reproducible de punta a punta, que construye el Data Warehouse y publica el tablero interactivo.

---

## Cómo ejecutar el proyecto

1. Descargar el archivo `northwind-dwa.zip` desde el campus y descomprimirlo.
2. Abrir la carpeta descomprimida en **Visual Studio Code** (Archivo → Abrir carpeta). Allí se verá toda la estructura del proyecto: los scripts organizados por etapas, la base de datos, la documentación y el orquestador.
3. Ejecutar el orquestador `run_pipeline.py`, de cualquiera de estas dos formas:
   - **Con el botón Run:** abrir `run_pipeline.py` en el editor y presionar el botón **▶ Run** (arriba a la derecha) o la tecla **F5**.
   - **Desde la terminal:** abrir la terminal integrada de VS Code y correr:
     ```
     python run_pipeline.py
     ```
   En ambos casos, el orquestador corre todo el pipeline (las 5 etapas, de la adquisición a la publicación) y, al finalizar, abre automáticamente el tablero interactivo en el navegador.
4. Para cerrar el tablero, presionar **Ctrl + C** en la terminal.

> **Requisitos:** tener instalado Python 3 y las dependencias del tablero:
> ```
> pip install streamlit plotly pandas
> ```
> El pipeline es reproducible: puede ejecutarse de principio a fin cuantas veces se quiera, regenerando el DWA completo desde cero.

---

## Estructura del proyecto

```
northwind-dwa/
├── IDW - Informe Final - Grupo 8.pdf         Informe escrito del Trabajo Práctico
├── Presentacion_TP_Northwind_DWA_Grupo8.pptx Presentación para la defensa oral
├── GUIA_PROYECTO.md                          Guía técnica detallada del proyecto
├── TP Consigna.pdf                           Consigna original del Trabajo Práctico
├── README.md                                 Este archivo
├── run_pipeline.py        Orquestador: corre todo el pipeline y abre el tablero
├── data/                  Archivos de origen (Ingesta 1 e Ingesta 2)
├── db/                    Base de datos SQLite del Data Warehouse
├── scripts/               Scripts del pipeline, organizados por etapa
│   ├── 00_inicializacion/
│   ├── 01_adquisicion/
│   ├── 02_ingenieria/
│   ├── 03_actualizacion/
│   └── 04_publicacion/    Productos de datos, diagramas y tablero (Streamlit)
└── docs/                  Diagramas Entidad-Relación (DER) y de linaje de datos
    ├── mermaid/           Código fuente de los DER
    ├── png/               DER renderizados como imagen
    └── linaje/            Diagramas de linaje de los productos de datos
```
