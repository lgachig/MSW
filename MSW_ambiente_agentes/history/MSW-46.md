# Historial de MSW-46

- 2026-12-16 12:57: Estado: Por hacer -> En curso
- 2026-12-16 12:57: Alcance: 1) Tema oscuro completo (ThemeData.dark + selector Claro/Oscuro/Sistema persistente en AppPreferences) y ajuste de contraste en todas las pantallas para poca luz. 2) Soporte de tamaño de texto del sistema sin recortes ni desbordes. 3) Etiquetas semánticas (Semantics) y ergonomía táctil para VoiceOver/TalkBack y uso con una mano.
- 2026-12-16 13:13: Estado: En curso -> En pruebas
- 2026-12-16 13:13: pruebas: flutter analyze sin errores y 280/280 pruebas Flutter pasan (5 nuevas de MSW-46 en theme_repository_test.dart y accessibility_dark_mode_test.dart a escala 2.0x y modo oscuro).
- 2026-12-16 13:13: Estado: En pruebas -> En verificación
- 2026-12-16 13:13: verificación: APROBADO. Tema oscuro persistente (Sistema/Claro/Oscuro) y contraste revisado con AppTheme.dark/statusTones/chipTones; soporte de texto 2.0x sin desbordes; etiquetas Semantics y tooltips verificados para VoiceOver/TalkBack; 0 imports de Flutter en music_engine.
- 2026-12-16 13:13: Estado: En verificación -> Listo para prueba de Luis

## Resumen
Se implementó **MSW-46: Accesibilidad y modo oscuro**, habilitando un tema oscuro de alto contraste diseñado para ensayo en escenario con poca luz (`AppTheme.dark()` + selector persistente **Sistema / Claro / Oscuro**), adaptando paletas de secciones, badges, chips y tarjetas en todas las pantallas según el brillo activo, asegurando diseño adaptable sin desbordes ante tamaño de texto grande del sistema (`TextScaler` 2.0x) y añadiendo etiquetas semánticas (`Semantics` y tooltips claros) para VoiceOver / TalkBack y operación con una mano (área táctil mínima de `44x44` en botones de ícono y barra de control inferior adaptable).

## Rama y commits
- Rama: `feature/MSW-46` (creada desde `develop` en `3b0f290`)
- Commit de implementación y pruebas: `bdaa71c` (`MSW-46: add dark mode, contrast tokens, system text scaling, and semantics`)

## Cambios principales
- `musicsundayworship/lib/theme/app_theme.dart` (nuevo): temas `AppTheme.light()` y `AppTheme.dark()` (superficie oscura `#101218` y contenedores con alto contraste, `minimumSize: Size(44, 44)` en `iconButtonTheme`), más helpers `AppTheme.statusTones` y `AppTheme.chipTones` conscientes de `Brightness`.
- `musicsundayworship/lib/data/theme_repository.dart` (nuevo) y `musicsundayworship/lib/main.dart`: `ThemeRepository`, `DriftThemeRepository` (persistido en `AppPreferences`), `InMemoryThemeRepository`, `appThemeModeProvider` y conexión reactiva de `theme`, `darkTheme` y `themeMode` en `MyApp`.
- `musicsundayworship/lib/features/capture/privacy_settings_page.dart`: renombrada a **Apariencia y privacidad** incorporando tarjeta con selector `SegmentedButton<ThemeMode>` (`Sistema`, `Claro`, `Oscuro`) persistente y accesible.
- Adaptación de contraste oscuro, `Wrap` anti-desborde para texto grande y `Semantics`:
  - `SectionStyle` en `song_structure_editor_page.dart` ahora recibe `{Brightness brightness = Brightness.light}` para fondos, bordes y textos legibles en tema oscuro.
  - `rehearsal_page.dart` y `visual_metronome_card.dart`: contraste oscuro en chips/compases/acordes/pulsos, `Wrap` en barra de compás y barra de transporte inferior, y `Semantics` en controles principales, compás activo, roadmap y tempo.
  - `song_detail_page.dart`, `song_photo_page.dart`, `song_review_correction_page.dart`, `medley_from_photo_page.dart`, `ai_activity_page.dart`, `privacy_consent_dialog.dart` y `library_page.dart`: reemplazo de colores fijos claros (`.shade50`/`.shade100`/`Colors.white`/`Colors.black54`) por tokens adaptativos de `ThemeData` y `AppTheme`, más `Wrap` en cabeceras y badges.
- Pruebas nuevas: `musicsundayworship/test/data/theme_repository_test.dart` y `musicsundayworship/test/features/accessibility/accessibility_dark_mode_test.dart` (verificando persistencia de tema, modo oscuro, `TextScaler.linear(2.0)` sin overflow y etiquetas `Semantics`).

## Resultado de pruebas
- `flutter analyze` (en `musicsundayworship/`): `No issues found! (ran in 4.4s)`.
- `flutter test` (en `musicsundayworship/`): `00:53 +280: All tests passed!` (`280` pruebas pasaron, `0` fallaron; incluye 5 nuevas de MSW-46).

## Verificación
- Estado de ticket: `Listo para prueba de Luis`.
- Contraste en tema oscuro y claro revisado en pruebas y en todas las pantallas principales (`LibraryPage`, `SongDetailPage`, `RehearsalPage`, `VisualMetronomeCard`, `SongStructureEditorPage`, `SongPhotoPage`, `SongReviewCorrectionPage`, `MedleyFromPhotoPage`, `AiActivityPage`, `PrivacySettingsPage`).
- Soporte a tamaño de texto del sistema verificado con `TextScaler.linear(2.0)` sin errores de layout/overflow.
- Pureza de dominio: `grep -rn "package:flutter" musicsundayworship/lib/music_engine/` devolvió `0` coincidencias.

## Decisiones tomadas
- Se unificó la configuración de **Apariencia (Sistema / Claro / Oscuro)** dentro de la pantalla **Apariencia y privacidad** (accesible desde la barra superior de Biblioteca) y persistida en la tabla `AppPreferences` de SQLite para reutilizar el esquema v9 sin migraciones adicionales.
- Se mantuvieron los valores por defecto de `SectionStyle` con `brightness: Brightness.light` para preservar compatibilidad hacia atrás con llamadas existentes mientras todas las vistas pasan el brillo actual del tema.

## Pendientes y riesgos
- Falta validación manual de Luis en dispositivo físico iPhone/iOS en condiciones de poca luz (modo escenario), probando además tamaño de texto grande en Ajustes de iOS y VoiceOver.

## Cómo probar (Luis)
1. Abrir la app en iPhone y tocar el ícono de **Apariencia y privacidad** (escudo en la barra superior de **Biblioteca**).
2. En **Apariencia y modo oscuro (poca luz)**, seleccionar **Oscuro** (y luego probar también **Sistema**) y verificar que toda la app cambia al tema oscuro con texto y botones de alto contraste, incluso al cerrar y reabrir la app.
3. Abrir una canción, revisar tarjetas de secciones, transposición, `VisualMetronomeCard` y entrar a **Modo Ensayo** en un entorno con poca luz para confirmar la lectura cómoda de acordes, letra, pulso y controles inferiores con una mano.
4. Opcionalmente aumentar el tamaño de texto en **Ajustes → Pantalla y brillo / Accesibilidad** de iOS y activar **VoiceOver** para verificar que no hay textos cortados y que los controles anuncian sus acciones en español.
