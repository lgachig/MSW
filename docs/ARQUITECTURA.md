# Arquitectura del Sistema — Music Sunday Worship (MSW)

Este documento describe la arquitectura técnica de **Music Sunday Worship (MSW)**, sus capas, el motor musical puro en Dart, los agentes de IA y sus barreras de seguridad/privacidad, el backend FastAPI, las decisiones técnicas tomadas y las métricas verificadas del proyecto.

---

## 1. Principios y objetivos de arquitectura

1. **Offline-first para el escenario y el ensayo:** Todo el repertorio (canciones, arreglos, tonalidades, estructuras, listas de servicio, medleys, registro de actividad y preferencias) vive localmente en SQLite mediante Drift. El ensayo no depende de conexión a internet ni de llamadas a la nube.
2. **Motor musical desacoplado de la UI:** `musicsundayworship/lib/music_engine/` es Dart puro (`0` imports de `package:flutter`), lo que permite probar transposición, detección de tonalidad, detección de acordes, sugerencia de estructura/tempo y controlador de ensayo sin emulador ni widgets.
3. **IA protegida, auditable y con consentimiento explícito:**
   - La aplicación nunca envía fotos a la nube sin consentimiento explícito (`CloudAiConsentStatus`).
   - Las claves de proveedores IA (`GEMINI_API_KEY`, `GEMINI_API_KEYS`, `OPENAI_API_KEY`) residen únicamente en el backend FastAPI (`backend/app/`), nunca en el binario Flutter.
   - Todas las decisiones asistidas (locales o remotas) pasan por un flujo de revisión humana antes de guardarse definitivamente y quedan registradas en `AiActivityLogs`.
4. **Control de costos y resiliencia:** Límite diario por defecto de 10 solicitudes en app (`MSW_AI_DAILY_LIMIT`) y en backend (`DAILY_REQUEST_LIMIT`), reintentos con backoff exponencial (`[1s, 2s]`), rotación de claves Gemini ante 429/5xx y cola offline de fotos (`PhotoQueueItems`) cuando no hay red.

---

## 2. Arquitectura por capas

```mermaid
flowchart TB
    subgraph App["Aplicación Flutter (musicsundayworship/lib)"]
        UI["UI / Pantallas (features/* + theme/)"]
        State["Estado y Guardias (Riverpod + AiGuardService + PrivacyConsent)"]
        Data["Persistencia Local (data/* — Drift SQLite v9, 11 tablas)"]
        Engine["Motor Musical Puro (music_engine/* — Dart puro, 0 imports Flutter)"]
        DeviceOCR["OCR Local (MlKitDeviceOcrService)"]
    end

    subgraph Backend["Backend FastAPI (backend/app)"]
        API["main.py (/health, /usage, /digitize, /digitize-medley)"]
        Quota["quota.py (DailyQuota SQLite + SHA-256 IP + ai_trace_logs)"]
        Providers["provider.py (GeminiSongDigitizer / OpenAISongDigitizer)"]
    end

    UI --> State
    State --> Data
    State --> Engine
    State --> DeviceOCR
    State -->|"HTTPS multipart + X-Device-Id"| API
    API --> Quota
    API --> Providers
```

### 2.1 Capa de dominio musical (`musicsundayworship/lib/music_engine/`)

Implementada en Dart puro sin dependencia de Flutter:

| Módulo | Responsabilidad |
| --- | --- |
| `note_name.dart`, `chord.dart`, `music_key.dart` | Representación de notas, alteraciones (`#`/`b`), acordes con bajos (`C/E`), tonalidades mayores/menores y notación española opcional. |
| `transposer.dart` | Transposición cromática por semitonos y ajuste enarmónico según tonalidad destino. |
| `music_key_detector.dart`, `chord_line_detector.dart` | Detección heurística de líneas de acordes frente a letra e inferencia de tonalidad musical. |
| `song_structure.dart` | Modelo de arreglos y secciones (`Intro`, `Verso`, `Coro`, `Puente`, `Final`, etiquetas personalizadas) con soporte de estilos/colores por sección. |
| `lyrics_structure_suggester.dart` | Agente determinista local que detecta secciones en letras pegadas o reconocidas por OCR. |
| `tempo_suggester.dart` | Sugerencia de rango de BPM según contenido/energía de la canción (`aditivo/explicable`). |
| `time_signature.dart`, `tap_tempo.dart`, `visual_metronome.dart` | Compases (`4/4`, `3/4`, `6/8`, etc.), cálculo de BPM por toques (*Tap Tempo*) y estado del metrónomo visual. |
| `rehearsal_plan.dart`, `rehearsal_flow_controller.dart` | Plan de ensayo por canción/setlist y navegación entre canciones/secciones en vivo. |
| `medley.dart`, `medley_agent.dart` | Modelo de popurrís/medleys, compatibilidad armónica entre tonalidades y cálculo de transposición automática para encadenar canciones. |

