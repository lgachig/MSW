# Guion de Video Demostrativo (MSW-50)

Guion preparado para grabar una demostración continua de **2 a 3 minutos** en iPhone físico (o emulador con modo oscuro activado), mostrando el flujo completo desde la privacidad y digitalización por foto hasta el ensayo en vivo.

---

## 1. Preparación previa antes de grabar

- [ ] Activar **Modo Oscuro** en la app o en iOS (luce mejor en escenario y resalta `AppTheme.dark()`).
- [ ] Tener levantado el backend FastAPI (local o remoto) con `GET /health` respondiendo `200 OK` y apuntado con `--dart-define=MSW_DIGITIZE_API_URL=...`.
- [ ] Tener una hoja impresa o manuscrita con letra y acordes (sin datos personales sensibles) lista frente a la cámara o en galería.
- [ ] Verificar que la app tenga canciones previas en la biblioteca para mostrar transposición, playlists y medleys sin tiempos muertos.
- [ ] Silenciar notificaciones del teléfono (modo *No molestar*).

---

## 2. Guion escena por escena (objetivo: ~2:35 min)

| Tiempo | Escena / Pantalla | Acción en pantalla | Puntos clave a narrar |
| --- | --- | --- | --- |
| **0:00 – 0:20** | **1. Biblioteca y Modo Oscuro** (`LibraryPage`) | Abrir la app mostrando la lista de canciones, tonalidades y barra de búsqueda. Cambiar rápidamente o mostrar el tema oscuro de escenario. | "Music Sunday Worship es una app offline-first para músicos de iglesia: organiza canciones, tonalidades, listas dominicales y medleys incluso sin internet en el altar." |
| **0:20 – 0:50** | **2. Consentimiento de Privacidad y Captura** (`SongPhotoPage` + `PrivacyConsentDialog`) | Tocar digitalizar desde foto; mostrar el diálogo de consentimiento de IA en nube vs OCR local en dispositivo (`MlKitDeviceOcrService`). Capturar o elegir la foto de la hoja de acordes. | "Antes de enviar cualquier foto a la nube, la app exige consentimiento explícito. El backend FastAPI protege las API keys, aplica límite diario de solicitudes y valida el esquema JSON." |
| **0:50 – 1:20** | **3. Revisión, Edición y Transposición** (`SongReviewCorrectionPage` + `SongDetailPage`) | Mostrar la canción digitalizada en pantalla de revisión: corregir o confirmar título/tonalidad y guardar. En el detalle, subir o bajar semitonos para transponer acordes al instante. | "Ninguna salida de IA entra a ciegas: el músico revisa, confirma y luego el motor musical en Dart puro transpone tonalidades y acordes manteniendo la alineación sobre la letra." |
| **1:20 – 1:45** | **4. Editor de Estructura** (`SongStructureEditorPage`) | Abrir el arreglo/estructura, reordenar o duplicar una sección (`Verso`, `Coro`, `Puente`) y destacar los estilos visuales por sección. | "Cada canción puede tener arreglos claros por secciones con etiquetas y colores consistentes para leer rápido durante el servicio." |
| **1:45 – 2:10** | **5. Modo Ensayo y Pulso Visual** (`RehearsalPage` + `VisualMetronomeCard`) | Entrar a modo ensayo desde una canción o playlist. Mostrar el metrónomo visual latiendo al BPM, probar `Tap Tempo` y avanzar entre secciones. | "En el ensayo la pantalla permanece despierta y el metrónomo visual marca el compás sin ruido de clic, permitiendo ajustar BPM con Tap Tempo." |
| **2:10 – 2:30** | **6. Playlists, Medleys y Trazabilidad IA** (`PlaylistsPage`, `MedleysPage`, `AiActivityPage`) | Mostrar brevemente una lista dominical o medley encadenado y abrir `AiActivityPage` + `PrivacySettingsPage`. | "Los popurrís calculan compatibilidad armónica entre canciones, y en Actividad de IA queda trazada cada decisión con control total del límite diario y privacidad." |
| **2:30 – 2:45** | **Cierre** | Volver a la vista principal o mostrar repositorio/documentación. | "Todo está respaldado por 280 pruebas en Flutter, 26 en FastAPI y arquitectura desacoplada lista para escenario." |

---

## 3. Consejos de grabación en iPhone

1. **Grabación:** Usar el grabador nativo de pantalla de iOS (`Centro de control -> Grabación de pantalla`) o QuickTime Player por cable en macOS (`Archivo -> Nueva grabación de vídeo` seleccionando el iPhone).
2. **Resolución recomendada:** Formato vertical (`9:16`) o captura limpia en `1080p` a `30/60 fps`.
3. **Ubicación sugerida del archivo final:** Si decides incluir un enlace o clip corto en el portafolio, guárdalo fuera del repo si supera unos pocos MB (ej. YouTube oculto, Loom o GitHub Releases) y enlázalo desde el `README.md`, manteniendo el repositorio ligero.
