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
Se implementó **MSW-43: Medley desde foto y agente de medleys**, permitiendo digitalizar medleys largos a partir de una o varias fotos en secuencia mediante OCR en dispositivo (además de texto editable/manual), detectar todas las canciones contenidas, cruzarlas con la biblioteca local para enlazar las existentes y prellenar/crear las faltantes con título, autor, fuente, tonalidad detectada, secciones, letra y acordes, y obtener propuestas armónicas de orden, tonalidades destino y puentes de modulación mediante `MedleyAgent`, siempre exigiendo confirmación explícita del usuario antes de guardar nada en la base de datos.

## Rama y commits
- Rama: `feature/MSW-43` (creada desde `develop` en `9452825`)
- Commit principal: `335dbff` (`MSW-43: multi-photo medley digitization, library song creation, and medley agent`)

## Cambios principales
- `musicsundayworship/lib/music_engine/medley_agent.dart` (nuevo, Dart puro): modelos `MedleySongCandidate`, `MedleyAgentProposal` y motor `MedleyAgent` (`parsePages` concatenando páginas con `'\n'`, `parseCombinedText`, `suggestProposal`, ordenamiento/suavizado armónico de tonalidades y puentes dominantes `V7sus4 -> V7`).
- `musicsundayworship/lib/music_engine/music_engine.dart`: exportación pública de `medley_agent.dart`.
- `musicsundayworship/lib/features/medleys/medley_photo_importer.dart` (nuevo): `ReviewedMedleySong` y `MedleyPhotoImporter` (`buildReviewItems` con normalización de títulos/acentos frente a la biblioteca local y `confirmAndSave` para crear solo canciones nuevas en `SongRepository` y guardar el `MedleyPlan` en `MedleyRepository`).
- `musicsundayworship/lib/features/medleys/medley_from_photo_page.dart` (nuevo): flujo visual `MedleyFromPhotoPage` con captura/galería de múltiples páginas (`1..N`), OCR secuencial con `deviceOcrServiceProvider`, edición manual del texto OCR, tarjetas revisables (`En biblioteca` vs `Nueva → Biblioteca`) con título/autor/fuente/tonalidad editables, vista previa de puentes y botones para descartar sin guardar o confirmar y abrir `MedleyEditorPage`.
- `musicsundayworship/lib/features/medleys/medleys_page.dart`: acceso directo desde AppBar (`medley-from-photo-button`) y estado vacío (`create-medley-from-photo-empty`).
- `musicsundayworship/test/music_engine/medley_agent_test.dart` y `musicsundayworship/test/features/medleys/medley_from_photo_test.dart` (nuevos): 5 pruebas unitarias, de integración SQLite y de widgets.

## Resultado de pruebas
- `flutter analyze` (en `musicsundayworship/`): `No issues found!`
- `flutter test` (en `musicsundayworship/`): `00:15 +256: All tests passed!` (256 pruebas totales pasaron, 0 fallaron; incluye las 5 pruebas nuevas de `MSW-43`).

## Verificación
- Estado de ticket verificado y transicionado: `En pruebas -> En verificación -> Listo para prueba de Luis`.
- Pureza de dominio: `grep -rn "package:flutter" musicsundayworship/lib/music_engine/` devolvió 0 coincidencias.
- Integridad funcional confirmada en pruebas: digitalización multi-página sin cortar canciones entre páginas, cruce normalizado contra biblioteca local, creación en biblioteca de canciones nuevas con autor y fuente solo al confirmar, descarte limpio sin mutar SQLite ni repositorios.

## Decisiones tomadas
- Las páginas OCR consecutivas se unen con salto de línea simple (`'\n'`) en lugar de separador `---` para evitar dividir erróneamente una canción que continúa de una página a la siguiente.
- Las sugerencias del `MedleyAgent` y la creación de canciones nuevas permanecen editables en revisión y requieren confirmación explícita (`confirmAndSave`) antes de persistir cambios.
- Las canciones ya existentes en la biblioteca local se enlazan directamente sin duplicarse, mientras que las canciones nuevas se prellenan editables con autor y fuente para cumplir la regla de procedencia del proyecto.

## Pendientes y riesgos
- Falta la validación manual de Luis en dispositivo físico iOS/iPhone con fotos reales de medleys largos (cámara y galería) antes de aprobar `Hecho` y autorizar `git push`.
- El OCR en dispositivo depende de la calidad/iluminación de la foto manuscrita o impresa, mitigado con edición directa del texto OCR y edición por tarjeta antes de confirmar.

## Cómo probar (Luis)
1. Abrir la app en iPhone e ir a la pestaña **Medleys**.
2. Tocar el botón **Medley desde foto** (en la barra superior o en el estado vacío).
3. Agregar 2 o más fotos de un medley largo (desde Cámara o Galería) o editar el texto detectado si se desea ajustar manualmente.
4. Revisar las tarjetas detectadas: confirmar que las canciones ya existentes aparecen marcadas como `En biblioteca` y las faltantes aparecen como `Nueva → Biblioteca` con campos editables de título, autor, fuente y tonalidad sugerida, junto con la propuesta armónica y puentes del agente.
5. Probar primero **Descartar** (o retroceder sin confirmar) y verificar que no se creó ni el medley ni canciones nuevas en la biblioteca.
6. Repetir confirmando el guardado y verificar que las canciones nuevas quedaron en **Biblioteca** y el medley completo se abrió en `MedleyEditorPage` con sus tonos y puentes listos.