### 2.2 Capa de datos locales (`musicsundayworship/lib/data/`)

La base de datos Drift (`AppDatabase` en `database.dart`) se encuentra en **`schemaVersion = 9`** y define **11 tablas**:

1. `Songs`: título, tonalidad original, tonalidad preferida, BPM, compás, notas, origen, timestamps.
2. `Sections`: secciones de la canción (orden, etiqueta, estilo visual, referencia).
3. `Lines`: líneas de texto y tipo dentro de cada sección.
4. `ChordPlacements`: posición exacta de cada acorde sobre cada línea (índice de carácter + símbolo).
5. `Arrangements`: arreglos/estructuras alternativas por canción.
6. `PhotoQueueItems`: cola de imágenes pendientes de digitalización offline/reintento.
7. `Playlists`: listas de servicio dominical (nombre, fecha, estado de preparación).
8. `PlaylistItems`: canciones ordenadas dentro de cada playlist con su tonalidad/arreglo de servicio.
9. `Medleys`: popurrís guardados con secuencia de canciones y transiciones armónicas.
10. `AiActivityLogs`: bitácora local de trazabilidad (agente, decisión, entrada resumida, confianza, estado aceptado/editado/descartado).
11. `AppPreferences`: preferencias persistidas (tema `light`/`dark`/`system` y estado de consentimiento `CloudAiConsentStatus`).

Repositorios principales:
- `DriftSongRepository` (`song_repository.dart`)
- `DriftPlaylistRepository` (`playlist_repository.dart`, con `PreparedServicePlaylist`)
- `DriftMedleyRepository` (`medley_repository.dart`)
- `DriftAiTraceRepository` (`ai_trace_repository.dart`, expone `aiDailyLimitProvider` con valor por defecto `10` desde `MSW_AI_DAILY_LIMIT`)
- `DriftPrivacyConsentRepository` (`privacy_consent_repository.dart`)
- `DriftThemeRepository` (`theme_repository.dart`, expone `appThemeModeProvider`)
- `DriftPhotoQueueRepository` (`offline_photo_queue.dart`)

### 2.3 Capa de tema y presentación (`musicsundayworship/lib/theme/` y `lib/features/`)

- **Tema (`app_theme.dart`):** `AppTheme.light()` y `AppTheme.dark()` con extensiones semánticas (`AppTheme.statusTones()` y `AppTheme.chipTones()`) para badges de tonalidad, secciones y estados de confianza sin depender del brillo hardcodeado.
- **Biblioteca y edición:** `LibraryPage`, `SongDetailPage`, `song_editor_page.dart`, `chord_editor.dart`, `arrangement_editor_page.dart`, `SongStructureEditorPage` (`SectionStyle`).
- **Captura, revisión y privacidad:** `SongPhotoPage`, `SongReviewCorrectionPage`, `PrivacyConsentDialog` (`ensureCloudAiConsent`, `showCloudAiConsentDialog`), `PrivacySettingsPage`, `AiActivityPage`.
- **Ensayo y servicio:** `RehearsalPage` (con `KeepAwakeService` para mantener la pantalla encendida), `VisualMetronomeCard`, `PlaylistsPage`, `playlist_detail_page.dart`, `PlaylistSetlistPage`.
- **Medleys:** `MedleysPage`, `medley_editor_page.dart`, `MedleyFromPhotoPage`, `MedleyPhotoImporter`.

