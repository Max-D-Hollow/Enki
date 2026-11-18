# Decisiones

Registro de lo que se decidió y por qué. Si algo cambia, se reescribe la entrada; no se acumulan versiones.

## Producto

**La píldora, no una ventana.** El asistente aparece en la posición elegida y desaparece. Una ventana de chat habría convertido el producto en otro chat; la píldora mantiene el turno corto y la atención en lo que estás haciendo.

**Respuestas de una o dos frases.** El prompt lo pide explícitamente y `say` corta a 320 caracteres. Es una decisión de producto: si la respuesta es larga, se lee, no se escucha.

**El turno se cierra solo.** 10 s sin voz o 5 min de máximo. Sin botón de parar visible: `⌃fn` hace de interruptor.

**Colores con significado.** Rojo = usuario, verde = agente. Al cambiar de ajustes a mitad de respuesta, la onda **sigue verde**: `apply()` respeta la fase `speaking` en vez de devolverla al color de escucha.

**El lápiz pertenece al turno.** Los trazos se guardan con la captura de lo que había debajo y se borran al terminar. No hay historial de dibujos.

## Voz e idioma

**Tres idiomas de respuesta, independientes del audio.** `language` decide en qué se responde (cláusula en el prompt y `whisper -l`), aunque el audio venga en otra lengua o con ruido. Los términos técnicos se quedan en inglés.

**Voz automática por listas clásicas.** macOS lista voces nuevas con etiqueta (`Mónica (Spanish (Spain))`) y el orden de `say -v ?` no es el esperado: sin una lista de nombres clásicos (es: Mónica, Paulina, Jorge, Diego; ca: Montse; en: Samantha, Alex, Daniel), la automática caía en Eddy. Se prueba la lista, luego la región principal (`es_ES`, `ca_ES`, `en_US`), luego la primera.

**El género se corrige a mano.** `NSSpeechSynthesizer` devuelve `neuter` para las Eloquence; se mapean por nombre (Flo, Grandma, Sandy, Shelley = femeninas; Eddy, Reed, Rocko, Grandpa = masculinas). En castellano no hay voz masculina natural instalada: las masculinas son Eloquence; para una real hay que instalar Jorge o Diego desde Ajustes del Sistema.

**`voices.json` en vez de ejecutar `say` desde la UI.** La app genera el inventario en cada arranque (`name`, `lang`, `gender`) y la interfaz lo lee. Así la UI no depende de parsear una tabla de texto y la lista puede agrupar por género.

**Parseo de `say -v ?` por la última palabra.** El nombre lleva espacios y paréntesis; el locale es la última palabra de la línea, no una columna fija.

## Cerebro y sesión

**Sesión propia, creada con un `run` normal.** Con `--session <id nuevo>`, OpenCode no hereda el contexto de la cuenta y el modelo gratuito responde 429. La app crea la sesión con `opencode run --format json --title Enki "Hola"`, guarda el id en `voice-session.txt` y lo reutiliza.

**Sesiones del usuario sin aislar.** Para los destinos de sesión se quita `XDG_DATA_HOME` del entorno y se ejecuta en la carpeta del proyecto, para que la respuesta tenga el contexto real.

**Frases en cuanto llegan.** `opencode` emite JSON por líneas; `StreamParser` suelta frases completas en cuanto aparecen para que la voz empiece antes de que termine la respuesta. La espera percibida baja de segundos a la primera frase.

**Envolvente sintética.** `say` no expone amplitud; la onda al hablar se genera a partir del texto (sílabas por vocales, pausas en la puntuación, 30 valores/s). El final es exacto porque lo marca el proceso.

**Corte duro a los 150 s.** Una respuesta colgada no puede dejar el turno abierto para siempre.

## Interfaz

**Ajustes por fichero.** La app sondea `config.json` cada segundo (fecha + tamaño) y lo recarga. No hay IPC ni notificaciones: el fichero es la API. Lo mismo con `preview.json` (0,1 s) para que los sliders pinten la píldora real.

**La transparencia solo afecta al fondo.** Avatar, onda y lápiz van siempre a plena opacidad; si no, la píldora se vuelve ilegible a 20 %.

**Escala 0,6–1,5.** La ventana cambia de tamaño y el dibujo se escala en el contexto gráfico, no se rehace.

