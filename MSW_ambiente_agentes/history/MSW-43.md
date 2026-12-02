# Historial de MSW-43

- 2026-11-30 23:30: Estado: Por hacer -> En curso
- 2026-11-30 23:30: Alcance acordado con Luis: 1) Digitalización multi-foto (1 o varias fotos en orden para medleys largos). 2) Detección de canciones en el texto combinado, cruce con la biblioteca local (si existe la enlaza; si es nueva pre-llena título, autor, fuente, tono, letra y acordes para crearla en biblioteca). 3) Agente de medleys que sugiere orden compatible, tonos y puentes de transición. 4) Confirmación obligatoria antes de guardar canciones nuevas o el medley.
- 2026-11-30 23:30: Plan: 1) Motor puro MedleyAgent en music_engine (análisis multi-página, detección de múltiples canciones, sugerencia de orden compatible y tonos/puentes). 2) Cruce con biblioteca y creación de canciones faltantes + medley en un flujo con confirmación obligatoria. 3) UI MedleyFromPhotoPage con captura/selección multi-foto, OCR por página, revisión de canciones nuevas/existentes, sugerencias del agente y confirmación. 4) Pruebas unitarias y de widgets.
- 2026-11-30 23:37: Estado: En curso -> En pruebas
- 2026-11-30 23:37: pruebas: 256 pasaron (5 nuevas de MSW-43 en medley_agent_test.dart y medley_from_photo_test.dart), 0 fallaron. flutter analyze: sin errores.
- 2026-11-30 23:37: Estado: En pruebas -> En verificación
- 2026-11-30 23:37: verificación: APROBADO. flutter analyze sin errores; 256/256 tests pasan; digitalización multi-foto verificada; cruce con biblioteca y creación de canciones nuevas con autor/fuente verificados solo tras confirmación; nada se aplica si se descarta; 0 imports de Flutter en music_engine; sin secretos ni archivos personales.
- 2026-11-30 23:37: Estado: En verificación -> Listo para prueba de Luis

## Resumen
Se implementó **MSW-43: Medley desde foto y agente de medleys**, permitiendo digitalizar medleys largos a partir de una o varias fotos en secuencia tanto con **IA remota (`POST /digitize-medley`)** como mediante **OCR en dispositivo** (además de texto editable/manual), identificar cada canción contenida junto con su estructura de secciones/acordes/letra igual que en canciones individuales, cruzarlas con la biblioteca local para enlazar las existentes y prellenar/crear las faltantes con título, autor, fuente, tonalidad detectada, secciones, letra y acordes, y obtener propuestas armónicas de orden, tonalidades destino y puentes de modulación mediante `MedleyAgent`, siempre exigiendo confirmación explícita del usuario antes de guardar nada en la base de datos.

## Rama y commits
- Rama: `feature/MSW-43` (creada desde `develop` en `9452825`)
- Commit base: `335dbff` (`MSW-43: multi-photo medley digitization, library song creation, and medley agent`)
- Commit historia inicial: `1243284` (`MSW-43: document history and mark ready for Luis review`)

## Cambios principales
- `backend/app/schemas.py`, `backend/app/provider.py`, `backend/app/main.py`: endpoint `POST /digitize-medley` (OpenAI y Gemini) que recibe hasta 10 páginas de medley en orden, separa cada canción con título, autor opcional, tonalidad y `sections` (`SongSection` / `SongLine` / `ChordPlacement`), reutilizando validación de imágenes, cuota y reintento estricto de esquema.
- `musicsundayworship/lib/features/capture/remote_digitize_service.dart`: modelos `DigitizedMedley` y `DigitizedMedleySong`, método `digitizeMedley(List<String> imagePaths)` sobre `HttpRemoteDigitizeService`, decodificación UTF-8 explícita (`utf8.decode(response.bodyBytes)`) y proveedor `medleyDigitizeServiceProvider`.
- `musicsundayworship/lib/music_engine/medley_agent.dart` (nuevo, Dart puro): modelos `MedleySongCandidate`, `MedleyAgentProposal` y motor `MedleyAgent` (`parsePages` concatenando páginas con `'\n'`, `parseCombinedText`, `suggestProposal`, ordenamiento/suavizado armónico de tonalidades y puentes dominantes `V7sus4 -> V7`).
- `musicsundayworship/lib/music_engine/music_engine.dart`: exportación pública de `medley_agent.dart`.
- `musicsundayworship/lib/features/medleys/medley_photo_importer.dart` (nuevo): `ReviewedMedleySong` y `MedleyPhotoImporter` (`candidatesFromDigitizedMedley`, `formatDigitizedMedleyPreview`, `buildReviewItems` con normalización de títulos/acentos frente a la biblioteca local y `confirmAndSave` creando canciones nuevas con sus secciones normalizadas para `SongTextParser.parse` + guardando el `MedleyPlan`).
- `musicsundayworship/lib/features/medleys/medley_from_photo_page.dart` (nuevo): flujo visual `MedleyFromPhotoPage` con captura/galería multi-foto (`1..N`), botones **"Digitalizar / Mejorar con IA"** y **"Solo OCR en dispositivo"**, texto editable del medley (`maxLines: null` sin scroll anidado), tarjetas revisables (`En biblioteca` vs `Nueva → Biblioteca`) con título/autor/fuente/tonalidad y acordeón editable de estructura (`Letra y acordes`), vista previa de puentes y botones para descartar o confirmar y abrir `MedleyEditorPage`.
- `musicsundayworship/lib/features/medleys/medleys_page.dart`: acceso directo desde AppBar (`medley-from-photo-button`) y estado vacío (`create-medley-from-photo-empty`).
- Pruebas nuevas: `backend/tests/test_api.py`, `backend/tests/test_provider.py`, `musicsundayworship/test/music_engine/medley_agent_test.dart`, `musicsundayworship/test/features/capture/remote_digitize_service_test.dart` y `musicsundayworship/test/features/medleys/medley_from_photo_test.dart`.

