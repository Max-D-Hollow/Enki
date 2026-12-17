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

**Ajustes por fichero.** La app sondea `config.json` cada segundo (fecha + tamaño) y lo recarga. No hay IPC ni notificaciones: el fichero es la API. Los sliders escriben el borrador y la propia superficie se repinta al instante; no hace falta un canal de vista previa.

**La transparencia solo afecta al fondo.** Avatar, onda y lápiz van siempre a plena opacidad; si no, la píldora se vuelve ilegible a 20 %.

**Ajustes dentro de la píldora.** El engranaje o el avatar abren los ajustes en la misma superficie; «Aplicar» guarda, «Cerrar» vuelve al modo anterior. `scale` queda en `Config` por compatibilidad, pero ya no hay control: solo escalaba la antigua píldora AppKit.

**Una sola píldora (2026-11-21).** Voz, texto, respuesta y ajustes son la misma ventana y la misma piel. La píldora AppKit y su controlador desaparecen; `SurfaceController` atiende los tres modos y la onda ocupa el hueco del campo de texto. `⌃fn` abre en voz; `⇧⌃fn`, en texto; un clic en la onda pasa a texto con el campo vacío; el micrófono en texto vuelve a voz y escucha al instante.

**Cierre explícito, sin botones de más.** Esc, el cuadrado y un clic fuera cierran. No hay aspa ni chevron. Con el lápiz dibujando, el clic fuera no cierra: el trazo es parte del turno. El lápiz sigue siendo un interruptor dentro de la voz.

**Alto exacto y sin saltos.** El panel mide cabecera + respuesta real + filas exactas + pie, con un máximo de `visibleFrame − 60` y scroll interno. Crece pegado al borde que marca la posición (arriba crece hacia abajo, abajo hacia arriba). Un turno de voz sin transcripción ni respuesta no deja una píldora vacía.

**La pantalla se fija al abrir.** La píldora aparece en la pantalla donde está el cursor y se queda ahí mientras esté abierta; mover el ratón a otra pantalla no la arrastra ni la recorta contra el borde. Al arrastrarla a otra pantalla, esa pasa a ser la suya.

## Plataforma

**Firma ad-hoc con requisito por identificador.** Si el requisito fuese el cdhash (lo que hace `codesign -s -` por defecto), macOS invalidaría el permiso de Grabación de pantalla en cada recompilación. `identifier "dev.maxasum.invocacion"` lo mantiene.

**Monitores de teclado, no `CGEvent` tap.** En esta app el tap se creaba desactivado (necesita Input Monitoring) y no había forma de revivirlo. Los monitores usan Accesibilidad, que ya se pide.

## Separación de Herdr (2026-11-18)

La app pasa a ser un proyecto independiente. Se retiran `invocacion` e `invocacion-ajustes` de Herdr para evitar conflictos y se conservan en `reference/herdr-mods/`. La app mantiene `SIGUSR1`, `SIGUSR2`, `state.json` y `command.txt` como API local, pero ninguna interfaz vive ya en Herdr.

Rebautizada como **Enki** (2026-11-18): nombre visible, bundle `Enki.app`, ejecutable `enki` y carpeta de datos `Application Support/Enki` (se migra sola la antigua `Invocacion`). El identificador técnico sigue siendo `dev.maxasum.invocacion` para no invalidar los permisos de macOS; cambiarlo obliga a volver a concederlos.

Superficie decidida: **los ajustes viven dentro de la píldora** (se expande al pulsar el engranaje) y también se abren desde **Ajustes…** en el menú de la barra, junto a Invocar, Lápiz y Salir. La app sigue siendo `.accessory`, sin Dock. El lápiz es producto base. Dirección futura: un campo tipo Spotlight dentro de la píldora para escribir o dictar órdenes.

## Superficie, 2026-11-21

**SwiftUI dentro de `NSPanel`.** Todo el producto es una superficie SwiftUI con material de cristal sobre un `NSPanel` sin marco, `canBecomeKey` y nivel `screenSaver`. La app sigue siendo `.accessory`.

**`⇧⌃fn` abre el texto sin pasar por la voz.** La variante con Mayúsculas va primero en el monitor: si está pulsada, abre el modo texto sin escuchar. `⌃fn` abre en voz.

**Abrir el texto sí roba el foco; `⌃fn` no.** Abrir en texto es una acción deliberada: el panel se hace `key`, el campo toma el foco y al cerrar se reactiva la app anterior solo si nadie lo ha tomado ya. El atajo de voz nunca activa la app.

**Búsqueda en dos tiempos.** `mdfind` por nombre al instante y por contenido con retardo; si Spotlight no devuelve nada, un recorrido acotado de Documentos, Escritorio, Descargas e iCloud. El índice no se toca ni se duplica.

**La autonomía es contrato, no sandbox.** El nivel se escribe en el prompt (`full`/`partial`/`minimal`) y `minimal` añade la fila Sí/No. `opencode --auto` sigue aprobando permisos no denegados: la barrera real de lo destructivo es la política de OpenCode y el contrato del prompt.

**Posición libre se recuerda y se recorta.** Arrastrar guarda `freeX/freeY`; al colocar y al soltar se limita al `visibleFrame`, para que la píldora no quede bajo la barra de menús.

**Una piel para los tres modos.** Radio 26, cristal oscuro, avatar, lupa, micrófono, cuadrado y engranaje con los mismos márgenes. En voz, la onda ocupa el hueco del campo; también es la zona de arrastre, y el lápiz vuelve a su sitio entre el cuadrado y el engranaje, encendiéndose mientras dibuja. En texto se arrastra desde la lupa. En ajustes, desde la cabecera.

**Borde y halo configurables, separados de la onda.** `colorBorder`, `borderEnabled` y `borderAlpha` afectan a toda la píldora. Apagarlos no oculta el aviso de error, que sigue siendo rojo.

**Sin posiciones junto al cursor (2026-11-18).** `cursor`, `follow` y `corner` se retiran: el puntero podía quedar encima de la píldora y estorbar el clic o la escritura. Quedan `free` con memoria y los nueve presets; las configuraciones viejas migran a `center`.

## Distribución y primer arranque (2026-12-17)

**Release v0.0.1 con firma ad-hoc.** El DMG `dist/Enki.dmg` contiene `Enki.app` y un enlace a `/Applications`; la app se firma ad-hoc con requisito por identificador (`dev.maxasum.invocacion`). Al no haber Apple Developer ID, Gatekeeper puede pedir permiso en Ajustes o quitar la cuarentena con `xattr`.

**Onboarding real, no solo informativo.** El asistente instala dependencias con Homebrew y descarga el modelo Whisper con progreso, pide todos los permisos con estado en vivo, lista/crea agentes de OpenCode (`~/.config/opencode/agents/<id>.md`) y permite continuar una sesión existente escribiendo su id en `data/voice-session.txt`. El agente elegido se guarda en `Config.agent` y se pasa a `opencode run` con `--agent`.

**Tap público separado del repo privado.** El cask vive en `Max-D-Hollow/homebrew-enki` y apunta al DMG publicado en las releases de ese tap, para que `brew tap max-d-hollow/enki && brew install --cask enki` funcione sin exponer el repositorio principal. La release v0.0.1 de `Max-D-Hollow/Enki` conserva el mismo `Enki.dmg` con su SHA-256.
