# Historial de MSW-41

- 2026-11-30 22:18: Estado: Por hacer -> En curso
- 2026-11-30 22:18: Plan: 1) Calcular diferencia en semitonos entre tono original y tono de la iglesia (en music_engine puro) y pre-transponer el repertorio completo al abrir una playlist. 2) Mostrar tono original, tono iglesia y diferencia en semitonos por canción en PlaylistDetailPage y SongDetailPage. 3) Vista/recorrido de playlist con todas las canciones ya transpuestas listas para el servicio, más pruebas unitarias y de widgets.
- 2026-11-30 22:26: Estado: En curso -> En pruebas
- 2026-11-30 22:26: pruebas: 243 pasaron (3 nuevas para MSW-41: cálculo de semitonos, pre-transposición de 5 canciones en repositorio SQLite y flujo UI completo de 5 canciones con PlaylistSetlistPage), 0 fallaron. flutter analyze: sin errores.
- 2026-11-30 22:26: Estado: En pruebas -> En verificación
- 2026-11-30 22:26: verificación: APROBADO. flutter analyze sin errores; 243/243 tests pasan; cálculo exacto de diferencia en semitonos (-5 a +6) verificado; pre-transposición de todo el repertorio al abrir la playlist verificada; 0 imports de Flutter en music_engine; sin secretos ni archivos personales.

## Resumen

Se implementó **MSW-41: Tono original vs tono de la iglesia**, calculando en Dart puro la diferencia exacta en semitonos con signo (`-5` a `+6`) entre el tono original y el tono asignado por la iglesia, mostrando los tres datos (`Original`, `Iglesia` y `Diferencia`) por canción, y pre-transponiendo automáticamente todas las canciones al abrir una playlist.

## Rama y commits

- Rama: `feature/MSW-41` (creada desde `develop`)
- Commit de código y pruebas:
  - `e9fb231` `MSW-41: show original vs church key semitone diff and pre-transpose playlist`

## Cambios principales

- **Cálculo de diferencia en semitonos (`lib/music_engine/transposer.dart`)**:
  - Nuevos métodos puros `parseKey`, `signedSemitones`, `semitoneDifferenceBetween` y `formatSemitoneDifference` (soporta notación americana, latina, sostenidos/bemoles y tonalidades menores).
- **Transposición compartida y preparación de playlist (`song_repository.dart`, `playlist_repository.dart`, `arrangement_editor_page.dart`)**:
  - `transposeSongSections` y `transposeDocumentToKey` compartidos en `song_repository.dart` (reutilizados por arreglos y playlists sin duplicación).
  - `PreparedPlaylistSong` y `PreparedServicePlaylist.fromPlaylist(...)` transponen en lote todas las canciones de la playlist al abrirla y exponen `originalKey`, `churchKey`, `semitoneDifference` y `transposedSong`.
- **Interfaz de usuario (`playlist_detail_page.dart`, `playlist_setlist_page.dart`, `song_detail_page.dart`)**:
  - `PlaylistDetailPage` prepara todo el repertorio al abrir (`_prepared`), muestra el conteo de canciones transpuestas y en cada fila muestra `Original`, `Iglesia` y la diferencia en semitonos (`+2 semitonos`, `-1 semitono`, etc.).
  - Nueva pantalla `PlaylistSetlistPage` (`Ver repertorio transpuesto`) para recorrer todas las canciones de la playlist ya transpuestas al tono de la iglesia, con chips comparativos (`Original`, `Iglesia`, `Diferencia`), cambio de notación y salto a `Modo Ensayo` en el tono asignado.
  - `SongDetailPage` también muestra la diferencia en semitonos (`Diferencia: ...`) y pasa las secciones transpuestas al iniciar `Modo Ensayo`.
- **Pruebas (`transposition_test.dart`, `playlist_repository_test.dart`, `playlists_page_test.dart`)**:
  - Pruebas unitarias de cálculo con signo de semitonos, prueba SQLite de pre-transposición de 5 canciones con tonos distintos y prueba de UI verificando las 5 canciones y `PlaylistSetlistPage`.

## Resultado de pruebas

- `flutter analyze`: sin errores ni advertencias (`No issues found!`).
- `flutter test`: **243 de 243 pruebas pasaron** (0 fallos).

## Verificación

- Criterios comprobados:
  - Diferencia en semitonos calculada con signo exacto (`-5` a `+6`).
  - Todas las canciones de la playlist se transponen al abrirla (`PreparedServicePlaylist`).
  - `lib/music_engine/` conserva `0` imports de Flutter.
  - Sin credenciales, secretos ni archivos personales.

## Decisiones tomadas

- Se eligió la distancia mínima con signo en `[-5, +6]` para expresar el cambio en semitonos como lo lee un músico en vivo (ej. `-1 semitono` de `C` a `B` en lugar de `+11`), manteniendo el desplazamiento ascendente interno en `[0, 11]` para `Transposer.transpose`.

## Pendientes y riesgos

- Prueba manual en el iPhone por parte de Luis revisando 5 canciones con tono distinto.

## Cómo probar (Luis)

```bash
cd musicsundayworship
flutter run
```

1. Abre **Playlists por servicio** desde **Biblioteca** y crea o abre una playlist.
2. Agrega **5 canciones** (por ejemplo con tonos originales `C`, `G`, `E`, `A`, `D`) y asígnales tonos distintos para la iglesia (por ejemplo `D`, `F`, `G`, `Ab`, y deja `D` en su tono original).
3. En la lista de la playlist verifica que cada canción muestre su **Original**, **Iglesia** y la **diferencia en semitonos** (`+2 semitonos`, `-2 semitonos`, `+3 semitonos`, `-1 semitono`, `0 semitonos`) y el resumen de cuántas canciones quedaron transpuestas al abrir.
4. Toca **Ver repertorio transpuesto** arriba en la playlist y recorre las 5 canciones con **Siguiente** / **Anterior**: confirma que todas ya tienen sus acordes transpuestos al tono de la iglesia.
5. Toca también una canción individual desde la playlist para confirmar que en su detalle muestra **Tono original**, **Tono playlist**, **Tono actual** y **Diferencia**.
- 2026-11-30 22:27: Estado: En verificación -> Listo para prueba de Luis
