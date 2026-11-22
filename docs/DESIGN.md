# Diseño

La app no tiene ventana principal: tiene **una superficie** que aparece cuando hace falta. Todo lo demás (ajustes, destinos) son superficies pequeñas que se abren encima y se van.

## Principios

1. **Una cosa a la vez.** La píldora no muestra botones salvo el lápiz. No hay barra de herramientas, ni menú dentro, ni estados vacíos.
2. **El color dice quién habla.** Rojo = tú. Verde = el agente. El resto es negro cálido y hueso.
3. **Nada de chrome.** Sin barra de título, sin sombra dura, sin esquinas rectas. La píldora es una cápsula; los paneles, tarjetas de 12 px.
4. **Silencio visual.** En reposo no hay nada en pantalla. El icono de la barra (`◇`) es toda la presencia.
5. **Movimiento corto.** 140 ms para aparecer, 220 ms para irse, onda a 30 fps. Nada rebota ni gira.

## Paleta

| Token | Valor | Uso |
|---|---|---|
| `bg` | `#0D0D0E` | fondo de referencia / ajustes |
| `panel` | `rgba(14,14,14,0.97)` | selector de destinos |
| `foreground` | `#F2F0EB` | texto principal (hueso) |
| `muted` | `rgba(255,255,255,0.55)` | texto secundario |
| `dim` | `rgba(255,255,255,0.32–0.38)` | etiquetas, detalles |
| `border` | `rgba(255,255,255,0.10)` | bordes de 1 px |
| `user` | `#FF2D2D` | onda al escuchar; presets rojo, naranja, rosa, violeta, amarillo, blanco |
| `agent` | `#35E07A` | onda al hablar/pensar; presets verde, teal, azul, celeste, lima, blanco |
| `error` | rojo del sistema | borde de la píldora y sonido `Basso` |

La píldora pinta su fondo a `white 0.06` con alpha propio (`opacity`), borde `white 0.10`; el avatar, la onda y el lápiz van **siempre a plena opacidad**. La transparencia solo afecta al fondo, nunca al contenido.

## Píldora

Geometría base **322 × 62** (se escala de 0,6 a 1,5):

| Elemento | Medida |
|---|---|
| Cápsula | 322×62, radio 31 (alto/2), borde 1 px |
| Avatar | círculo de 36 px en x=12, centrado; imagen recortada en círculo; anillo `white 0.18` |
| Onda | de x=58 a x=236 (ancho 178… el área va de 58 a `width-86`), 26 columnas × 7 filas |
| Punto | radio 1,9 px (0,75–1,1 según intensidad), separación vertical 6,4 px |
| Lápiz | zona de 30×30 en x=`width-78`, centrada; SF Symbol `pencil` a 13 px |
| Halo del lápiz | solo al pasar el ratón: `white 0.11`; pulsado `0.20` |

La matriz de puntos usa 7 filas para dar altura sin barras: cada columna toma su nivel y las filas se encienden según la distancia al centro (`alpha = 0.10 + lit·0.92`). En `thinking` las columnas recorren una senoide; en `transcribing` la onda real se atenúa al 55 %; en `idle/error`, al 30 %.

Estados visuales:

| Fase | Color de onda | Fondo/borde |
|---|---|---|
| `listening` | `user` | normal |
| `transcribing` | `agent` atenuado | normal |
| `thinking` | `agent`, senoide | normal |
| `speaking` | `agent` | normal |
| `error` | `user` atenuado | borde `systemRed` 0.9 |

Posiciones: `free` (se arrastra y se recuerda; si cae fuera de pantalla se recorta al área visible) y los nueve presets de la cuadrícula (esquinas, bordes y centro), con 28/32 px de margen. Sin posición junto al cursor: el puntero no debe tapar la píldora ni impedir escribir.

## Selector de destinos

Panel de **430 px** de ancho, alto calculado (cabecera 46 + 24 por sección + 34 por fila + 12), radio 12, fondo `white 0.055` al 97 %, borde `white 0.10`.

- Cabecera: «ENVIAR A» (10,5 semibold, `white 0.42`) y la petición recortada a 72 caracteres (`white 0.55`).
- Filas: título 12,5; detalle 10,5 a la derecha (`white 0.38`); máximo 45 % del ancho para el detalle.
- Selección: relleno `agent` al 18 %, barra vertical de 2,5 px a la izquierda.
- Teclado: ↑↓, Enter, Esc. Se abre junto al cursor y devuelve el foco a la app anterior al cerrar.

## Ajustes

Superficie actual: **900 × 660**, misma piel que la píldora, pestañas de 12 px semibold y separadores. Orden:

1. **Apariencia** — cristal, opacidad (5–100 %), desenfoque (0–40), colocación (nueve presets + libre), onda del usuario y del agente, borde y halo con color y opacidad, avatar.
2. **Voz** — idioma (Castellano / Català / English), voz (lista agrupada por género, solo del idioma elegido), ritmo (120–280), botón de prueba.
3. **Sesión** — nombre, días de retención (1–30) y borrar historial.
4. **Permisos** — estado de micrófono, Accesibilidad y Grabación de pantalla, con atajo a Ajustes del Sistema.
5. **Autonomía** — completa, parcial o mínima.
6. Pie — **Cerrar** y **Aplicar**; nada se escribe hasta aplicar, salvo la vista previa, que se pinta al instante con el borrador.

Tipografía: SF Pro del sistema; 12–13 px para texto, 10–11 para etiquetas, 9,5 para cabeceras de sección. Sin fuente custom: la app debe verse igual en cualquier Mac.

## Referencia estática

`design/preview.html` reproduce la píldora y los ajustes con la paleta y las medidas de arriba. Sirve para discutir la interfaz en el navegador sin compilar; **no es la app** y no comparte código con ella.

## Decisiones de superficie (2026-11-18)

- **Los ajustes viven dentro de la píldora.** Al pulsar el engranaje, la cápsula se expande a un panel con las mismas secciones; no hay ventana aparte. La transición dura lo mismo que aparecer (140–200 ms) y se cierra con Esc o al aplicar.
- **El menú de la barra abre los mismos ajustes.** El icono `◇` despliega: **Invocar** (`⌃fn`), **Ajustes…**, **Lápiz** y **Salir**. Un solo estado, dos puertas.
- **La app se queda en la barra de menús** (`.accessory`), sin icono en el Dock.
- **El lápiz y la señalización son producto base**, no un extra.
- **Campo tipo Spotlight:** la píldora ya crece a un campo para escribir o dictar órdenes sin hablar, en la misma superficie.

Resuelto: el alto crece con el contenido hasta `visibleFrame − 60`, con scroll interno; el foco entra en el campo al abrir en texto y Esc cierra.
