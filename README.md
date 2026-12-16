# MusicSundayWorship (MSW)

Aplicación móvil offline-first en **Flutter** diseñada para músicos y líderes de alabanza: digitaliza canciones con acordes desde una fotografía (con OCR local o IA multimodal opcional), transpone al instante entre tonalidades y notación americana/latina, organiza playlists por servicio y medleys con puentes armónicos, y guía el ensayo en vivo con avance automático al compás y tema oscuro para escenario.

**Autor:** Luis  
**Stack principal:** Flutter · Dart · Riverpod · Drift (SQLite) · Google ML Kit · FastAPI · Gemini / OpenAI

---

## Funcionalidades principales

### 1. Biblioteca offline-first y editor musical
- **Biblioteca local (SQLite/Drift):** búsqueda por título o autor, filtros por tonalidad y etiqueta, ordenamiento y eliminación con confirmación.
- **Editor de acordes sobre la letra (`ChordEditor`):** colocación precisa por columna, edición de arreglos propios sin sobrescribir la versión original y metadatos obligatorios de procedencia (`autor` y `fuente`).
- **Motor musical en Dart puro (`lib/music_engine/`):** sin dependencias de Flutter; soporta notación americana (`C`, `F#m7`, `G/B`) y latina (`Do`, `Fa#m7`, `Sol/Si`), transposición exacta por semitonos o entre tonalidades, acordes complejos y detección de tonalidad.

### 2. Digitalización desde foto (OCR en dispositivo + IA con respaldo sin internet)
- **Captura y recorte guiado:** cámara o galería con recorte antes de procesar.
- **OCR en dispositivo (Google ML Kit):** extracción 100% offline con clasificación automática de líneas de acordes y letra.
- **Digitalización con IA vía backend (`POST /digitize` y `POST /digitize-medley`):** servicio intermedio en FastAPI que protege las claves en servidor, valida JSON estructurado con Pydantic y permite digitalizar tanto canciones individuales como medleys multi-página.
- **Validación y corrección asistida (`SongReviewCorrectionPage`):** vista lado a lado (foto vs texto), verificación de acordes válidos, detección de inconsistencias armónicas y confirmación obligatoria antes de guardar.
- **Cola offline (`OfflinePhotoQueue`):** si falla la red al usar IA, guarda la foto localmente y la procesa al recuperar conexión (respetando el consentimiento de privacidad).

### 3. Estructura, metrónomo visual y Modo Ensayo
- **Editor de estructura (`SongStructureEditorPage`):** reordenamiento con *drag & drop*, contador de repeticiones (`Coro x3`), múltiples versiones de estructura y propuesta automática desde la letra (`LyricsStructureSuggester`).
- **Metrónomo visual (`VisualMetronomeCard`):** tap tempo, compases (`2/4`, `3/4`, `4/4`, `6/8`) y sugerencia de tempo/compás desde el texto (`TempoSuggester`).
- **Modo ensayo (`RehearsalPage`):** vista tipo teleprompter a pantalla completa con avance automático al compás (`RehearsalFlowController`), resaltado de sección y acorde activos, salto rápido en mapa de secciones, ajuste de BPM en vivo y mantenimiento de pantalla encendida (`keep_awake` nativo en iOS/Android).

### 4. Playlists por servicio y Medleys con puentes
- **Playlists por servicio (`PlaylistsPage`):** orden de canciones con tono asignado de la iglesia vs tono original, cálculo automático de diferencia de semitonos (`PreparedServicePlaylist`) y modo setlist continuo.
- **Editor de medleys y Medley desde foto:** unión de canciones con puentes armónicos sugeridos (`MedleyBridge`) y asistente `MedleyAgent` que cruza canciones detectadas con la biblioteca local.