### 2.4 Backend FastAPI (`backend/app/`)

Servicio ligero y sin base de datos externa pesada:
- `main.py`: expone `GET /health`, `GET /usage`, `POST /digitize` y `POST /digitize-medley`. Valida tipo/tamaño de archivo (`MAX_IMAGE_BYTES = 10 MiB`), identifica cuota por `X-Device-Id` (con fallback a IP hasheada) y reintenta la respuesta del proveedor cuando el JSON no cumple el esquema esperado.
- `provider.py`:
  - `GeminiSongDigitizer`: rotación de múltiples claves (`GEMINI_API_KEYS` / `GEMINI_API_KEY`) y reintento con `retry_with_backoff` `(1.0, 2.0)`. Modelo por defecto: `gemini-3.5-flash`.
  - `OpenAISongDigitizer`: proveedor alternativo/fallback. Modelo por defecto: `gpt-6-luna`.
- `quota.py`: `DailyQuota` sobre SQLite (`./data/quotas.sqlite3`), almacena uso diario con hash SHA-256 de IP y tabla `ai_trace_logs`.
- `schemas.py` y `config.py`: contratos Pydantic (`DigitizeResponse`, `MedleyDigitizeResponse`) y configuración vía variables de entorno (`Settings`).

---

## 3. Flujos principales de extremo a extremo

### 3.1 Digitalización de foto (canción individual o medley)

```mermaid
sequenceDiagram
    participant U as Usuario
    participant UI as SongPhotoPage / MedleyFromPhotoPage
    participant Consent as PrivacyConsentRepository
    participant Guard as AiGuardService
    participant OCR as MlKitDeviceOcrService
    participant API as FastAPI (/digitize | /digitize-medley)
    participant Queue as OfflinePhotoQueue
    participant Review as SongReviewCorrectionPage / MedleyEditor

    U->>UI: Selecciona o toma foto(s)
    UI->>Consent: ¿Modo IA en nube aceptado?
    alt undecided
        Consent->>U: showCloudAiConsentDialog()
    end
    alt accepted y usuario elige IA remota
        UI->>Guard: Verificar cuota diaria (default 10) + backoff [1s, 2s]
        alt Sin red o fallo temporal
            Guard->>Queue: Encolar en PhotoQueueItems
        else Cuota disponible y red activa
            Guard->>API: POST multipart (imagen + X-Device-Id)
            API-->>Guard: JSON validado + confianza + trazabilidad
            Guard->>Review: Abrir pantalla de revisión obligatoria
        end
    else deviceOnly o modo OCR local
        UI->>OCR: Reconocer texto en dispositivo (ML Kit Latin)
        OCR-->>Review: Secciones, líneas y acordes heurísticos
    end
    U->>Review: Revisa, corrige e importa
```

**Garantía clave:** Ninguna canción o medley generado por OCR o IA entra directo al catálogo de escenario sin pasar por revisión del músico (`SongReviewCorrectionPage` / `MedleyPhotoImporter`), donde se puede editar título, tonalidad, secciones y acordes.

### 3.2 Flujo de ensayo en vivo

1. Desde la biblioteca o una `PreparedServicePlaylist`, el músico abre `RehearsalPage`.
2. `RehearsalFlowController` construye el `RehearsalSongPlan` respetando la tonalidad preferida/del servicio y la secuencia de secciones del arreglo activo.
3. `KeepAwakeService` evita que el dispositivo se suspenda mientras dura el ensayo.
4. `VisualMetronomeCard` proyecta el pulso visual del compás y BPM asignados sin emitir sonido molesto sobre el audio de la banda, permitiendo ajuste rápido con `TapTempo`.

---

## 4. Agentes de IA, gobernanza y privacidad

