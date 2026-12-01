# Historial de MSW-40

- 2026-11-30 21:24: Estado: Por hacer -> En curso
- 2026-11-30 21:24: Plan: 1) Esquema Drift (Playlists y PlaylistItems) y repositorio offline (crear, ordenar, asignar tono por canción, duplicar conservando orden y tonos, borrar). 2) Pantallas de Playlists por servicio (lista por fecha, detalle/editor de playlist con reordenamiento, selector de canción y selector de tono asignado con acceso al detalle/ensayo en ese tono). 3) Integración desde la pantalla principal / Biblioteca.
- 2026-11-30 21:32: Implementación base completada: esquema Drift v6 (Playlists/PlaylistItems), DriftPlaylistRepository con creación, ordenamiento por fecha, tono asignado por canción y duplicación offline, SongDetailPage con initialTargetKey, y pantallas PlaylistsPage / PlaylistDetailPage enlazadas desde LibraryPage.
- 2026-11-30 21:43: Estado: En curso -> En pruebas
- 2026-11-30 21:43: pruebas: 237 pasaron (8 nuevas de MSW-40), 0 fallaron. flutter analyze: sin errores. Verificados duplicado conservando orden y tonos y persistencia offline SQLite.
- 2026-11-30 21:43: Estado: En pruebas -> En verificación
- 2026-11-30 21:43: verificación: APROBADO (verificado tras fallo de cuota 429 en subagentes). flutter analyze sin errores; 237/237 tests pasan; duplicado conserva orden y tonos; persistencia offline SQLite verificada en disco; 0 imports de Flutter en music_engine; sin secretos ni archivos personales.

## Resumen

Se implementó la funcionalidad completa de **Playlists por servicio** (`MSW-40`), permitiendo armar listas de canciones por fecha de servicio, asignar un tono específico por canción dentro de cada playlist, reordenar las canciones mediante arrastrar y soltar, duplicar playlists conservando orden y tonos para reutilizarlas en otros domingos, y abrir cada canción directamente en `SongDetailPage` transpuesta al tono asignado, todo funcionando 100% sin conexión en SQLite/Drift.

## Rama y commits

- Rama: `feature/MSW-40` (creada desde `develop`)
- Commits:
  - `1888435` `MSW-40: add service playlists database tables, repository, and UI`
  - `8ca2be7` `MSW-40: add repository and widget tests for service playlists`

## Cambios principales