### 5. Gobernanza de IA, privacidad y accesibilidad
- **Trazabilidad y control de costos (`AiActivityPage`):** historial local en `AiActivityLogs` (agente, entrada, salida propuesta, reintentos y decisión del usuario), tope diario configurable (`MSW_AI_DAILY_LIMIT` / `DAILY_REQUEST_LIMIT`) y reintentos con espera exponencial (`1s → 2s`) ante fallos transitorios; el backend expone métricas sanitizadas en `GET /usage`.
- **Privacidad y consentimiento (`PrivacySettingsPage`):** aviso en el primer uso antes de enviar imágenes a la nube, opción permanente **"Solo en el dispositivo"** (bloquea subidas manuales y cola automática) y ajuste reversible en cualquier momento.
- **Accesibilidad y modo oscuro (`AppTheme`):** selector persistente **Sistema / Claro / Oscuro** con paleta de alto contraste para poca luz, objetivos táctiles cómodos, etiquetas `Semantics` para VoiceOver/TalkBack y soporte probado a escala de texto del sistema `2.0x`.

---

## Resultados verificados

| Área | Resultado observado |
|---|---|
| Análisis estático (`flutter analyze`) | `0` errores o advertencias |
| Pruebas Flutter (`flutter test`) | `280 / 280` pruebas aprobadas (incluye motor Dart puro, SQLite Drift, widgets, trazabilidad, privacidad y escala `2.0x` en modo oscuro) |
| Pruebas Backend (`python3 -m unittest discover -s tests`) | `26 / 26` pruebas aprobadas (validación MIME/magic bytes, esquemas, rotación de claves, backoff y `/usage`) |
| Precisión contra fotos de prueba (`docs/evaluacion/reporte_precision.md`) | **100.0%** de acordes esperados (`70/70`) y **10/10** tonalidades correctas |
| Pureza del motor musical (`lib/music_engine/`) | `0` imports de `package:flutter` |

---

## Estructura del repositorio

```text
MSW/
├── README.md
├── docs/
│   ├── ARQUITECTURA.md                          # Arquitectura, flujos, agentes y decisiones
│   ├── DECISIONES_TECNICAS.md                   # Tabla inicial de decisiones aprobadas
│   ├── GUION_VIDEO_DEMO.md                      # Guion paso a paso para video demostrativo (2-3 min)
│   ├── MusicSundayWorship_Documento_Proyecto.pdf
│   ├── capturas/                                # Capturas de pantalla para portafolio (ver guía)
│   ├── evaluacion/                              # Reporte de precisión de digitalización
│   └── fotos-prueba/                            # Corpus de prueba y ground truth
├── backend/                                     # API intermedia FastAPI (Gemini / OpenAI)
│   ├── app/
│   │   ├── config.py
│   │   ├── main.py
│   │   ├── provider.py
│   │   ├── quota.py
│   │   └── schemas.py
│   ├── tests/
│   └── .env.example
└── musicsundayworship/                          # App Flutter
    ├── lib/
    │   ├── data/                                # Esquema Drift v9 y repositorios SQLite
    │   ├── music_engine/                        # Motor musical y agentes puros en Dart
    │   ├── theme/                               # AppTheme (claro y oscuro de alto contraste)
    │   └── features/
    │       ├── library/                         # Biblioteca y cola de digitalización
    │       ├── songs/                           # Detalle, arreglos, editor, foto y revisión IA
    │       ├── structure/                       # Editor de estructura y sugeridor
    │       ├── rehearsal/                       # Metrónomo visual y modo ensayo
    │       ├── playlists/                       # Playlists y setlist por servicio
    │       ├── medleys/                         # Editor de medleys e importador multi-foto
    │       └── capture/                         # OCR local, cliente HTTP, guardas, trazas y privacidad
    └── test/                                    # Suite de pruebas unitarias, SQLite e integración UI
```

---

## Cómo ejecutar el proyecto

