# Diario de Teyvat v0.2 — catálogo

Fuente: [theBowja/genshin-db-dist](https://github.com/theBowja/genshin-db-dist/tree/db37a96e1dac3f56d0e6f015c4ff4f87c25577cd), versión 5.2.15 (datos de Genshin Impact 7.2 según la documentación del proyecto). Fuente de datos fijada a ese commit. El catálogo lee únicamente el JSON comprimido de los archivos de datos; no ejecuta su JavaScript.

Los datos públicos se descargan por sección y se guardan, cuando el navegador lo permite, mediante Cache Storage. Las imágenes externas no se incluyen en la copia local. La descarga no incluye datos personales. Este proyecto es personal y no oficial. Las imágenes y datos de Genshin Impact pertenecen a sus respectivos titulares.

## Instalación

Subir index.html, styles.css, app.js, catalog.js y este documento a la raíz del repositorio. Sustituir los tres primeros archivos y añadir los dos restantes. Conservar README.md y 001_initial_schema.sql. No se requieren cambios SQL ni ajustes en Supabase.

## Verificación

- Sintaxis JavaScript: comprobada.
- Siete archivos de datos de la revisión fijada: descomprimidos e inspeccionados en una prueba independiente.
- Prueba de interfaz en Chromium con datos y sesión simulados: comprobados catálogo, perfil existente, identificación estable, filtros, consulta de variantes elementales, materiales, refinamiento y guardado simulado del catálogo.
- Pruebas pendientes: descarga real desde el navegador del usuario, publicación en GitHub Pages y sincronización real de la nueva versión.

La edición de talentos, armas y artefactos personales se añadirá en una actualización posterior. La instalación PWA y la sincronización de cambios sin conexión también quedan pendientes.
