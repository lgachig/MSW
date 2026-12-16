# Historial de MSW-45

- 2026-12-16 11:34: Estado: Por hacer -> En curso
- 2026-12-16 11:34: Alcance: 1) Aviso de privacidad y consentimiento antes de subir imágenes a la nube (primer uso y cada intento si no está aceptado). 2) Opción explícita de rechazar / procesar solo en el dispositivo (OCR local) sin enviar imagen alguna. 3) Ajuste persistente en configuración para cambiar o revocar el consentimiento.
- 2026-12-16 11:41: Estado: En curso -> En pruebas
- 2026-12-16 11:41: pruebas: flutter analyze sin errores y 275/275 pruebas pasan (7 nuevas de MSW-45 en privacy_consent_repository_test.dart y privacy_consent_test.dart).
- 2026-12-16 11:41: Estado: En pruebas -> En verificación
- 2026-12-16 11:41: verificación: APROBADO. Sin consentimiento explícito no se envía ninguna imagen a la nube (bloqueado en UI, AiGuardService y PhotoQueueProcessor); opción Solo en el dispositivo y ajuste persistente en PrivacySettingsPage verificados; 0 imports de Flutter en music_engine.
- 2026-12-16 11:41: Estado: En verificación -> Listo para prueba de Luis

## Resumen
Se implementó **MSW-45: Aviso de privacidad y consentimiento**, garantizando que ninguna fotografía de canción o medley se envíe al backend ni a proveedores de IA en la nube sin el consentimiento explícito y persistente del usuario. En el primer uso (o mientras no exista consentimiento aceptado) se muestra el aviso de privacidad con las opciones **Aceptar y subir con IA**, **Solo en el dispositivo** o **Cancelar**; al elegir solo dispositivo o cancelar, no se realiza ninguna subida (tampoco desde la cola offline en segundo plano), y el usuario puede cambiar o revocar su preferencia en cualquier momento desde la pantalla **Privacidad y consentimiento de IA**.

## Rama y commits
- Rama: `feature/MSW-45` (creada desde `develop` en `1392baf`)
- Commit de implementación y pruebas: `6ae7d77` (`MSW-45: add privacy notice, cloud consent guard, and device-only settings`)

## Cambios principales
- `musicsundayworship/lib/data/database.dart` y `database.g.dart`: nueva tabla Drift `AppPreferences` y migración `schemaVersion` v8 → v9.
- `musicsundayworship/lib/data/privacy_consent_repository.dart`: enum `CloudAiConsentStatus` (`undecided`, `accepted`, `deviceOnly`), `DriftPrivacyConsentRepository`, `InMemoryPrivacyConsentRepository` y providers (`privacyConsentRepositoryProvider`, `cloudAiConsentProvider`).
- `musicsundayworship/lib/features/capture/privacy_consent_dialog.dart`: helper `ensureCloudAiConsent` y diálogo `showCloudAiConsentDialog` (`key: cloud-ai-consent-dialog`) con las opciones **Cancelar**, **Solo en el dispositivo** y **Aceptar y subir con IA**.
- `musicsundayworship/lib/features/capture/privacy_settings_page.dart`: pantalla `PrivacySettingsPage` para consultar y cambiar en cualquier momento entre **Solo en el dispositivo (OCR local)**, **Permitir IA en la nube** y **Preguntar en el próximo uso**.
- `musicsundayworship/lib/features/capture/ai_guard_service.dart` y `offline_photo_queue.dart`: `CloudAiConsentException` y bloqueo defensivo tanto en `AiGuardService.runGuardedRemoteAi` (registrando decisión `bloqueada` en `AiActivityLogs`) como en `PhotoQueueProcessor` (`processPendingQueue` y `retryItem`) para impedir cualquier subida silenciosa sin consentimiento.
- Integración en pantallas: `song_photo_page.dart`, `medley_from_photo_page.dart`, `library_page.dart` (botón `open-privacy-settings-button` en AppBar y verificación en sincronización/reintento de cola) y `ai_activity_page.dart` (acceso directo en AppBar).
- Pruebas nuevas: `musicsundayworship/test/data/privacy_consent_repository_test.dart` y `musicsundayworship/test/features/capture/privacy_consent_test.dart`.

## Resultado de pruebas
- `flutter analyze` (en `musicsundayworship/`): `No issues found! (ran in 4.0s)`.
- `flutter test` (en `musicsundayworship/`): `00:48 +275: All tests passed!` (`275` pruebas pasaron, `0` fallaron; incluye 7 pruebas nuevas para MSW-45 y ajuste de consentimiento aceptado en los tests previos de captura con IA remota).

## Verificación
- Estado de ticket: `Listo para prueba de Luis`.
- Bloqueo sin consentimiento verificado: con estado `undecided` o `deviceOnly`, ninguna llamada alcanza `RemoteDigitizeService.digitize`, `MedleyDigitizeService.digitizeMedley` ni `PhotoQueueProcessor.processPendingQueue` / `retryItem`, y las invocaciones bloqueadas en `AiGuardService` quedan trazadas con decisión `bloqueada`.
- Continuidad local verificada: al elegir **Solo en el dispositivo**, el usuario conserva operativo el OCR en el dispositivo y los asistentes locales.
- Pureza de dominio: `grep -rn "package:flutter" musicsundayworship/lib/music_engine/` devolvió `0` coincidencias.

## Decisiones tomadas
- La preferencia se almacena en una tabla general `AppPreferences` en Drift v9 para persistir de forma local y reactiva sin añadir nuevas dependencias nativas de plataforma.
- El bloqueo de consentimiento se aplica en doble capa: antes de iniciar la subida en la UI (`ensureCloudAiConsent`) y en la capa de servicios (`AiGuardService` y `PhotoQueueProcessor`), evitando incluso envíos automáticos al reabrir la app si hay fotos en la cola offline.
- Cuando en un test de widget legacy no se sobrepasa SQLite (`MissingPluginException`), `PhotoQueueProcessor` adopta postura segura (`false`) para no subir sin permiso, mientras el diálogo solicita confirmación en pantalla.

## Pendientes y riesgos
- Falta validación manual de Luis en dispositivo físico iPhone/iOS rechazando el aviso inicial y comprobando que la foto no se sube, usando OCR local y cambiando luego la preferencia desde **Privacidad e IA**.

## Cómo probar (Luis)
1. Abrir la app en iPhone e ir a **Biblioteca → Digitalizar desde foto** (o **Medleys → Medley desde foto**), tomar/recortar una foto y tocar **Analizar foto con IA**.
2. Verificar que en el primer uso aparece el **Aviso de privacidad e IA en la nube**. Elegir **Solo en el dispositivo** (o **Cancelar**) y confirmar que **no se sube la foto** (ni aparece actividad en el servidor) y que **Digitalizar con OCR (en el dispositivo)** sigue funcionando normalmente.
3. Tocar el ícono de escudo/privacidad en la barra superior de **Biblioteca** (o de la pantalla de foto/registro de IA) para abrir **Privacidad y consentimiento de IA**.
4. Cambiar la preferencia entre **Solo en el dispositivo**, **Permitir IA en la nube** y **Preguntar en el próximo uso**, y comprobar que si vuelve a estar en **Solo en el dispositivo**, ni siquiera al sincronizar la cola offline se envía la foto.
