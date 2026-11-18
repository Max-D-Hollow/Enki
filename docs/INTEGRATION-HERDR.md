# Integración con Herdr (histórico)

> Documento histórico. Entonces la app se llamaba **Invocación**; desde el 18 de noviembre de 2026 es **Enki**. Los nombres, rutas y mods que aparecen aquí son los de aquella integración.

Hasta el 18 de noviembre de 2026, Invocación se veía y se configuraba **dentro de Herdr**, con dos mods. La app ya era independiente por dentro; los mods eran la interfaz y el lanzador. Se han retirado para que el proyecto no dependa de Herdr. Este documento conserva el contrato por si algún día se quiere reconectar.

## Qué hacía cada mod

### `invocacion` — bloque de la barra lateral

- Leía `~/Library/Application Support/Invocacion/data/state.json` cada 700 ms y mostraba el estado: «En reposo», «Escuchando», «Transcribiendo», «Pensando», «Hablando», «Error», con un punto del color del tema.
- **Invocar**: `pkill -f "Invocacion.app/Contents/MacOS/invocacion"` para saber si estaba viva; si no, `open` sobre la app y espera de 1,5 s; después `pkill -USR1 -f …`.
- **Ruedecita**: abría el mod `invocacion-ajustes` como ventana de 540×880, o la cerraba usando `shared("ajustesAbierto")` / `ajustesCerrar`.
- Rutas de lanzamiento: `localStorage.appPath`, `~/Applications/Invocacion.app`, y la ruta del volumen de desarrollo.

### `invocacion-ajustes` — panel de ajustes

- Escribía `config.json` (atómico) y `preview.json` (vista previa en vivo).
- Leía `voices.json` para la lista de voces y `models/` para el modelo.
- Secciones: Colores, Píldora, Sesión, Voz. Nada se aplicaba hasta pulsar **Aplicar**.
- El idioma limpiaba `voice` (volvía a Automática) y cerraba la lista.
- Fuente de los sliders: 0–100 mapeado a los rangos reales (tamaño 0,6–1,5; rate 120–280; blur 0–40; días 1–30).

## Contrato que sigue existiendo en la app

La app **no necesita Herdr** para nada de esto, pero lo conserva porque es útil como API local:

| Canal | Uso |
|---|---|
| `state.json` | fase, transcripción y respuesta; cualquier cosa puede leerlo |
| `SIGUSR1` | alterna el turno |
| `SIGUSR2` | abre el lápiz |
| `command.txt` | `pencil`, `refresh-session`, `mark <texto>` |
| `config.json` | ajustes; se recargan solos al cambiar |
| `preview.json` | vista previa de la píldora |
| `voices.json` | inventario de voces |

`hc` es la única dependencia de Herdr que queda **dentro** de la app: el destino «agentes» lista terminales con `hc ls --json` y les escribe con `hc send`. Si `hc` no está, ese destino simplemente no aparece.

## Cómo reconectar más adelante

Opciones, de menos a más acoplada:

1. **Lanzador externo**: un botón o atajo que ejecute `open -a Invocacion` y `kill -USR1`. No requiere tocar la app.
2. **URL scheme** (`invocacion://toggle`, `invocacion://pencil`): más limpio que `pkill` y funciona desde cualquier app. Requiere registrar el scheme en `Info.plist` y un `application(_:open:)`.
3. **CLI propio** (`invocacion toggle`): un binario pequeño o el mismo ejecutable con argumentos; útil para scripts.
4. **Mod de Herdr otra vez**: solo si el producto vuelve a querer presencia en la barra lateral; entonces el mod debería ser un cliente fino de la API de arriba, nunca dueño de los ajustes.

Lo que **no** conviene repetir: que la UI de ajustes viva en Herdr. El panel de 681 líneas en JavaScript fue el mayor coste de mantener esta app y la razón principal de separarla.

## Lo que se pierde al retirar los mods

- No hay botón «Invocar» en la barra lateral: se usa `⌃fn` o el menú de la barra de menús.
- No hay interfaz de ajustes: hasta que la app tenga la suya, `config.json` se edita a mano.
- El estado ya no se ve en Herdr; la píldora y el icono `◇/◉` son la única señal.
