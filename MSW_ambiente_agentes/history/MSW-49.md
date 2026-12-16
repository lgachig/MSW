# Historial de MSW-49

- 2026-12-16 13:55: Estado: Por hacer -> En curso
- 2026-12-16 13:55: Alcance: Actualizar README.md principal para portafolio (funcionalidades implementadas, arquitectura resumida, guía de ejecución QA/Prod y pruebas, y checklist de capturas de pantalla).
- 2026-12-16 15:38: Estado: En curso -> En pruebas
- 2026-12-16 15:38: Estado: En pruebas -> En verificación
- 2026-12-16 15:38: Estado: En verificación -> Listo para prueba de Luis

## Resumen
Se actualizó el `README.md` principal del repositorio con enfoque de portafolio profesional (funcionalidades implementadas, métricas verificadas, arquitectura resumida, instrucciones de ejecución para backend FastAPI y app Flutter en QA/Producción vía `--dart-define`) y se creó la guía estructurada de 6 capturas en `docs/capturas/README.md`.

## Rama y commits
- Rama: `feature/MSW-49` (desde `develop` en `b7c1e03`).
- Commit de entregables: `17e940e` (`MSW-49: update portfolio README and screenshot guide`).

## Cambios principales
- `README.md`: reescritura completa con descripción de funcionalidades, enlaces a `docs/ARQUITECTURA.md`, `docs/GUION_VIDEO_DEMO.md`, `docs/capturas/README.md`, instrucciones de arranque de `backend/` y `musicsundayworship/` (`--dart-define=MSW_DIGITIZE_API_URL` y `MSW_AI_DAILY_LIMIT`), y comandos de verificación.
- `docs/capturas/README.md`: guía y checklist para capturar los 6 pantallazos (`01_biblioteca_modo_oscuro.png` a `06_trazabilidad_privacidad.png`) sin datos personales ni secretos.

## Resultado de pruebas
- `cd musicsundayworship && flutter analyze`: `No issues found! (ran in 3.9s)`.
- `cd musicsundayworship && flutter test`: `00:19 +280: All tests passed!`.
- `cd backend && python3 -m unittest discover -s tests`: `Ran 26 tests in 0.372s` — `OK`.

## Verificación
- `grep -rn "package:flutter" musicsundayworship/lib/music_engine/`: `0 matches`.
- `ls -la docs/ docs/capturas/`: verifica presencia de `README.md`, `docs/capturas/README.md`, `docs/ARQUITECTURA.md` y `docs/GUION_VIDEO_DEMO.md`.

## Decisiones tomadas
- Se documentó la separación QA vs Producción mediante `--dart-define` sobre el identificador actual (`com.example.musicsundayworship`), conforme a la decisión de Luis de no implementar flavors nativos (`MSW-47`) ni subir aún a TestFlight (`MSW-48`).
- Se dejó `docs/capturas/README.md` como checklist exacto de 6 archivos para que Luis agregue las capturas reales tomadas desde su iPhone físico sin exponer información personal.

## Pendientes y riesgos
- Pendiente captura manual de los 6 PNGs reales por parte de Luis en `docs/capturas/` (sin incluir datos personales).
- Pendiente confirmación de Luis para `git push` de la rama `feature/MSW-49` y para marcar `MSW-49` como `Hecho`.

## Cómo probar (Luis)
1. Abrir `README.md` y verificar que los enlaces, instrucciones de arranque (`backend/` y `musicsundayworship/` con `--dart-define`) y métricas reflejen el proyecto.
2. Revisar `docs/capturas/README.md`, tomar las 6 capturas desde el iPhone en modo oscuro y guardarlas en `docs/capturas/` con los nombres indicados.