**Ajustes fuera de la app (deuda).** El panel vivía en un mod de Herdr de 681 líneas. Funcionó, pero ataba el producto a Herdr.

## Plataforma

**Firma ad-hoc con requisito por identificador.** Si el requisito fuese el cdhash (lo que hace `codesign -s -` por defecto), macOS invalidaría el permiso de Grabación de pantalla en cada recompilación. `identifier "dev.maxasum.invocacion"` lo mantiene.

**Monitores de teclado, no `CGEvent` tap.** En esta app el tap se creaba desactivado (necesita Input Monitoring) y no había forma de revivirlo. Los monitores usan Accesibilidad, que ya se pide.

## Separación de Herdr (2026-11-18)

La app pasa a ser un proyecto independiente. Se retiran `invocacion` e `invocacion-ajustes` de Herdr para evitar conflictos y se conservan en `reference/herdr-mods/`. La app mantiene `SIGUSR1`, `SIGUSR2`, `state.json` y `command.txt` como API local, pero ninguna interfaz vive ya en Herdr.

Rebautizada como **Enki** (2026-11-18): nombre visible, bundle `Enki.app`, ejecutable `enki` y carpeta de datos `Application Support/Enki` (se migra sola la antigua `Invocacion`). El identificador técnico sigue siendo `dev.maxasum.invocacion` para no invalidar los permisos de macOS; cambiarlo obliga a volver a concederlos.

Superficie decidida: **los ajustes viven dentro de la píldora** (se expande al pulsar el engranaje) y también se abren desde **Ajustes…** en el menú de la barra, junto a Invocar, Lápiz y Salir. La app sigue siendo `.accessory`, sin Dock. El lápiz es producto base. Dirección futura: un campo tipo Spotlight dentro de la píldora para escribir o dictar órdenes.

## Superficie, 2026-11-18

**SwiftUI dentro de `NSPanel`, no una ventana normal.** La píldora sigue siendo AppKit y dibuja el modo voz compacto. Buscar, escribir, la respuesta y los ajustes viven en una superficie aparte con material de cristal; así el atajo `⌃fn` no cambia de comportamiento y la app continúa siendo `.accessory`.

**`⇧⌃fn` abre el texto sin pasar por la voz (2026-11-18).** La variante con Mayúsculas va primero en el monitor: si está pulsada, abre la superficie y no inicia escucha. El clic en la onda se conserva.

**Abrir sí roba el foco; `⌃fn` no.** El clic en la píldora es una acción deliberada de teclado y ratón: la superficie se hace `key`, el campo toma el foco y al cerrar se reactiva la app anterior. El atajo de voz nunca activa la app.

**Búsqueda en dos tiempos.** `mdfind` por nombre al instante y por contenido con retardo; si Spotlight no devuelve nada, un recorrido acotado de Documentos, Escritorio, Descargas e iCloud. El índice no se toca ni se duplica.

**La autonomía es contrato, no sandbox.** El nivel se escribe en el prompt (`full`/`partial`/`minimal`) y `minimal` añade la fila Sí/No. `opencode --auto` sigue aprobando permisos no denegados: la barrera real de lo destructivo es la política de OpenCode y el contrato del prompt.

**Posición libre se recuerda y se recorta.** Arrastrar guarda `freeX/freeY`; al colocar y al soltar se limita al `visibleFrame`, para que la píldora no quede bajo la barra de menús.

**La píldora y la superficie comparten piel.** Radio 26, cristal oscuro, avatar de 60, lupa y los mismos iconos y márgenes. La píldora conserva el lápiz (solo existe en voz). La zona de la onda ocupa el hueco del campo de texto y es lo único que abre la superficie al hacer clic; el resto de la píldora sigue sirviendo para arrastrarla.

**Borde y halo configurables, separados de la onda.** `colorBorder`, `borderEnabled` y `borderAlpha` afectan a píldora y superficie. Apagarlos no oculta el aviso de error, que sigue siendo rojo.

**Sin posiciones junto al cursor (2026-11-18).** `cursor`, `follow` y `corner` se retiran: el puntero podía quedar encima de la píldora y estorbar el clic o la escritura. Quedan `free` con memoria y los nueve presets; las configuraciones viejas migran a `center`.
