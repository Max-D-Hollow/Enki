# Enki

<p align="center">
  <img src="assets/avatar.png" alt="Enki" width="128" />
</p>

<h3 align="center">Enki</h3>
<p align="center">Asistente de voz y escritorio para macOS, con integración a OpenCode.</p>

**Desarrollado por Maxasum.D.Hollow.**

Enki es una app nativa de macOS para hablar con tus agentes de IA desde cualquier lugar del escritorio. Pulsa **⌃fn**, habla, y recibe la respuesta en voz. Pulsa **⇧⌃fn** para abrir la misma píldora en modo texto. Voz, texto, búsqueda local y ajustes conviven en una sola superficie flotante, sin cambiar de ventana.

> Proyecto independiente. Pensado para usarse con [OpenCode](https://opencode.ai) como motor principal.

---

## Qué hace Enki

- **Habla con tus agentes**: dictado con Whisper local, respuesta por voz (`say`) y streaming de texto en pantalla.
- **Una sola píldora**: modo voz (onda animada), modo texto/búsqueda, panel de respuesta y ajustes. Un clic en la onda pasa de voz a texto.
- **Búsqueda en el Mac**: encuentra apps y archivos con rapidez (Spotlight y atajos locales).
- **Atajos locales** sin pasar por el modelo: “abre Safari”, “abre el navegador y busca…”, “muéstrame… / señala…”, “abre ajustes del sistema”, etc.
- **Control en pantalla**: lápiz para marcar zonas y señalización guiada.
- **Sesión con OpenCode**: usa tu sesión/agente de OpenCode; autonomía configurable (completa/parcial/mínima).
- **Privacidad práctica**: capturas solo bajo demanda y sin retención más allá del turno.

---

## Interfaz (capturas)

A continuación se muestran imágenes de referencia de la app (ubicadas en `assets/` y `Ui ejemplos/` del repositorio, cuando estén disponibles).

### Avatar / identidad visual

<p align="center">
  <img src="assets/avatar.png" alt="Avatar de Enki" width="160" />
</p>

### Modo voz (píldora)

- Se activa con **⌃fn**. La onda responde al micrófono y al habla del agente.
- Colores de onda configurables en Ajustes (usuario/agente).
- Desde la onda puedes pasar a **modo texto** con un clic.

![Referencia modo voz](assets/avatar.png)

### Modo texto y búsqueda

- Se activa con **⇧⌃fn** o desde el modo voz.
- Buscador de apps y archivos del Mac con resultados inmediatos.

![Referencia modo texto/búsqueda](assets/avatar.png)

### Ajustes

- Apariencia (colores, opacidad, posición), voz (idioma, voz del sistema, velocidad), sesión, autonomía y permisos.

![Referencia ajustes](assets/avatar.png)

> **Nota:** si tienes capturas reales de pantalla, colócalas en una carpeta (por ejemplo `docs/images/`) y reemplaza las rutas anteriores. Un video corto de demostración también puede añadirse más adelante (por ejemplo `docs/demo.mp4`).

---

## Requisitos

- macOS 13+ (probado en macOS recientes).
- Flujo recomendado:
  - [OpenCode](https://opencode.ai) instalado (`opencode` en PATH).
  - `whisper-cli` (whisper.cpp) para dictado.
  - `sox` para remuestreo de audio (opcional, recomendado).
  - Modelo Whisper, por ejemplo `ggml-small-q5_1.bin` en `~/Library/Application Support/Enki/models/`.

En el **primer arranque**, Enki muestra un asistente de configuración inicial (onboarding) para guiar permisos y ajustes básicos.

---

## Instalación

### Opción A: DMG (recomendado)

1. Descarga **`Enki-0.0.1.dmg`** desde la sección [Releases](../../releases) de GitHub.
2. Abre el DMG y arrastra **Enki.app** a **Aplicaciones**.
3. Abre Enki desde **Aplicaciones**. La primera vez, macOS puede advertir por ser una app descargada.

> Si aparece una advertencia de seguridad: **Ajustes del Sistema → Privacidad y seguridad** y permite abrir Enki.

**Firma y autor:** Enki está desarrollado por **Maxasum.D.Hollow**. La app se distribuye como binario firmado de forma ad-hoc en builds locales; para distribución pública se recomienda firmar y notarizar con una identidad de Apple Developer.

### Opción B: Homebrew (Cask)

Ejemplo (si publicas un tap o cask):

```bash
# Ejemplo con tap propio
brew tap TU_USUARIO/tap
brew install --cask enki
```

También puedes instalar desde un cask local del repositorio tras generar el DMG:

```bash
brew install --cask ./Casks/enki.rb
```

> Recuerda actualizar `version`, `url` y `sha256` en `Casks/enki.rb` cuando publiques una release.

---

## Primer arranque y permisos

En el primer inicio, Enki solicitará permisos de macOS (según uso):

- **Micrófono** (dictado).
- **Accesibilidad** (atajos ⌃fn / ⇧⌃fn).
- **Grabación de pantalla** (señalización y lápiz).

También puede pedir **Automatización** al controlar otras apps.

Datos en: `~/Library/Application Support/Enki/`.

---

## Uso rápido

| Acción | Cómo |
|--------|------|
| Hablar con Enki | Pulsa **⌃fn**, habla, pulsa **⌃fn** de nuevo para enviar (o espera silencio según ajustes). |
| Escribir | Pulsa **⇧⌃fn** o haz clic en la onda. |
| Buscar apps/archivos | Abre modo texto/búsqueda y escribe. |
| Ajustes | Engranaje en la píldora o menú de barra. |

Ejemplos de comandos locales: “abre Safari”, “abre el navegador y busca recetas”, “muéstrame el botón Guardar”, “abre ajustes del sistema”, “modo texto”.

---

## Desarrollo (compilar desde fuente)

```bash
git clone <tu-repo>
cd Enki
./enki.sh
```

El script compila con `swiftc`, genera `bin/Enki.app`, copia recursos e icono y abre la app. Requiere Xcode Command Line Tools.

Para generar un DMG local:

```bash
./scripts/make_dmg.sh
```

---

## Documentación

En `docs/`: producto, arquitectura, decisiones, roadmap e integración histórica.

---

## Autor

**Maxasum.D.Hollow**

## Licencia

Por definir (añade un archivo `LICENSE` si aplica).