## Resultado de pruebas
- `backend`: `python3 -m unittest discover -s tests` -> `Ran 21 tests in 0.393s OK`.
- `flutter analyze` (en `musicsundayworship/`): `No issues found!`
- `flutter test` (en `musicsundayworship/`): `01:51 +258: All tests passed!` (258 pruebas totales pasaron, 0 fallaron).

## Verificación
- Estado de ticket: `Listo para prueba de Luis`.
- Pureza de dominio: `grep -rn "package:flutter" musicsundayworship/lib/music_engine/` devolvió 0 coincidencias.
- Integridad funcional confirmada en pruebas: digitalización multi-foto por IA (`/digitize-medley`) y por OCR local sin cortar canciones entre páginas, decodificación UTF-8 correcta, cruce normalizado contra biblioteca local, creación en biblioteca de canciones nuevas con estructura (`## Sección`, acordes posicionados, autor, fuente y tono) solo al confirmar, y descarte limpio sin mutar SQLite ni repositorios.

## Decisiones tomadas
- Las páginas OCR consecutivas se unen con salto de línea simple (`'\n'`) en lugar de separador `---` para evitar dividir erróneamente una canción que continúa de una página a la siguiente.
- En digitalización con IA (`POST /digitize-medley`), se envían todas las páginas del medley juntas para que el modelo identifique qué versos/coros/acordes corresponden a cada canción y devuelva la misma estructura `sections`/`lines`/`chords` que las canciones individuales (`/digitize`).
- Las sugerencias del `MedleyAgent` y la creación de canciones nuevas permanecen editables en revisión (incluyendo estructura `Letra y acordes`) y requieren confirmación explícita (`confirmAndSave`) antes de persistir cambios.
- Las canciones ya existentes en la biblioteca local se enlazan directamente sin duplicarse, mientras que las canciones nuevas se prellenan editables con autor y fuente para cumplir la regla de procedencia del proyecto.

## Pendientes y riesgos
- Falta la validación manual de Luis en dispositivo físico iOS/iPhone con fotos reales de medleys largos (con IA configurada mediante `MSW_DIGITIZE_API_URL` y con OCR local) antes de aprobar `Hecho` y autorizar `git push`.
- Si `MSW_DIGITIZE_API_URL` no está configurado en el build o no hay internet, la IA muestra el aviso claro sin perder las fotos y el usuario puede continuar usando **Solo OCR en dispositivo**.

## Cómo probar (Luis)
1. Abrir la app en iPhone e ir a la pestaña **Medleys**.
2. Tocar el botón **Medley desde foto** (en la barra superior o en el estado vacío).
3. Agregar 2 o más fotos de un medley largo (desde Cámara o Galería).
4. Tocar **Digitalizar / Mejorar con IA** (o **Solo OCR en dispositivo** si prefieres sin nube) para detectar automáticamente cada canción, sus secciones (`Intro`, `Estrofa`, `Coro`), acordes y tono.
5. Revisar las tarjetas detectadas: confirmar que las canciones ya existentes aparecen marcadas como `En biblioteca` y las faltantes aparecen como `Nueva → Biblioteca` con título, autor, fuente, tono sugerido y estructura `Letra y acordes` editable, junto con la propuesta armónica y puentes del agente.
6. Probar primero **Descartar** (o retroceder sin confirmar) y verificar que no se creó ni el medley ni canciones nuevas en la biblioteca.
7. Repetir confirmando el guardado y verificar que las canciones nuevas quedaron estructuradas en **Biblioteca** y el medley completo se abrió en `MedleyEditorPage` con sus tonos y puentes listos.
