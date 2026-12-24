# Guía rápida: iPhone (cada 7 días) y Servidor de IA

Esta guía explica cómo mantener la app funcionando en tu iPhone (sin perder tus canciones) y cómo encender/vincular el servidor de IA cuando lo necesites.

---

## 1. Reinstalar la app en el iPhone cada 7 días

Cuando instalas la app con una cuenta Apple gratuita (*Personal Team*), iOS caduca la firma cada **7 días** y la app deja de abrir.

> **Importante:** **NUNCA desinstales la app del iPhone.** Si la instalas encima con el comando de abajo, tus canciones, acordes, arreglos, playlists y medleys en SQLite se conservan intactos.

### Pasos

1. Conecta tu iPhone **Luchoflow** a la Mac por cable (recomendado) o asegúrate de estar en la misma red Wi-Fi.
2. Verifica que el teléfono aparezca conectado:
   ```zsh
   cd /Users/luchoflow/Downloads/mios/Portafolio/MSW/musicsundayworship
   flutter devices
   ```
   Debes ver tu dispositivo con ID `00008140-000968213646801C`.
3. Instala la versión `--release` encima de la existente:
   ```zsh
   cd /Users/luchoflow/Downloads/mios/Portafolio/MSW/musicsundayworship
   flutter run --release -d 00008140-000968213646801C --dart-define=MSW_DIGITIZE_API_URL=https://4xw12g9w-8000.use2.devtunnels.ms/
   ```
   *(Si luego cambiaste la URL del servidor IA dentro de **Ajustes y privacidad** en la app, esa URL guardada en tu teléfono seguirá teniendo prioridad).*
4. Cuando aparezca `Installing and launching...` y se abra en tu iPhone, ya puedes presionar `q` en la terminal o desconectar el cable.

### Si falla el launch o dice que no confía en el desarrollador
- **En el iPhone:** ve a `Ajustes > General > VPN y gestión de dispositivos` y toca **Confiar** en tu Apple ID.
- **Si Xcode pide actualización o falla al lanzar en iOS 27:**
  ```zsh
  open /Users/luchoflow/Downloads/mios/Portafolio/MSW/musicsundayworship/ios/Runner.xcworkspace
  ```
  Elige **Luchoflow** arriba y presiona **Run (Cmd + R)**.

---

## 2. Encender y apagar el servidor de IA en tu Mac

Todo lo principal de la app (Biblioteca, acordes, transposición, metrónomo, Modo Ensayo, Playlists, Medleys y OCR local en el dispositivo) funciona **100% sin encender la computadora**.

Solo necesitas encender el servidor cuando quieras usar **"Analizar foto con IA"** o **"Digitalizar / Mejorar medley con IA"**.

### Paso A: Encender el backend Python

Abre una terminal y ejecuta:

```zsh
cd /Users/luchoflow/Downloads/mios/Portafolio/MSW/backend
source .venv/bin/activate
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Para comprobar que está vivo en tu Mac (opcional, en otra terminal):

```zsh
curl http://127.0.0.1:8000/health
```

Debe responder: `{"status":"ok"}`.

Para apagarlo cuando termines de digitalizar: presiona `Ctrl + C` en esa terminal.

---

### Paso B: Exponer el puerto 8000 hacia el teléfono (Dev Tunnel)

1. Abre este proyecto en **VS Code**.
2. Ve a la pestaña inferior **Ports (Puertos)**.
3. Agrega o reenvía el puerto **`8000`**.
4. Haz clic derecho sobre la fila del puerto `8000` → **Port Visibility (Visibilidad del puerto)** → **Public (Público)** *(muy importante: si está en Private, el iPhone recibirá error o HTML de login en vez de JSON)*.
5. Copia la URL HTTPS generada (por ejemplo `https://xxxx-8000.use2.devtunnels.ms`).

---

## 3. Cambiar el link en el teléfono sin recompilar

Si VS Code generó un enlace nuevo (o lo encendiste con otra URL):

1. En el iPhone abre **Music Sunday Worship**.
2. Toca el ícono de escudo/ajustes arriba a la derecha en **Biblioteca** (**Apariencia y privacidad**).
3. Baja hasta la sección **SERVIDOR IA (ENLACE REMOTO)**.
4. Pega la nueva URL HTTPS (ejemplo: `https://4xw12g9w-8000.use2.devtunnels.ms`).
5. Toca **Probar**: si el servidor y el túnel están públicos, verás `Servidor IA conectado correctamente (/health ok)`.
6. Toca **Guardar URL**.

Listo: a partir de ese momento toda digitalización con IA y la Cola offline usarán ese enlace sin volver a compilar desde la Mac.