### Requisitos previos
- **Flutter SDK** `3.47.8` (canal `stable`) y Dart SDK compatible (`^3.13.7`)
- **Xcode** (para compilar/ejecutar en iOS/iPhone) o Android Studio / SDK (para Android)
- **Python 3.12+** (opcional, solo si deseas levantar el backend de digitalización IA)

### 1. Levantar el backend de digitalización (opcional para IA en la nube)

> La app funciona completamente sin este servicio usando entrada manual y **OCR en el dispositivo**. Configúralo solo si deseas habilitar el análisis multimodal con IA.

```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements-dev.txt
cp .env.example .env
```

Edita `backend/.env` colocando tus claves locales (nunca subas `.env` al repositorio):
- `AI_PROVIDER=gemini` (o `openai`)
- `GEMINI_API_KEYS=clave1,clave2` (o `OPENAI_API_KEY=...`)
- `DAILY_REQUEST_LIMIT=10`

Inicia el servidor:

```bash
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Verifica que responde en `http://127.0.0.1:8000/health` (`{"status":"ok"}`) y consulta el uso diario en `GET /usage`.

### 2. Ejecutar la app Flutter (Desarrollo / QA vs Producción)

Aunque los *flavors* nativos separados (`MSW-47`) y la distribución por TestFlight (`MSW-48`) quedaron documentados para una etapa posterior con cuenta paga de Apple Developer, puedes separar **QA local** y **Producción** directamente mediante parámetros `--dart-define`:

```bash
cd musicsundayworship
flutter pub get
flutter devices
```

#### Ejecución en modo QA / pruebas locales
Apunta a tu backend local o túnel HTTPS de pruebas con un límite diario reducido para validar cuotas:

```bash
flutter run -d <id_dispositivo> \
  --dart-define=MSW_DIGITIZE_API_URL=https://tu-tunel-o-servidor-qa \
  --dart-define=MSW_AI_DAILY_LIMIT=5
```

#### Ejecución / compilación en modo Producción (release)
Apunta a la URL HTTPS productiva del backend y cuota diaria estándar:

```bash
flutter run --release -d <id_dispositivo> \
  --dart-define=MSW_DIGITIZE_API_URL=https://tu-api-produccion \
  --dart-define=MSW_AI_DAILY_LIMIT=10
```

> **Nota para iPhone físico:** usa siempre una URL HTTPS alcanzable desde el teléfono (por ejemplo un túnel o dominio público), nunca `localhost`/`127.0.0.1`. Con una cuenta gratuita de Apple Developer la app instalada por cable/wireless en iPhone expira a los 7 días y basta volver a ejecutar `flutter run`.

### 3. Correr todas las pruebas y verificaciones

```bash
# 1. Pureza del motor musical (debe devolver 0 coincidencias)
grep -rn "package:flutter" musicsundayworship/lib/music_engine/

# 2. Análisis estático y suite Flutter completa
cd musicsundayworship
flutter analyze
flutter test

# 3. Suite del backend FastAPI
cd ../backend
python3 -m unittest discover -s tests -v
```

---

## Capturas de pantalla y demo

Las instrucciones detalladas para agregar las capturas finales del dispositivo están en [`docs/capturas/README.md`](docs/capturas/README.md), y el guion para grabar el video demostrativo completo en [`docs/GUION_VIDEO_DEMO.md`](docs/GUION_VIDEO_DEMO.md).

## Documentación técnica adicional

- [`docs/ARQUITECTURA.md`](docs/ARQUITECTURA.md) — Arquitectura por capas, modelo de datos Drift v9, pipeline de agentes IA, privacidad y decisiones técnicas.
- [`docs/DECISIONES_TECNICAS.md`](docs/DECISIONES_TECNICAS.md) — Registro inicial de decisiones de arquitectura.
- [`docs/evaluacion/reporte_precision.md`](docs/evaluacion/reporte_precision.md) — Evaluación de precisión sobre fotos reales.
- [`backend/README.md`](backend/README.md) — Detalle de configuración y endpoints de la API FastAPI.
