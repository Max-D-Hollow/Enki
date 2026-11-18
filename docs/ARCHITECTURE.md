# Arquitectura

## Forma

Un solo proceso AppKit, sin Xcode project ni storyboards. `Info.plist` lo marca `LSUIElement`: vive en la barra de menús y no en el Dock.

```
NSApplication
└─ App (NSApplicationDelegate)
   ├─ NSStatusItem            ◇ / ◉, menú: Invocar, Lápiz, Salir
   ├─ HotkeyMonitor           ⌃fn (voz) y ⇧⌃fn (texto) global + local
   ├─ Recorder                AVAudioEngine → WAV
   ├─ Transcribe              sox + whisper-cli
   ├─ Brain                   opencode run / hc send
   ├─ StreamParser            JSON por líneas → frases
   ├─ Speaker                 say en cola
   ├─ PillController          NSPanel flotante + PillView
   ├─ SurfaceController       NSPanel SwiftUI: buscar, preguntar, ajustes
   ├─ SearchManager           apps en memoria + mdfind (nombre/contenido) + recorrido
   ├─ DestinationPicker       NSPanel 430 px junto al cursor
   ├─ PencilOverlay           lienzo sobre la pantalla
   └─ MarkerOverlay           anillo/etiqueta 3 s
```

Todo el trabajo lento (whisper, `opencode`, OCR) va en cola global y vuelve al main con `DispatchQueue.main.async`; el `token` del turno descarta resultados viejos si el usuario cancela o empieza otro.

## Ficheros

| Fichero | Responsabilidad |
|---|---|
| `main.swift` | Atajo, transcripción, cerebro, parser de frases, delegado de la app, señales y comandos. |
| `Audio.swift` | `Recorder` (AVAudioEngine), `Wav` (PCM 16 bit), `Voices` (inventario/género/elección), `Speaker` (`say`), `VoiceEnvelope`. |
| `Pill.swift` | `PillView` (avatar, matriz de puntos, lápiz) y `PillController` (ventana, posición, blur, preview). |
| `Surface.swift` | `SurfaceModel` (estado de búsqueda, respuesta, ajustes), vistas SwiftUI y `SurfaceController` (panel, tamaño, foco, QuickLook). |
| `Search.swift` | `SearchManager`: catálogo de apps, `mdfind` por nombre y contenido, recorrido de carpetas visibles, iconos. |
| `Screen.swift` | Captura (`screencapture`), OCR (Vision), localización de texto, marcador y lápiz. |
| `Destination.swift` | Destinos (propia, sesiones de OpenCode, agentes de Herdr) y el selector flotante. |
| `Config.swift` | Modelo de ajustes, rutas, migración, log y `state.json`. |

## Flujo y concurrencia

- **`toggle()`** decide según fase: `idle/error` → escuchar; `listening` → cerrar turno; `thinking/speaking` → cancelar todo; `transcribing` → no hace nada.
- **Grabación:** tap de 2048 frames en el `inputNode`; RMS ×14 con caída 0,72 para la onda; las muestras se acumulan en RAM y se escriben al cerrar. El WAV va a `data/tmp/take.wav`.
- **Silencio:** un timer de 0,5 s compara `recorder.duration` y el último nivel > 0,06. Con el lápiz activo el silencio no cuenta.
- **Transcripción:** si hay `sox`, remuestrea a 16 kHz mono; `whisper-cli -m <model> -f <wav> -l <lang> -nt -np -t 6`. Se limpian `[BLANK_AUDIO]`, `(music)` y `(silence)`.
- **Cerebro:** `opencode run --format json`, con el prompt envuelto:

  ```
  [modo voz] Responde en una o dos frases, sin markdown ni listas, <cláusula de idioma>.
  No expliques lo que vas a hacer. Petición: <texto>
  ```

  La salida se lee como JSON por líneas; `StreamParser` extrae `type == "text"` y suelta frases de ≥12 caracteres al llegar a `. ! ? …` seguido de espacio o final. Tope duro del proceso: 150 s.
- **Voz:** `say -v <voz> -r <rate> <frase>` en cola; cada frase nueva reinicia la envolvente (`VoiceEnvelope`, 30 valores/s sintéticos con pausas en la puntuación) para que la onda acompañe sin medir el audio real. El final exacto lo marca el proceso `say`.
- **Fases:** cada cambio escribe `state.json` (fase, transcripción, respuesta, `at`). La píldora se muestra en todo menos `idle`; `idle` la oculta y borra los trazos.

## Superficie

`⌃fn` no toca la superficie: escucha igual que siempre. Un clic en la onda de la píldora, `⇧⌃fn` o el menú abren `SurfaceController`, un `NSPanel` con `canBecomeKey` y SwiftUI dentro. Al abrir guarda la app anterior y la reactiva al cerrar.

