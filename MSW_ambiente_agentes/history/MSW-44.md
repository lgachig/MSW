# Historial de MSW-44

- 2026-12-01 19:55: Estado: Por hacer -> En curso
- 2026-12-01 19:55: Alcance: 1) Registro persistente de trazabilidad de agentes IA (agente, entrada, salida propuesta y decisión del usuario: aceptada/editada/descartada) y pantalla/vista para consultar historial. 2) Tope diario de uso de IA con bloqueo claro al superar el límite y reintentos con espera (backoff) en solicitudes transitorias, tanto en app Flutter como en backend.
- 2026-12-01 20:29: Estado: En curso -> En pruebas
- 2026-12-01 20:29: pruebas: flutter analyze sin errores y 266/266 pruebas Flutter pasan (8 nuevas de MSW-44); backend unittest 26/26 pasan (3 nuevas de backoff y GET /usage).
- 2026-12-01 20:29: Estado: En pruebas -> En verificación
- 2026-12-01 20:29: verificación: APROBADO. Tope diario bloquea tras alcanzar el límite antes de enviar a IA remota; reintentos con espera exponencial (1s -> 2s) verificados en cliente y backend; cada propuesta registra agente, entrada, salida y decisión; 0 imports de Flutter en music_engine; sin secretos ni bytes en trazas.
- 2026-12-01 20:29: Estado: En verificación -> Listo para prueba de Luis

## Resumen
Se implementó **MSW-44: Trazabilidad y límites de uso de la IA**, dotando a MusicSundayWorship (app Flutter + backend FastAPI) de un registro persistente de cada ejecución de agentes IA y asistentes locales (agente, entrada resumida, salida propuesta, reintentos usados y decisión del usuario: `pendiente`, `aceptada`, `editada`, `descartada`, `bloqueada`, `error`), una pantalla dedicada (`AiActivityPage`) accesible desde la barra superior de Biblioteca para auditar todo el historial y el consumo diario, tope diario configurable que bloquea nuevas llamadas remotas al alcanzar el límite sin afectar los agentes locales ni el OCR en dispositivo, y reintentos controlados con espera exponencial (`1s → 2s`) ante fallos transitorios en ambos extremos.

## Rama y commits
- Rama: `feature/MSW-44` (creada desde `develop` en `6b1599d`)
- Commit de implementación y pruebas: `7c8b4d5` (`MSW-44: implement AI traceability logs, daily usage cap, and retry backoff`)

## Cambios principales
- `musicsundayworship/lib/data/database.dart` y `database.g.dart`: nueva tabla Drift `AiActivityLogs` y migración `schemaVersion` v7 → v8.
- `musicsundayworship/lib/data/ai_trace_repository.dart`: enum `AiDecision`, modelos `AiTraceEntry` y `AiUsageStats`, repositorio SQLite `DriftAiTraceRepository`, implementación en memoria `InMemoryAiTraceRepository` y providers (`aiDailyLimitProvider` configurable con `MSW_AI_DAILY_LIMIT` por defecto `10`, `aiTraceRepositoryProvider`, `aiActivityStreamProvider`).
- `musicsundayworship/lib/features/capture/ai_guard_service.dart`: `AiDailyLimitException` y servicio `AiGuardService` (`runGuardedRemoteAi`, `recordLocalProposal`, `markDecision`, `isTransientError`) con tope diario previo al envío remoto, backoff exponencial (`1s`, `2s`) para timeouts/429/5xx y fallo rápido en `SocketException` offline.
- `musicsundayworship/lib/features/capture/ai_activity_page.dart` y `musicsundayworship/lib/features/library/library_page.dart`: pantalla `AiActivityPage` (botón `open-ai-activity-button` en Biblioteca) con tarjeta de cuota diaria (`Disponible` / `Bloqueado hoy`), filtros (`Todas`, `IA nube`, `Agentes locales`) y tarjetas con entrada, propuesta de salida, reintentos y decisión final.
- Integración en flujos de agentes: `song_photo_page.dart` + `song_review_correction_page.dart` (`Agente de Digitalización (IA)` diferenciando `aceptada`, `editada` y `descartada`), `medley_from_photo_page.dart` (`Agente de Medleys (IA)` y `Agente de Medleys`), `visual_metronome_card.dart` (`Agente de Tempo`) y `song_structure_editor_page.dart` (`Agente de Estructura`).
- `backend/app/provider.py`, `backend/app/quota.py`, `backend/app/main.py`: helper `retry_with_backoff` en `OpenAISongDigitizer` y `GeminiSongDigitizer` (`1.0s → 2.0s` para `TimeoutException`, `TransportError` y estados `429/500/502/503/504`), tabla SQLite `ai_trace_logs` en `DailyQuota` (sin IPs, secretos ni bytes de imagen) y endpoint `GET /usage` con resumen diario y últimas trazas.

