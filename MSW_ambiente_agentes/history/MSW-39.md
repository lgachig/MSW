# Historial de MSW-39

- 2026-11-24 21:34: Estado: Por hacer -> En curso
- 2026-11-24 21:34: Iniciando MSW-39: Modo ensayo con avance automático. Plan: 1) Motor de cálculo de compases y avance rítmico (RehearsalFlowController). 2) Pantalla completa de ensayo con sección actual, siguiente y resaltado de compás/acordes. 3) Controles de pausa/reanudación sin pérdida de tiempo, salto entre secciones y ajuste de BPM. 4) Modo pantalla encendida.
- 2026-11-24 21:41: Implementación completada: 1) RehearsalSongPlan calcula compases y expande repeticiones. 2) RehearsalFlowController gestiona avance al compás, pausa/reanudación sin perder tiempo, saltos y cambio de BPM. 3) RehearsalPage proporciona modo ensayo a pantalla completa con sección actual, aviso de siguiente sección, resaltado de acorde activo, roadmap interactivo y toggle de pantalla encendida. 4) Integrado en SongDetailPage con botón en AppBar y FAB. 5) Pruebas rítmicas con reloj simulado y pruebas de widgets implementadas.
- 2026-11-24 22:32: Corregidos errores de compilación reportados en Xcode/flutter run: 1) Importación de SectionStyle en RehearsalPage. 2) Renombrado de métodos de navegación de sección a goToNextSection/goToPreviousSection para evitar colisión con el getter nextSection. 3) Corrección de lints en analyzer (eliminación de campos e imports no usados). Todo commiteado en feature/MSW-39.
- 2026-11-24 22:48: Ajustes completados según retroalimentación de Luis: 1) Resuelto problema de pérdida de letra al usar estructura: implementación de _findMatchingSongSection multi-nivel (nombre exacto, parcial, por SectionType y raíz léxica) garantizando que ninguna sección quede vacía. 2) Flujo vertical continuo con desplazamiento automático hacia abajo (teleprompter): la canción se muestra completa de arriba a abajo, el compás activo se resalta y se desplaza suavemente hacia abajo, haciendo que lo que ya pasó suba y desaparezca, permitiendo ver lo que viene. 3) Implementado canal nativo keep_awake en iOS (AppDelegate.swift) y Android (MainActivity.kt) para mantener la pantalla realmente encendida, reemplazando el ícono ambiguo por un botón claro de estado con texto.
- 2026-11-24 23:29: Corregido crash fatal en iOS al iniciar la app: AppDelegate accedía a window.rootViewController forzadamente en didFinishLaunchingWithOptions cuando aún era nil. Se migró el registro del canal keep_awake a didInitializeImplicitFlutterEngine utilizando FlutterPluginRegistry/registrar, eliminando el crash y asegurando el soporte en iOS 27+. Commit 7209a9b realizado.
- 2026-11-24 23:51: Corregido error de compilación en Swift (AppDelegate.swift): se desenvolvió de forma segura con if let el opcional FlutterPluginRegistrar antes de acceder a .messenger(). Commit fd74b4f realizado.
- 2026-11-25 00:15: Implementado selector interactivo de versos y secciones al agregar en el editor de estructura: cuando una cancion tiene multiples versos (ej. Verso 1, Verso 2) o se agrega un verso, se muestra un modal bottom sheet con los versos reales y snippet de letra para que el usuario elija exactamente que verso sigue. Agregado menu popup en cada tarjeta de estructura para alternar entre versos disponibles de la cancion. Corregido error en _saveStructure que sobreescribia indebidamente las secciones originales de la cancion.
- 2026-11-25 00:40: Rama feature/MSW-39 subida a GitHub (origin/feature/MSW-39) por solicitud explicita de Luis.
- 2026-11-30 20:56: Estado: En curso -> En pruebas
- 2026-11-30 20:57: pruebas: 229 pasaron, 0 fallaron, analyze: sin errores. Verificados reloj simulado al compás exacto y pausa/reanudación sin pérdida de tiempo.
- 2026-11-30 20:57: Estado: En pruebas -> En verificación
- 2026-11-30 21:01: verificación: APROBADO. flutter analyze sin errores; 229 tests pasaron (0 fallaron); motor musical sin dependencias de Flutter; verificada simulación con reloj simulado al compás exacto y pausa/reanudación sin pérdida de tiempo; sin secretos ni archivos personales. Prueba en iPhone pendiente para Luis.