| Agente | Ubicación | Naturaleza | Rol y salvaguardas |
| --- | --- | --- | --- |
| **Agente de Digitalización (IA)** | `HttpRemoteDigitizeService` + `backend/app/provider.py` | Remoto (Gemini / OpenAI) | Extrae título, tonalidad, secciones, letra y acordes desde foto de hoja/partitura. Protegido por consentimiento explícito, límite diario (`10`), tamaño máx `10 MiB`, validación de esquema JSON y revisión obligatoria. |
| **Agente de Medleys (IA + Armonía)** | `MedleyPhotoImporter` + `/digitize-medley` + `MedleyAgent` | Híbrido (Remoto + Dart puro) | Digitaliza múltiples canciones de un popurrí desde foto (`MedleyPhotoImporter`) y calcula compatibilidad de tonalidades y transiciones (`MedleyAgent` en Dart puro). |
| **Agente de Estructura** | `LyricsStructureSuggester` (`music_engine/`) | Local determinista | Identifica versos, coros, puentes e intros al pegar letras o procesar OCR local, con cero costo y cero red. |
| **Agente de Tempo** | `TempoSuggester` (`music_engine/`) | Local determinista | Propone BPM inicial orientativo y explicación editable para acelerar la preparación del ensayo. |

**Gobernanza y auditoría:**
- **Privacidad configurable en cualquier momento:** `PrivacySettingsPage` permite cambiar entre modo con IA en nube (`accepted`) y modo solo dispositivo (`deviceOnly`, usando únicamente `MlKitDeviceOcrService` + motor local).
- **Registro de actividad (`AiActivityPage`):** cada intervención queda trazada con fecha, tipo de agente, nivel de confianza y decisión del usuario (`AiDecision`), permitiendo auditar cómo colaboró la IA.

---

## 5. Decisiones técnicas registradas

Las decisiones de arranque del proyecto están en [`docs/DECISIONES_TECNICAS.md`](DECISIONES_TECNICAS.md). A continuación se resumen las decisiones clave hasta el cierre de documentación:

| Decisión | Elección adoptada | Justificación |
| --- | --- | --- |
| **Framework y estado** | Flutter (`3.47.8`) + Riverpod + `go_router` | Productividad multiplataforma iOS/Android con estado reactivo tipado. |
| **Base de datos local** | Drift (SQLite) en `schemaVersion = 9` | Consultas tipadas, migraciones versionadas y operación 100% offline. |
| **Motor musical aislado** | `lib/music_engine/` sin `package:flutter` | Garantiza pruebas unitarias rápidas en Dart puro y reutilización sin acoplar UI. |
| **Proxy backend para IA** | FastAPI + Gemini (`gemini-3.5-flash`) / OpenAI (`gpt-6-luna`) | Evita exponer API keys en la app móvil, centraliza cuota por dispositivo y valida esquemas JSON. |
| **Privacidad por defecto** | Consentimiento explícito + modo solo dispositivo (`MlKitDeviceOcrService`) | El usuario decide si sus fotos salen del dispositivo; siempre existe ruta offline gratuita. |
| **Separación QA / Prod sin flavors nativos (MSW-47)** | Uso de `--dart-define` (`MSW_DIGITIZE_API_URL`, `MSW_AI_DAILY_LIMIT`) | La app funciona con el identificador actual (`com.example.musicsundayworship`) y separar URL/límites por `--dart-define` evita complejidad innecesaria en Xcode/Gradle mientras no exista distribución pública en tiendas. |
| **Aplazamiento de TestFlight (MSW-48)** | Documentado para fase posterior | Publicar en TestFlight requiere cuenta activa de Apple Developer de pago; se priorizó estabilidad, documentación y demostración funcional en dispositivo físico. |

---

## 6. Métricas verificadas del sistema

Métricas comprobadas directamente sobre el repositorio:

- **Suite Flutter (`cd musicsundayworship && flutter test`):** `280/280` pruebas aprobadas (`0` fallos).
- **Análisis estático (`cd musicsundayworship && flutter analyze`):** `No issues found!`.
- **Aislamiento del motor musical (`grep -rn "package:flutter" musicsundayworship/lib/music_engine/`):** `0` coincidencias.
- **Suite Backend (`cd backend && python3 -m unittest discover -s tests`):** `26/26` pruebas aprobadas (`0` fallos).
- **Evaluación de digitalización (`docs/evaluacion/reporte_precision.md`):** `10/10` fotos evaluadas, `70/70` acordes esperados detectados (`100.0%` de precisión en acordes) y `10/10` tonalidades correctas (`APROBADO`).