## Resultado de pruebas
- `backend`: `python3 -m unittest discover -s tests` → `Ran 26 tests in 0.151s OK` (3 nuevas en `test_provider.py` y `test_api.py`).
- `flutter analyze` (en `musicsundayworship/`): `No issues found! (ran in 3.6s)`.
- `flutter test` (en `musicsundayworship/`): `00:15 +266: All tests passed!` (8 nuevas en `ai_trace_repository_test.dart`, `ai_guard_service_test.dart` y `ai_activity_page_test.dart`).

## Verificación
- Estado de ticket: `Listo para prueba de Luis`.
- Pureza de dominio: `grep -rn "package:flutter" musicsundayworship/lib/music_engine/` devolvió `0` coincidencias.
- Tope diario verificado: bloquea nuevas solicitudes remotas tras agotar el límite tanto en Flutter (`AiDailyLimitException`) como en backend (`HTTP 429` + registro `blocked_daily_limit`), manteniendo activos el OCR en dispositivo y los agentes locales.
- Reintentos con espera exponencial (`1s → 2s`) verificados ante errores transitorios (`TimeoutException`, `503`, `429`) sin esperar en fallos offline (`SocketException`) ni en errores `400/415/422`.
- Trazabilidad completa verificada para propuestas remotas y locales (`pendiente` → `aceptada` / `editada` / `descartada` / `bloqueada` / `error`) sin almacenar bytes de imágenes, IPs en claro ni llaves API.

## Decisiones tomadas
- Los agentes locales sin red (`Agente de Tempo`, `Agente de Estructura`, `Agente de Medleys`) se registran con `isRemoteAi: false` para dar visibilidad completa de sus propuestas sin consumir el tope diario reservado a llamadas de costo en la nube.
- `SocketException` falla rápido sin backoff en el cliente para que la foto pase de inmediato a `OfflinePhotoQueue` cuando no hay conectividad.
- El historial de UI actualiza primero la respuesta visual del usuario (tempo, estructura, review de medley) y registra la traza en SQLite sin bloquear la interacción.

## Pendientes y riesgos
- Falta validación manual de Luis en dispositivo iPhone/iOS revisando la pantalla **Registro y límites de IA** tras digitalizar, editar o descartar una canción y verificar el bloqueo al alcanzar el límite diario (`MSW_AI_DAILY_LIMIT` / `DAILY_REQUEST_LIMIT`).
- Si en algún widget test futuro no se sobrescribe `appDatabaseProvider`, se debe proveer `InMemoryAiTraceRepository()` vía `aiTraceRepositoryProvider` (análogo a `InMemoryPhotoQueueRepository`).

## Cómo probar (Luis)
1. Abrir la app en iPhone y en **Biblioteca** tocar el ícono de analíticas (`Registro y límites de IA`) en la barra superior para ver el contador diario disponible (`0 / 10` por defecto, o el configurado con `--dart-define=MSW_AI_DAILY_LIMIT=...`).
2. Digitalizar una canción desde foto con IA (o probar **Agente de Tempo** / **Agente de Estructura** / **Agente de Medleys**), editar algún campo y guardar (o descartar otra propuesta).
3. Volver a **Registro y límites de IA** y comprobar que cada ejecución muestra el agente, la entrada, la salida propuesta, posibles reintentos y la decisión final (`Editada y guardada`, `Aceptada` o `Descartada`), además de funcionar los filtros **Todas**, **IA nube** y **Agentes locales**.
4. Opcionalmente compilar con `--dart-define=MSW_AI_DAILY_LIMIT=1` (o configurar `DAILY_REQUEST_LIMIT=1` en el backend) para confirmar que la segunda digitalización con IA se bloquea mostrando el mensaje de límite diario, registra el estado `Bloqueada por límite` / `Bloqueado hoy`, y permite seguir usando OCR en dispositivo y agentes locales; consultar también `GET /usage` en el backend.
- 2026-12-16 11:28: fix: corregido error de DropdownButton<SongStructure> en SongDetailPage al crear o duplicar estructura desde un arreglo o el editor; flutter analyze sin errores y 268/268 pruebas Flutter pasan.
