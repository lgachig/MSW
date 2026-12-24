# Rediseño de MSW (Flutter)

Referencias: `design/pantallas/` (nombre = Pantalla__id) y `design/sistema_de_diseno.png`.

## Reglas
1. Solo cambia la interfaz. No cambies `lib/music_engine/` ni el esquema de `lib/data/`.
2. No elimines ninguna función ni botón actual. Si una pantalla del diseño no muestra algo que el código hace, consérvalo y avísame.
3. Conserva los `Key(...)` de los widgets; los tests los usan.
4. Si el diseño necesita lógica que no existe (por ejemplo Limpiar historial, Limpiar cola o compases 5/4 y 7/8), compruébalo y pregunta antes de crearla.
5. Los textos y datos de las imágenes son de ejemplo: usa los datos reales de la app.
6. El diseño manda en estilo; el código actual manda en comportamiento.

## Tema (lib/theme/app_theme.dart)
| Uso | Oscuro | Claro |
|---|---|---|
| Fondo | #0D0F12 | #F8F9FA |
| Superficie | #161A22 | #FFFFFF |
| Borde | #262C36 | #DCE2EB |
| Acción | #4F7DF3 | #4F7DF3 |
| Acordes y pulsos | #F59E0B | #875000 |

- Fuente Inter, incluida como asset (la app funciona sin internet). La fuente monoespaciada es solo para acordes y tempo.
- Retícula de 8 px, margen lateral de 16, área táctil mínima de 48 x 48.
- Destructivo: borde y texto rojo. Cancelar: botón secundario.
- Setlist compacto: letra completa, con scroll de toda la pantalla.

## Actividades (haz solo la que se te pida)
0.1 Crear la rama feature/rediseno-ui
0.2 Confirmar que flutter test pasa antes de cambiar nada
0.3 Tabla de pantallas, archivos .dart, funciones actuales y lo que falta crear (sin cambiar código)
1.1 Colores claro y oscuro
1.2 Fuente Inter y tipografías
1.3 Botones, tarjetas, campos y hojas inferiores
2.1 Barra inferior: Biblioteca, Playlists y Medleys
2.2 Lista y buscador
2.3 Filtros y orden
3.1 Detalle de canción, tono y notación
3.2 Metrónomo y sus ajustes
3.3 Crear y editar canción
3.4 Editor de acordes
3.5 Arreglos
3.6 Estructura
4.1 Pantalla de ensayo
4.2 Controles de ensayo y pantalla encendida
5.1 Lista y detalle de playlist
5.2 Setlist compacto
5.3 Lista y editor de medley
5.4 Importar medley desde fotos
6.1 Escanear y revisar canción
6.2 Cola offline
6.3 Ajustes y privacidad
6.4 Actividad IA
7.1 Revisar que no falte ningún botón
7.2 Probar claro y oscuro en un teléfono
7.3 Ejecutar flutter analyze y flutter test
7.4 Crear el pull request a develop

Al terminar cada actividad que cambie código: ejecuta `flutter analyze` y `flutter test`, di qué cambiaste y cómo probarlo, y espera mi aprobación.
