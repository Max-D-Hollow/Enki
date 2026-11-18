# Enki

App nativa de macOS para hablar con tus agentes: pulsas `⌃fn`, hablas, y la respuesta vuelve en voz. Con `⇧⌃fn` abres directamente el modo texto. Una píldora flotante muestra el estado; un clic en su onda abre la superficie tipo Spotlight para escribir, buscar en el Mac y ver la respuesta en texto.

Este repositorio es **el proyecto independiente**. Hasta noviembre de 2026 la app vivía dentro de Herdr (los mods `invocacion` e `invocacion-ajustes` dibujaban el bloque y los ajustes); ahora la app es autosuficiente y Herdr ya no la contiene. La integración antigua queda en `reference/herdr-mods/` solo como referencia histórica.

## Estado

- **Funciona en macOS** con la app compilada: dictado (whisper), cerebro (OpenCode), voz (`say`), destinos, lápiz, señalización en pantalla, superficie de búsqueda/escritura y ajustes propios.
- **Ajustes** en la superficie (apariencia, voz, sesión, permisos y autonomía), accesibles con el engranaje, el avatar y el menú de la barra.
- Sin Xcode project: `swiftc` + `enki.sh`, un solo proceso AppKit.

## Compilar y ejecutar

```bash
./enki.sh                 # compila y abre bin/Enki.app
open bin/Enki.app   # solo abrir, sin recompilar
```

Dependencias en el PATH (o en las rutas de reserva de `src/Audio.swift`):

| Herramienta | Para qué | Sin ella |
|---|---|---|
| `whisper-cli` | transcribir | no hay dictado |
| modelo whisper | `~/Library/Application Support/Enki/models/ggml-small-q5_1.bin` | error «Falta el modelo» |
| `sox` | remuestrear a 16 kHz | whisper recibe el WAV nativo (funciona, peor) |
| `opencode` | cerebro y sesiones | solo quedan los destinos de agente |
| `hc` | enviar a agentes de Herdr | ese destino desaparece |
| `say` | voz | no habla |

Permisos de macOS: **micrófono**, **Accesibilidad** (atajos `⌃fn` y `⇧⌃fn`) y **Grabación de pantalla** (lápiz y `screencapture`). El atajo global se instala al arrancar; si falta Accesibilidad, la app la pide y reintenta cada 2 s.

## Dónde vive lo tuyo

`~/Library/Application Support/Enki/`

```
data/config.json     ajustes
data/state.json      fase actual (lo leían los mods de Herdr)
data/voices.json     inventario de voces del sistema (nombre, idioma, género)
data/preview.json    vista previa de los sliders
data/session.json    sesión de OpenCode del modo voz
data/marks/          capturas del lápiz
logs/enki.log  registro
models/              modelos whisper
```

## Documentación

| Documento | Qué cuenta |
|---|---|
| `docs/PRODUCT.md` | Qué es, el bucle completo, estados y límites. |
| `docs/ARCHITECTURE.md` | Procesos, archivos, ajustes, señales y compilación. |
| `docs/DESIGN.md` | Paleta, geometría de la píldora, jerarquía de ajustes. |
| `docs/INTEGRATION-HERDR.md` | Qué hacía Herdr y cómo se desacopla (histórico). |
| `docs/DECISIONS.md` | Decisiones tomadas y por qué. |
| `docs/ROADMAP.md` | Qué falta para la app independiente. |
| `docs/SESSION-START.md` | Briefing para empezar una sesión nueva. |
| `design/preview.html` | Referencia visual estática (píldora y ajustes). |
