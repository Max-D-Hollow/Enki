# Enki

<p align="center">
  <img src="assets/avatar.png" alt="Enki" width="128" />
</p>

**Enki** es una app nativa de macOS para hablar con tus agentes de IA desde cualquier lugar del escritorio. Pulsa **⌃fn**, habla, y recibe la respuesta en voz. Pulsa **⇧⌃fn** para abrir la misma píldora en modo texto. Voz, texto, búsqueda local y ajustes conviven en una sola superficie flotante, sin cambiar de ventana.

> Proyecto independiente (antes parte de Herdr). Código abierto, pensado para usarse con [OpenCode](https://opencode.ai) como motor principal.

---

## Qué hace Enki

- **Habla con tus agentes**: dictado con Whisper local, respuesta por voz (`say`), y streaming de texto en pantalla.
- **Una sola píldora**: modo voz (onda animada), modo texto/búsqueda, panel de respuesta y ajustes. Un clic en la onda cambia a texto.
- **Búsqueda en el Mac**: encuentra apps y archivos rápido (Spotlight + atajos locales).
- **Atajos locales** sin pasar por el modelo: “abre Safari”, “abre el navegador y busca…”, “muéstrame… / señala…”, “abre ajustes del sistema”, etc.
- **Control de pantalla**: lápiz para marcar zonas, señalización (“señala el botón…”).
- **Sesión con OpenCode**: usa tu sesión/agente de OpenCode; puedes elegir autonomía (completa/parcial/mínima).
- **Privacidad práctica**: captura solo bajo demanda, sin retención de capturas más allá del turno.

---

## Capturas (UI)

> Las siguientes imágenes muestran la interfaz actual. Si añades capturas nuevas en `docs/images/`, actualiza estas rutas.

### Píldora en modo voz (escuchando / hablando)
<!-- Reemplaza por capturas reales cuando las tengas -->
- Onda verde: nivel del micrófono / habla del usuario.
- Onda roja/verde según estado del agente (configurable en Ajustes).
- Ejemplo visual: `assets/avatar.png` es el avatar que aparece en la cabecera.

![Avatar de Enki](assets/avatar.png)

### Modo texto y búsqueda
- Abre con **⇧⌃fn** o haciendo clic en la onda desde modo voz.
- Busca apps y archivos del Mac; abre resultados al instante.

### Ajustes
- Apariencia (colores, opacidad, posición), voz (idioma, voz del sistema, velocidad), sesión (nombre, días de retención), autonomía y permisos.

> **Demo en video (próximamente)**: se puede grabar un corto mostrando ⌃fn → dictado → respuesta hablada → ⇧⌃fn → búsqueda → ajustes. (Pendiente de añadir archivo, por ejemplo `docs/demo.mp4`.)

---

## Requisitos

- macOS 13+ (probado en macOS recientes).
- Para el flujo completo (recomendado):
  - [OpenCode](https://opencode.ai) instalado (`opencode` en PATH).
  - `whisper-cli` (whisper.cpp) para dictado.
  - `sox` para remuestreo de audio (opcional pero recomendado).
  - Modelo Whisper, por ejemplo `ggml-small-q5_1.bin` en `~/Library/Application Support/Enki/models/`.

En el **primer arranque**, Enki puede guiarte para completar configuración básica (onboarding). Algunas dependencias pueden requerir instalación manual según tu entorno.

---

## Instalación

### Opción A: Descargar el DMG (recomendado)

1. Ve a [Releases](../../releases) y descarga **`Enki-0.0.1.dmg`** (macOS).
2. Abre el DMG y arrastra **Enki.app** a **Aplicaciones**.
3. Abre Enki desde Aplicaciones (la primera vez macOS puede pedir confirmación por ser una app descargada).

> Si ves una advertencia de seguridad, ve a **Ajustes del Sistema → Privacidad y seguridad** y permite abrir Enki.

### Opción B: Homebrew (Cask)

Si publicas el cask en un tap, el comando típico sería:

```bash
brew tap TU_USUARIO/tap   # si usas un tap propio
brew install --cask enki
```

Ejemplo de fórmula/cask (referencia): crea un cask que apunte al DMG de la release `v0.0.1` en GitHub. El repositorio incluye notas para empaquetado en `scripts/` (si están disponibles).

**Comando directo (cuando el cask esté publicado):**

```bash
brew install --cask enki
```

---

## Primer arranque y permisos

Al iniciar por primera vez, Enki te pedirá los permisos de macOS necesarios (al menos):

- **Micrófono** (dictado).
- **Accesibilidad** (atajos globales ⌃fn / ⇧⌃fn).
- **Grabación de pantalla** (señalización/lápiz y localización en pantalla).

También puede solicitar **Automatización** la primera vez que controle otras apps.

La app guarda datos en: `~/Library/Application Support/Enki/` (config, logs, modelos, sesión, etc.).

---

## Uso rápido

| Acción | Cómo |
|--------|------|
| Hablar con Enki | Pulsa **⌃fn**, habla, vuelve a pulsar **⌃fn** para enviar (o espera silencio según ajustes). |
| Escribir | Pulsa **⇧⌃fn** o haz clic en la onda. |
| Buscar apps/archivos | Abre modo texto/búsqueda y escribe. |
| Ajustes | Engranaje en la píldora o menú de barra. |

Comandos locales útiles (voz o texto): “abre Safari”, “abre el navegador y busca recetas”, “muéstrame el botón Guardar”, “abre ajustes del sistema”, “modo texto”.

---

## Desarrollo (compilar desde fuente)

```bash
git clone <tu-repo>
cd Enki
./enki.sh
```

El script compila con `swiftc`, genera `bin/Enki.app`, copia recursos y abre la app. Requiere Xcode Command Line Tools.

---

## Documentación

En `docs/`: producto, arquitectura, decisiones, roadmap e integración histórica con Herdr.

---

## Licencia

Por definir (añade tu licencia en `LICENSE` si aplica).