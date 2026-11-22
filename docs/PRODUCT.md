# Producto

## Qué es

Enki es un asistente de voz de escritorio. No es un chat con ventana: es una **píldora** que aparece cuando la llamas, escucha, piensa y contesta en voz alta, y desaparece. El teclado no hace falta en ningún momento.

El nombre viene de eso: invocas al agente, no lo abres.

## El bucle

1. **`⌃fn`** (o el menú de la barra) abre el turno. Si la app está cerrada, se abre antes.
2. **Escucha** con el micrófono del sistema. La onda reacciona a tu voz.
3. **Se calla sola** tras 10 s sin voz, o a los 5 minutos como máximo. `⌃fn` otra vez corta al instante.
4. **Transcribe** con whisper en local (el audio no sale del Mac).
5. **Piensa** con OpenCode y responde en frases cortas, sin markdown.
6. **Habla** con la voz del sistema, frase a frase: empieza a sonar antes de que el modelo termine.
7. **Se apaga** al acabar. `⌃fn` durante la respuesta la cancela.

## Estados

| Fase | Qué se ve | Qué significa |
|---|---|---|
| `idle` | nada | En reposo |
| `listening` | onda roja al nivel real del micro | Escuchando |
| `transcribing` | onda verde atenuada | Pasando audio a texto |
| `thinking` | onda verde animada en bucle | Esperando al modelo |
| `speaking` | onda verde con la envolvente de la voz | Hablando |
| `error` | borde rojo y sonido `Basso` | Algo falló; vuelve sola a reposo en 1,8 s |

El rojo es tuyo y el verde es del agente. El borde y el halo tienen color, opacidad y apagado propios. Todo se cambia en ajustes.

## Destinos

Cuando hablas sin dibujar, la petición va a **su propia sesión de OpenCode** (la que aparece en tu lista como «Enki»). Si has dibujado sobre la pantalla, antes de pensar pregunta **a dónde** va:

- **K3N0S · esta sesión** — la sesión privada del modo voz.
- **Sesiones de OpenCode** — las últimas 8 del usuario, con su carpeta; la respuesta se genera en ese proyecto.
- **Agentes en Herdr** — terminales vivos; se les escribe el texto tal cual y la app confirma en voz («Enviado a …»), sin esperar respuesta.

El selector es un panel flotante junto al cursor, con teclado (↑↓, Enter, Esc) y ratón.

## La píldora única

Voz y texto son la misma píldora, con la misma piel y la misma posición:

- **`⌃fn`** la abre en voz, compacta y escuchando, sin robar el foco. La onda ocupa el hueco del texto y late con el micrófono.
- **`⇧⌃fn`** la abre lista para escribir, con el campo vacío y el cursor dentro.
- **Un clic en la onda** pasa a texto en la misma ventana. **El micrófono en texto** vuelve a voz y empieza a escuchar al instante.

Contenido:

- **Escribir y abrir.** El campo busca a la vez en apps y archivos, y las apps van siempre primero: escribe la mitad del nombre y Enter abre la seleccionada. No hay fila de «Preguntar a Enki»; si no hay coincidencias, Enter envía lo escrito al cerebro y la respuesta se pinta mientras se habla, con la frase que suena resaltada.
- **Buscar.** Apps del sistema y del usuario, nombres de archivo y contenido (Spotlight; si falta índice, recorre Documentos, Escritorio, Descargas e iCloud). ↑↓ y ratón mueven la selección; Enter abre; el icono de rejilla abre el lanzador de apps dentro del panel.
- **Adjuntar contexto.** Si habías seleccionado un archivo y luego preguntas sin coincidencias, ese archivo va como adjunto.
- **Vista previa.** QuickLook a la derecha del resultado seleccionado, también cuando el turno vino por voz y la respuesta menciona una ruta existente.
- **Alto automático.** Crece justo lo que pide el contenido, hasta un máximo de pantalla, y luego hace scroll. Sin huecos vacíos: el pie solo aparece cuando hay resultados.
- **Controles.** Micrófono, cuadrado (aborta y cierra) y engranaje; en voz también el lápiz, entre el cuadrado y el engranaje, que se enciende mientras dibuja. No hay aspa.
- **Cierre.** Esc, el cuadrado o un clic fuera. Con el lápiz dibujando, el clic fuera no cierra.
- **Ajustes** con el engranaje o el avatar: apariencia (cristal, opacidad, desenfoque, borde y halo, posición libre o presets), voz (idioma, lista, ritmo, probar), sesión (nombre, historial, retención, borrar), permisos con estado y atajo a Ajustes del Sistema, y autonomía. Todo se aplica a la misma píldora.

## Autonomía

- **Completa:** actúa dentro de lo pedido.
- **Parcial:** pregunta antes de acciones serias o destructivas.
- **Mínima:** propone un plan y pide permiso antes de todo, con Sí/No en la superficie (Enter/Esc).

Lo destructivo o irreversible se pregunta siempre, igual que en OpenCode. La autonomía se implementa en el contrato del prompt y en `--auto`; no es una barrera de seguridad adicional.

## Lápiz y señales

- **Lápiz** (icono en la píldora o menú): convierte la pantalla en un lienzo. Cada trazo guarda la zona y una captura de lo que había debajo; al terminar, esas imágenes van adjuntas a la petición. El prompt dice en qué app estabas y cuántas zonas marcaste.
- **Señalar por voz**: «señálame el botón Guardar» no pasa por el modelo. La app captura la pantalla, hace OCR (Vision, es-ES/en-US), localiza el texto y dibuja un anillo con etiqueta 3 s. También por `command.txt` (`mark <texto>`).
- El lápiz es un interruptor **dentro del turno**: dibuja o devuelve el ratón a las apps. Al terminar el turno, los trazos se van con él.

## Sesión y retención

La sesión de voz se crea una vez y se reutiliza. Se renueva sola cada `refreshDays` días (1–30, por defecto 7) para que el historial no crezca sin fin. La comprobación corre al arrancar y cada 6 h.

## Voz

- Tres idiomas de respuesta: **castellano (España)**, **català**, **English**. La cláusula de idioma se añade al prompt y los términos técnicos se quedan en inglés.
- Voz automática por idioma (Mónica, Montse, Samantha…), o una voz concreta elegida a mano.
- Lista agrupada por género (femeninas/masculinas) y filtrada por idioma. El inventario lo genera la app (`voices.json`); no se ejecuta `say -v ?` desde la UI.

## Límites conocidos

- Solo macOS (AppKit, `say`, Vision, `screencapture`, `ps`/`sysctl` en los mods).
- El atajo `⌃fn` depende de Accesibilidad; los monitores de teclado no ven eventos si la app no tiene el permiso.
- El modo voz está pensado para respuestas de una o dos frases: el prompt lo pide y `say` corta a 320 caracteres.
- Si whisper no está o falta el modelo, el turno falla con un mensaje, no hay alternativa en la nube.
- La app es `.accessory`: no tiene icono en el Dock, solo en la barra de menús (`◇` en reposo, `◉` ocupada). El menú de esa barra reúne Invocar, Ajustes…, Lápiz y Salir.