## Resumen

Implementación del Modo Ensayo a pantalla completa con avance rítmico automático de compases y secciones sincronizado al tempo (BPM) y compás musical de la canción. Incluye visualización de sección activa y siguiente ("UP NEXT"), desplazamiento vertical continuo tipo teleprompter que resalta compás y acordes en tiempo real, controles de reproducción interactivos (pausa y reanudación con reloj monotónico sin desfase de tiempo, saltos directos de sección y ajuste de BPM), selección de versos específicos y emparejamiento inteligente en el editor de estructura para conservar las letras, y canal nativo `keep_awake` para mantener la pantalla encendida en iOS y Android.

## Rama y commits

- Rama: `feature/MSW-39`
- Commits:
  - `88bbe6f MSW-39: fix test timing with clock package, time signature parsing, and analyzer warnings`
  - `e723ba4 MSW-39: log git push to remote origin`
  - `7b744b2 MSW-39: allow selecting specific song verse when adding to structure and switch in cards`
  - `fd74b4f MSW-39: safely unwrap FlutterPluginRegistrar in AppDelegate for iOS keep-awake channel`
  - `7209a9b MSW-39: fix iOS keep-awake channel registration to avoid nil rootViewController unwrap`
  - `8593cca MSW-39: implement continuous downward auto-scrolling, smart structure matching, and native keep-awake`
  - `ba055b3 MSW-39: resolve analyzer warnings and remove unused dependencies`
  - `d1083e6 MSW-39: fix SectionStyle import and rename section navigation methods`
  - `b7157d8 MSW-39: rehearsal mode with automatic section advancement`

## Cambios principales

- **Motor musical de ensayo (`RehearsalPlan` y `RehearsalFlowController`) en `lib/music_engine/`**:
  - `RehearsalSongPlan`: genera el desglose de compases por sección, expande repeticiones estructuradas y asocia cada compás al acorde activo.
  - `RehearsalFlowController`: gestiona el avance temporal al compás exacto según el BPM y signatura de tiempo (`TimeSignature`), navegación interactiva de secciones (`goToSection`, `goToNextSection`, `goToPreviousSection`), ajuste de tempo dinámico y pausa/reanudación precisa con reloj monotónico sin pérdida de tiempo. Motor desacoplado en Dart puro sin dependencias del framework Flutter.
- **Pantalla de Modo Ensayo (`RehearsalPage`) en `lib/features/rehearsal/rehearsal_page.dart`**:
  - Vista completa a pantalla completa con encabezado de sección actual, aviso flotante de siguiente sección ("UP NEXT") y roadmap interactivo con chips de navegación directa.
  - Desplazamiento vertical continuo y automático (teleprompter) hacia abajo con resaltado visual del compás y acorde activo.
  - Botón interactivo de mantener pantalla encendida (`keep_awake`) con indicador visual de estado.
  - Acceso directo integrado en `SongDetailPage` mediante botón en AppBar y Floating Action Button (FAB).
- **Canal nativo de pantalla encendida**:
  - iOS (`AppDelegate.swift`): registrado de forma segura en `didInitializeImplicitFlutterEngine` mediante `FlutterPluginRegistrar` para evitar crashes por `rootViewController` nulo.
  - Android (`MainActivity.kt`): control de flag `FLAG_KEEP_SCREEN_ON` mediante canal de plataforma `musicsundayworship/keep_awake`.
- **Mejoras en el Editor de Estructura (`SongStructureEditorPage`)**:
  - Diálogo modal interactivo para seleccionar versos reales y ver snippet de letra al agregar secciones a la estructura.
  - Menú popup en tarjetas de estructura para alternar entre versos específicos existentes.
  - Algoritmo multinivel de resolución de secciones (`_findMatchingSongSection`) para asegurar que no se pierdan letras al asociar la estructura a la canción.
- **Pruebas automatizadas**:
  - Pruebas rítmicas con reloj simulado verificando avance de compases y secciones, y pausa/reanudación sin descalibre temporal (`rehearsal_flow_controller_test.dart`).
  - Pruebas de widgets para `RehearsalPage`, `SongDetailPage` y `SongStructureEditorPage`.

## Resultado de pruebas