- **Búsqueda:** `SurfaceModel` pinta primero la fila «Preguntar a Enki» y las apps que coinciden; `SearchManager` lanza `mdfind` por nombre al teclear (con 120 ms de retardo) y por contenido después. Si no hay índice, recorre Documentos, Escritorio, Descargas e iCloud con límite de profundidad. Los resultados que llegan tarde se descartan por `token`.
- **Respuesta:** `Brain.ask` recibe `mode: "texto"` (estilo conciso) y `autonomy`; `onText` empuja el texto acumulado y `onSentence` marca la frase que `say` está pronunciando.
- **Vista previa:** `QLPreviewView` a la derecha. Enter abre el archivo o envía la pregunta; Esc cierra; ↑↓ y ratón mueven la selección.
- **Tamaño:** 144 px cerrada, 620×880 expandida, 660×900 en ajustes, con scroll interno y colocación en la pantalla del cursor.
- **Autonomía:** el prompt describe el nivel (`full`/`partial`/`minimal`); en `minimal` la superficie muestra la fila Sí/No. `opencode` se ejecuta con `--auto`, así que el límite es el contrato del prompt, no un sandbox.

## Ajustes

`Config` es un struct plano que se carga al arrancar y **se recarga solo** cuando cambia el fichero (stamp de fecha+tamaño cada 1 s). No hay notificaciones ni IPC: el fichero es la API.

| Clave | Por defecto | Rango / valores | Nota |
|---|---|---|---|
| `language` | `es` | `es`, `ca`, `en` | sin clave = configuración antigua: voz vuelve a automática |
| `voice` | `""` | nombre de `say` | vacío = automática por idioma |
| `rate` | `190` | 120–280 | palabras por minuto de `say` |
| `colorUser` | `#FF2D2D` | hex | onda al escuchar |
| `colorAgent` | `#35E07A` | hex | onda al hablar |
| `colorBorder` | `#FF2D2D` | hex | borde y halo de píldora y superficie |
| `borderAlpha` | `1` | 0–1 | 0 = sin borde |
| `borderEnabled` | `true` | bool | apaga borde y halo; los errores siguen en rojo |
| `model` | `models/ggml-small-q5_1.bin` | ruta absoluta o relativa al root | |
| `maxSeconds` | `300` | fijo | corte por duración |
| `silenceSeconds` | `10` | fijo | corte por silencio |
| `position` | `center` | `free`, `topLeft`…`bottomRight`, `center` | presets con margen; `free` recuerda `freeX/freeY` |
| `scale` | `1` | 0,6–1,5 | |
| `transparent` | `false` | bool | activa blur + opacidad; hereda `blur` antiguo |
| `opacity` | `1` | 0,05–1 | solo el fondo |
| `blurRadius` | `18` | 0–40 | mapeado a alpha del `NSVisualEffectView` |
| `freeX` / `freeY` | `0` | puntos | 0 = sin posición guardada |
| `refreshDays` | `7` | 1–30 | retención de la sesión de voz |
| `sessionName` | `ENKI` | texto | se renombra la sesión al cambiarlo |
| `historyEnabled` / `avatar` / `autonomy` | `true` / `""` / `full` | — / ruta PNG / `full`, `partial`, `minimal` | |
| `markerPreset` | `ringLabel` | `ringLabel`, `ring`, `arrow` | fijo |
| `markerSeconds` | `3` | fijo | |

`preview.json` es el canal de vista previa: los sliders escriben `{scale, transparent, opacity, blurRadius, position, freeX, freeY}` y la app, si está en reposo, pinta la píldora real 1,4 s. Se sondea cada 0,1 s.

## Señales y comandos

| Canal | Efecto |
|---|---|
| `SIGUSR1` | alterna el turno (lo mandaba el botón del mod de Herdr) |
| `SIGUSR2` | abre el lápiz |
| `data/command.txt` | `pencil`, `refresh-session`, `search [texto]`, `settings`, `stop`, `mark <texto>`; la app lo borra al leerlo |

El fichero se consume por stamp cada segundo, junto con la config. Un comando desconocido se registra y se ignora.

## Datos

```
~/Library/Application Support/Enki/
  data/config.json  state.json  voices.json  preview.json
  data/session.json  voice-session.txt  voice-session-created.txt
  data/marks/  data/tmp/
  logs/enki.log
  models/
```

`voices.json` se reescribe en cada arranque: `[{name, lang, gender}]`. El género sale de `NSSpeechSynthesizer.attributes(forVoice:)`; las Eloquence (Flo, Grandma, Sandy, Shelley / Eddy, Reed, Rocko, Grandpa) llegan como `neuter` y se corrigen por nombre.

Al arrancar se borran las marcas de un turno anterior que no se cerró.

## Compilación

```bash
swiftc -O -swift-version 5 -o bin/Enki.app/Contents/MacOS/enki src/*.swift \
  -framework AppKit -framework AVFoundation -framework CoreGraphics -framework ApplicationServices \
  -framework SwiftUI -framework Quartz
```

`enki.sh` copia `Info.plist` y los assets, y firma ad-hoc con un **requisito designado por identificador**:

```bash
codesign --force --deep --sign - \
  --requirements '=designated => identifier "dev.maxasum.invocacion"' bin/Enki.app
```

Sin eso, cada recompilación invalida el permiso de Grabación de pantalla (macOS firma por cdhash) y lo vuelve a pedir en bucle. Es el detalle más fácil de romper al empaquetar.

## Dependencias externas

`whisper-cli`, `sox`, `opencode`, `hc`, `say`, `screencapture`, `python3` (solo en los mods antiguos), Vision y `NSSpeechSynthesizer`. Las rutas de reserva están en `Tools` (`Audio.swift`); el resto se busca en el PATH del shell de login (`/bin/zsh -lc "command -v …"`).
