# Changelog

Todos los cambios notables de **Music Sunday Worship** se documentan aquí siguiendo versionado semántico (`MAJOR.MINOR.PATCH+BUILD`).

## [1.1.0+2] - 2026-12-24

### Agregado
- Sistema de diseño completo con temas **Claro** y **Oscuro** de alto contraste, retícula de 8 px y fuente **Inter** sin conexión (`assets/fonts/`).
- Nueva barra de navegación inferior con acceso directo a **Biblioteca**, **Playlists** y **Medleys**.
- Pantalla dedicada de **Cola offline** (`OfflineQueuePage`) con estado por captura, reintentos y eliminación confirmada.
- Pantalla de **Ajustes y privacidad** con sección **Acerca de** mostrando versión y notas de versión de la app.
- Selector automático de secciones (`Verso 1`, `Coro`, `Verso 2`, etc.) al guardar letra sin etiquetas `##` y al elegir versos en el editor de estructura.
- Hojas inferiores modales unificadas para acciones de canción, versiones/arreglos, estructura, metrónomo, playlists, medleys y consentimiento IA.

### Cambiado
- Rediseño visual completo de Biblioteca, Detalle de canción, Editor de letra/acordes, Arreglos, Estructura, Modo Ensayo (`ESCENARIO`), Playlists, Setlist compacto, Medleys, Escaneo y Revisión de fotos, Privacidad y Actividad IA.

## [1.0.0+1] - 2026-12-16

### Agregado
- Versión inicial completa: biblioteca local SQLite (Drift), transposición en tiempo real y notación americana/latina.
- Editor de estructura con repeticiones y sugerencia automática, editor de arreglos y metrónomo visual.
- Modo Ensayo con auto-scroll, cambio rápido de tono y pantalla encendida.
- Playlists de servicio con pre-transposición automática y Setlist compacto.
- Medleys con puentes de transición entre canciones e importación desde fotos.
- OCR local en dispositivo, digitalización asistida por IA en la nube, cola offline, consentimiento de privacidad y registro de actividad IA con tope diario.