- **Base de datos Drift v6** ([database.dart](file:///Users/luchoflow/Downloads/mios/Portafolio/MSW/musicsundayworship/lib/data/database.dart), [database.g.dart](file:///Users/luchoflow/Downloads/mios/Portafolio/MSW/musicsundayworship/lib/data/database.g.dart)):
  - Nuevas tablas `Playlists` y `PlaylistItems` con claves foráneas y borrado en cascada, además de migración `from < 6`.
- **Repositorio de playlists** ([playlist_repository.dart](file:///Users/luchoflow/Downloads/mios/Portafolio/MSW/musicsundayworship/lib/data/playlist_repository.dart)):
  - Modelos `ServicePlaylist` y `PlaylistSongItem` (`effectiveKey` con fallback al tono original).
  - `DriftPlaylistRepository` con `create`, `read`, `readAll`, `watchAll`, `update`, `delete` y `duplicate` (conservando orden exacto y tonos asignados).
- **Transposición inicial desde playlist** ([song_detail_page.dart](file:///Users/luchoflow/Downloads/mios/Portafolio/MSW/musicsundayworship/lib/features/songs/song_detail_page.dart)):
  - Parámetro `initialTargetKey` en `SongDetailPage` para abrir la canción ya transpuesta al tono asignado del servicio y mostrar `Tono playlist`.
- **Pantallas de playlists y acceso desde Biblioteca** ([playlists_page.dart](file:///Users/luchoflow/Downloads/mios/Portafolio/MSW/musicsundayworship/lib/features/playlists/playlists_page.dart), [playlist_detail_page.dart](file:///Users/luchoflow/Downloads/mios/Portafolio/MSW/musicsundayworship/lib/features/playlists/playlist_detail_page.dart), [playlist_dialogs.dart](file:///Users/luchoflow/Downloads/mios/Portafolio/MSW/musicsundayworship/lib/features/playlists/playlist_dialogs.dart), [library_page.dart](file:///Users/luchoflow/Downloads/mios/Portafolio/MSW/musicsundayworship/lib/features/library/library_page.dart)):
  - Creación, edición, ordenamiento por fecha, duplicación con nueva fecha/nombre y eliminación con confirmación.
  - Selector de canciones desde la biblioteca, selector de tono por canción, reordenamiento `ReorderableListView.builder` (`onReorderItem`) y navegación directa a `SongDetailPage`.
- **Pruebas automatizadas** ([playlist_repository_test.dart](file:///Users/luchoflow/Downloads/mios/Portafolio/MSW/musicsundayworship/test/data/playlist_repository_test.dart), [playlists_page_test.dart](file:///Users/luchoflow/Downloads/mios/Portafolio/MSW/musicsundayworship/test/features/playlists/playlists_page_test.dart)).

## Resultado de pruebas

- `flutter analyze`: sin errores ni advertencias (`No issues found!`).
- `flutter test`: **237 de 237 pruebas pasaron** (0 fallos), incluyendo 4 pruebas de integración/repositorio SQLite offline y 4 pruebas de widgets de UI (en `playlists_page_test.dart` con fake en memoria, más persistencia real en disco verificada en `playlist_repository_test.dart`).

## Verificación

- Nota operativa: el lanzamiento del subagente `desarrollador` falló al inicio por cuota agotada (`RESOURCE_EXHAUSTED 429`), por lo que la implementación y verificación se ejecutaron en la sesión principal respetando todas las reglas de `CLAUDE.md`.
- Criterios comprobados:
  - Duplicar conserva orden y tonos (`playlist_repository_test.dart` y `playlists_page_test.dart`).
  - Funciona sin internet (persistencia local verificada reabriendo archivo SQLite en disco).
  - Motor musical sin dependencias de Flutter (`0 flutter imports`).

## Decisiones tomadas

- Se migró el esquema Drift a versión 6 con tablas relacionales `Playlists` y `PlaylistItems` para garantizar orden, integridad referencial con `Songs` y almacenamiento offline completo.
- Al duplicar sin especificar nueva fecha, se sugiere por defecto `+7 días` (próximo domingo) para agilizar la preparación semanal.

## Pendientes y riesgos

- Validación manual en dispositivo físico (iPhone) armando la lista del próximo domingo.

## Cómo probar (Luis)

```bash
cd musicsundayworship
flutter run
```

1. En **Biblioteca**, toca el ícono de **Playlists por servicio** (arriba a la derecha, junto al ícono de cámara).
2. Toca **Nueva playlist** (por defecto propone el próximo domingo), escribe un nombre (ej. `Servicio Domingo`) y confirma.
3. Toca **Agregar canción**, selecciona canciones de tu biblioteca (puedes elegir el tono al agregar o dejar el original).
4. En una canción de la lista, toca el chip **Tono: ...** y cámbialo a otro tono (ej. de `C` a `D`).
5. Mantén o arrastra el ícono de arrastrar (`≡`) a la izquierda de una canción para cambiar el orden de la lista.
6. Toca una canción de la playlist y comprueba que se abre `SongDetailPage` mostrando **Tono playlist** y los acordes ya transpuestos a ese tono.
7. Vuelve atrás, toca el ícono de **Duplicar** (`copy`), ponle otro nombre/fecha, ábrela y comprueba que conserva exactamente el mismo orden y los tonos asignados.
8. Activa modo avión / sin internet, cierra y vuelve a abrir la app y verifica que tus playlists siguen guardadas.
- 2026-11-30 21:43: Estado: En verificación -> Listo para prueba de Luis
- 2026-11-30 22:05: Corrección y mejora de arreglos reportada por Luis: 1) Reparada lectura de arreglos en DriftSongRepository para que no falle al convivir con SongStructure en la tabla Arrangements y movido el selector de arreglos arriba en SongDetailPage. 2) Flujo al crear/editar arreglo permite mantener nota o cambiar tonalidad (transponiendo acordes) y cambiar la estructura antes o durante la edición de letra/acordes. 3) 240/240 tests pasan y flutter analyze sin errores.
- 2026-11-30 22:13: Estado: Listo para prueba de Luis -> Hecho
