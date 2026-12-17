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
   ├─ SurfaceController       NSPanel SwiftUI único: voz, texto y ajustes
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
| `Surface.swift` | `SurfaceModel` (modo voz/texto/ajustes, búsqueda, respuesta, onda), vistas SwiftUI y `SurfaceController` (panel, tamaño, posición, foco, clic fuera, QuickLook). |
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
- **Fases:** cada cambio escribe `state.json` (fase, transcripción, respuesta, `at`). La superficie se muestra en todo menos `idle`; al volver a `idle`, si no hay transcripción ni respuesta, se oculta y borra los trazos.

## Superficie

Una única píldora para todo. `SurfaceController` es un `NSPanel` con `canBecomeKey` y SwiftUI dentro; `SurfaceMode` decide qué ocupa el hueco del texto: `voice` (onda), `search` (campo y resultados) o `settings`. Al abrir guarda la app anterior y la reactiva al cerrar solo si nadie ha tomado el foco.

- **Atajos:** `⌃fn` inicia o corta el turno de voz (sin activar la app); `⇧⌃fn` abre el modo texto. Un clic en la onda pasa de voz a texto con el campo vacío; el micrófono en texto vuelve a voz y escucha al instante.
- **Cierre:** Esc, el cuadrado y un clic fuera. El monitor global de clic se desactiva mientras el lápiz dibuja.
- **Alto:** cabecera (105) + respuesta medida + lista exacta (`n*44 + (n−1)*2 + 16`) + pie, con máximo `visibleFrame − 60` y scroll interno. Al crecer se queda fijo el borde que marca la posición.
- **Posición:** una sola para los tres modos. Nueve presets y `free` con memoria; al abrir se fija la pantalla del cursor y ya no cambia hasta cerrar. Al arrastrar se guarda `freeX/freeY`, recortado al `visibleFrame`.
- **Búsqueda:** `SurfaceModel` pinta primero las apps que coinciden; `SearchManager` lanza `mdfind` por nombre al teclear (con 120 ms de retardo) y por contenido después. Si no hay índice, recorre Documentos, Escritorio, Descargas e iCloud con límite de profundidad. Los resultados que llegan tarde se descartan por `token`. Sin coincidencias, Enter llama a `submit()` y la pregunta sigue el camino normal.
- **Respuesta:** `Brain.ask` recibe `mode: "texto"` (estilo conciso) y `autonomy`; `onText` empuja el texto acumulado y `onSentence` marca la frase que `say` está pronunciando.
- **Vista previa:** `QLPreviewView` a la derecha (panel de 880). Enter abre el archivo o envía la pregunta; Esc cierra; ↑↓ y ratón mueven la selección.
- **Ajustes:** 900×660, misma piel. El borrador (`draft`) se pinta al instante; «Aplicar» lo guarda en `config.json` y «Cerrar» vuelve al modo anterior.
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
| `scale` | `1` | — | clave heredada, sin control: solo escalaba la píldora antigua |
| `transparent` | `false` | bool | activa blur + opacidad; hereda `blur` antiguo |
| `opacity` | `1` | 0,05–1 | solo el fondo |
| `blurRadius` | `18` | 0–40 | mapeado a alpha del `NSVisualEffectView` |
| `freeX` / `freeY` | `0` | puntos | 0 = sin posición guardada |
| `refreshDays` | `7` | 1–30 | retención de la sesión de voz |
| `sessionName` | `ENKI` | texto | se renombra la sesión al cambiarlo |
| `agent` | `""` | id de agente | vacío = agente predeterminado de OpenCode; se pasa como `--agent` a `opencode run` |
| `historyEnabled` / `avatar` / `autonomy` | `true` / `""` / `full` | — / ruta PNG / `full`, `partial`, `minimal` | |
| `markerPreset` | `ringLabel` | `ringLabel`, `ring`, `arrow` | fijo |
| `markerSeconds` | `3` | fijo | |

No hay canal de vista previa: los ajustes se editan en la propia píldora y el borrador se repinta al instante. «Aplicar» llama a `onApply`, que guarda el fichero y refresca la superficie.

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
  data/config.json  state.json  voices.json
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

## Onboarding (primer arranque, 2026-12-17)

`OnboardingWindowController` muestra un asistente SwiftUI de 5 pasos cuando `config.onboarded == false`:

1. **Dependencias**: detecta Homebrew, `opencode`, `whisper-cli`, `sox` y el modelo Whisper. Si hay Homebrew, ejecuta `brew install` de lo que falte y descarga `ggml-small-q5_1.bin` con barra de progreso. Sin Homebrew copia el comando oficial al portapapeles y abre Terminal.
2. **Permisos**: micrófono, accesibilidad, grabación de pantalla, acceso total al disco y automatización, con estado en vivo y accesos directos a los paneles de Ajustes del Sistema.
3. **Agente y sesión**: lee agentes de `opencode api GET /api/agent` (y de `~/.config/opencode/agents/*.md`), permite crear un agente Markdown dedicado y lista sesiones con `opencode session list --format json` para continuar una existente o crear una nueva.
4. **Preferencias**: idioma y autonomía.
5. **Resumen**: guarda `config.json`, escribe `data/voice-session.txt` si se eligió una sesión existente y marca `onboarded = true`.

`Tools` resuelve binarios con caché solo de aciertos para que una dependencia instalada durante el asistente se vea sin reiniciar la app.

## Dependencias externas

`whisper-cli`, `sox`, `opencode`, `hc`, `say`, `screencapture`, `python3` (solo en los mods antiguos), Vision y `NSSpeechSynthesizer`. Las rutas de reserva están en `Tools` (`Audio.swift`); el resto se busca en el PATH del shell de login (`/bin/zsh -lc "command -v …"`).