- `flutter analyze`: sin errores (0 issues).
- `flutter test`: 229/229 pruebas aprobadas (0 fallos).
- Verificación exhaustiva del reloj simulado avanzando en el compás exacto y preservación del pulso temporal al pausar y reanudar.

## Verificación

- Estado: APROBADO por el agente verificador (2026-11-30 21:01).
- Confirmación de cumplimiento de criterios:
  - `flutter analyze` limpio sin advertencias ni errores.
  - 229 pruebas de la suite ejecutadas con 100% de éxito.
  - Motor musical libre de dependencias de Flutter.
  - Simulación con reloj al compás exacto y pausa/reanudación validada.
  - Sin credenciales, secretos ni archivos personales.

## Decisiones tomadas

- Desacoplar el motor musical en Dart puro: se mantuvo la lógica de cálculo rítmico (`RehearsalFlowController`, `RehearsalPlan`) aislada de widgets para permitir pruebas de alta precisión sin dependencias del ciclo de vida de Flutter.
- Formato teleprompter continuo con scroll automático hacia abajo: en lugar de paginación rígida por secciones, se implementó scroll suave continuo hacia abajo que mantiene el compás activo visible y desplaza el contenido ya tocado hacia arriba.
- Canal nativo `keep_awake` registrado en `didInitializeImplicitFlutterEngine`: resolvió el crash inicial de iOS en Xcode/dispositivo asegurando compatibilidad con iOS 17+.
- Emparejamiento inteligente de versos: inclusión de selector explícito y fallback léxico para evitar que secciones estructuradas queden vacías sin letra en canciones complejas.

## Pendientes y riesgos

- Validación manual en dispositivo real (iPhone) por parte de Luis para evaluar la experiencia de usuario y velocidad de scroll al ensayar en vivo con instrumento.

## Cómo probar (Luis)

Pasos exactos y copiables para probar en iPhone / simulador:

```bash
# 1. Asegurarse de estar en la raíz del proyecto y compilar en el dispositivo o simulador
cd musicsundayworship
flutter run
```

Una vez en la aplicación:
1. **Abrir una canción**:
   - Selecciona cualquier canción del repertorio (o crea una nueva con letra, acordes, BPM y compás).
2. **Acceder a Modo Ensayo**:
   - Toca el botón de reproducción con ícono de play en la AppBar superior o el botón flotante (FAB) "Modo Ensayo".
3. **Verificar pantalla de ensayo y avance automático**:
   - Comprueba que la pantalla se muestre en modo inmersivo a pantalla completa.
   - Observa en la parte superior el nombre de la sección actual y el badge "UP NEXT" con la siguiente sección.
   - Presiona el botón **Play** (ícono de reproducir):
     - Verifica que el indicador de compases avance de forma continua y rítmica al tempo configurado.
     - Confirma que la letra y acordes hagan desplazamiento suave vertical hacia abajo (teleprompter), resaltando el compás y acorde actual.
4. **Verificar pausa y reanudación**:
   - Presiona **Pausa** a mitad de un compás o sección.
   - Presiona **Reanudar** y comprueba que el avance continúa en el pulso y tiempo exacto sin reiniciarse ni perder sincronía.
5. **Verificar navegación y ajuste de BPM**:
   - Toca cualquier chip en el roadmap de secciones (barra horizontal) para saltar inmediatamente a esa sección.
   - Presiona los botones anterior / siguiente sección (`⏮` / `⏭`).
   - Usa los botones `+` y `-` (o slider) de BPM para modificar el tempo en vivo y constata que la velocidad de avance se adapta inmediatamente.
6. **Verificar pantalla encendida**:
   - Toca el botón "Mantener encendida: ON/OFF" en los controles y comprueba que alterne correctamente su estado sin bloquear la interfaz.
7. **Verificar editor de estructura**:
   - Regresa al detalle de la canción y presiona "Editar estructura".
   - Toca "Agregar sección": si la canción tiene múltiples versos o coros, comprueba que aparezca el modal para elegir el verso específico con su fragmento de letra.
   - Guarda los cambios y vuelve a Modo Ensayo para verificar que la letra asignada se muestre completa y sin secciones en blanco.

- 2026-11-30 21:03: Estado: En verificación -> Listo para prueba de Luis
- 2026-11-30 21:18: Estado: Listo para prueba de Luis -> Hecho
