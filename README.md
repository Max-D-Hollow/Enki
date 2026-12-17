# Enki

<p align="center">
  <img src="assets/avatar.png" alt="Enki" width="128" />
</p>

<h3 align="center">Enki</h3>
<p align="center">Asistente de voz y escritorio para macOS, con integración a OpenCode.</p>

<p align="center"><strong>Desarrollado por Maxasum.D.Hollow</strong></p>

Enki es una app nativa de macOS para hablar con tus agentes de IA desde cualquier lugar del escritorio. Pulsa **⌃fn**, habla, y recibe la respuesta en voz. Pulsa **⇧⌃fn** para abrir la misma píldora en modo texto. Voz, texto, búsqueda local y ajustes conviven en una sola superficie flotante, sin cambiar de ventana.

> Proyecto independiente. Pensado para usarse con [OpenCode](https://opencode.ai) como motor principal.

---

## Demo

[![Ver demo de Enki](docs/images/demo-poster.png)](docs/demo.mp4)


[
https://github.com/user-attachments/assets/5799eec1-6739-4dd6-a132-bb8ef75444a4](https://private-user-images.githubusercontent.com/245578872/745834970-5799eec1-6739-4dd6-a132-bb8ef75444a4.mp4?jwt=eyJ0eXAiOiJKV1QiLCJhbGciOiJIUzI1NiJ9.eyJpc3MiOiJnaXRodWIuY29tIiwiYXVkIjoicmF3LmdpdGh1YnVzZXJjb250ZW50LmNvbSIsImtleSI6ImtleTUiLCJleHAiOjE3OTc0NzQyMjcsIm5iZiI6MTc5NzQ3MzkyNywicGF0aCI6Ii8yNDU1Nzg4NzIvNzQ1ODM0OTcwLTU3OTllZWMxLTY3MzktNGRkNi1hMTMyLWJiOGVmNzU0NDRhNC5tcDQ_WC1BbXotQWxnb3JpdGhtPUFXUzQtSE1BQy1TSEEyNTYmWC1BbXotQ3JlZGVudGlhbD1BS0lBVkNPRFlMU0E1M1BRSzRaQSUyRjIwMjYxMjE3JTJGdXMtZWFzdC0xJTJGczMlMkZhd3M0X3JlcXVlc3QmWC1BbXotRGF0ZT0yMDI2MTIxN1QwMjE4NDdaJlgtQW16LUV4cGlyZXM9MzAwJlgtQW16LVNpZ25hdHVyZT0wNzQ0MTdiZjYwMzJhY2I1NWViNjk3OWRmOWYwOTNmMzE5MzA1ZGFkZmYxYTNkZDUxYmNmZGRiZGZmN2ZiYmY3JlgtQW16LVNpZ25lZEhlYWRlcnM9aG9zdCZyZXNwb25zZS1jb250ZW50LXR5cGU9dmlkZW8lMkZtcDQifQ.F3cZHeANg8_WaZQLDWsb7hNgO6SL2rj0GCwsyYtGvn0)


---

## Qué hace Enki

- **Habla con tus agentes**: dictado con Whisper local, respuesta por voz (`say`) y streaming de texto en pantalla.
- **Una sola píldora**: modo voz (onda animada), modo texto/búsqueda, panel de respuesta y ajustes. Un clic en la onda pasa de voz a texto.
- **Búsqueda en el Mac**: encuentra apps y archivos con rapidez (Spotlight y atajos locales).
- **Atajos locales** sin pasar por el modelo: “abre Safari”, “abre el navegador y busca…”, “muéstrame… / señala…”, “abre ajustes del sistema”, etc.
- **Control en pantalla**: lápiz para marcar zonas y señalización guiada.
- **Sesión con OpenCode**: elige agente y sesión (continuar una existente o crear una nueva), con autonomía configurable (completa/parcial/mínima).
- **Privacidad práctica**: capturas solo bajo demanda y sin retención más allá del turno.

---

## Interfaz

### Modo voz — tu voz (onda roja)

Se activa con **⌃fn**. La onda responde al micrófono; el lápiz abre el lienzo de señalización y el cuadrado detiene el turno.

![Modo voz con onda roja](docs/images/voice.png)

### Modo voz — respuesta del agente (onda verde)

Mientras el agente responde, la onda se tiñe con el color del agente. Ambos colores se configuran en Ajustes.

![Modo voz con onda verde](docs/images/voice-green.png)

### Modo texto

Se activa con **⇧⌃fn** o haciendo clic en la onda. La misma píldora se convierte en campo de texto.

![Modo texto](docs/images/text.png)

### Buscador de apps y archivos

Escribe para buscar aplicaciones y archivos del Mac, con vista previa y resultados inmediatos.

![Buscador de apps y archivos](docs/images/search.png)

### Ajustes

Apariencia (cristal, opacidad, desenfoque, posición, colores, avatar), voz (idioma, voz del sistema, velocidad), sesión, permisos y autonomía.

![Ajustes de Enki](docs/images/settings.png)

---

## Requisitos

- macOS 13 o superior (Apple Silicon).
- [OpenCode](https://opencode.ai)
- `whisper-cli` (whisper.cpp) para dictado local.
- `sox` para remuestreo de audio (recomendado).
- Modelo Whisper `ggml-small-q5_1.bin` (~190 MB).

No hace falta prepararlos a mano: el **asistente de primer arranque** los detecta y, si existe Homebrew, instala lo que falte y descarga el modelo automáticamente.

---

## Instalación

### Opción A — Homebrew (recomendado)

```bash
brew tap max-d-hollow/enki
brew trust --tap max-d-hollow/enki
brew install --cask enki
```

> Homebrew 7 exige confiar explícitamente en los taps de terceros antes de cargar su cask (`brew trust --tap …`).

Luego abre **Enki** desde Aplicaciones o Spotlight. El tap público está en [Max-D-Hollow/homebrew-enki](https://github.com/Max-D-Hollow/homebrew-enki).

### Opción B — DMG

1. Descarga **[Enki.dmg](https://github.com/Max-D-Hollow/Enki/releases/download/v0.0.1/Enki.dmg)** de la release **v0.0.1**.
2. Ábrelo y arrastra **Enki.app** a **Aplicaciones**.
3. Abre Enki desde **Aplicaciones**.

La build se distribuye con **firma ad-hoc** (sin Apple Developer ID). La primera vez macOS puede mostrar un aviso de seguridad:

- **Ajustes del Sistema → Privacidad y seguridad → Abrir igualmente**, o
- en Terminal: `xattr -dr com.apple.quarantine /Applications/Enki.app`

**Desarrollado por Maxasum.D.Hollow.**

---

## Primer arranque

Al abrir Enki por primera vez se muestra el asistente de configuración:

1. **Dependencias**: comprueba Homebrew, OpenCode, `whisper-cli`, `sox` y el modelo Whisper. Con un clic instala con Homebrew lo que falte y descarga el modelo mostrando el progreso. Si no hay Homebrew, copia el comando oficial al portapapeles y abre Terminal.
2. **Permisos de macOS**: micrófono, accesibilidad, grabación de pantalla, acceso total al disco y automatización, con estado en vivo y accesos directos a Ajustes del Sistema.
3. **Agente y sesión de OpenCode**: lista los agentes existentes, permite crear uno dedicado (`~/.config/opencode/agents/<nombre>.md`) y elegir entre continuar una sesión existente o crear una nueva con su nombre.
4. **Preferencias iniciales**: idioma de respuesta y autonomía.
5. **Resumen** y «Empezar a usar Enki».

Todo se guarda en `~/Library/Application Support/Enki/` (`data/config.json`, `logs/enki.log`, etc.).

---

## Uso rápido

| Acción | Cómo |
|--------|------|
| Hablar con Enki | Pulsa **⌃fn**, habla, pulsa **⌃fn** de nuevo para enviar (o espera silencio según ajustes). |
| Escribir | Pulsa **⇧⌃fn** o haz clic en la onda. |
| Buscar apps/archivos | Abre modo texto/búsqueda y escribe. |
| Señalar / dibujar | Botón de lápiz en la píldora o menú de barra. |
| Ajustes | Engranaje en la píldora o menú de barra. |

Ejemplos de comandos locales: “abre Safari”, “abre el navegador y busca recetas”, “muéstrame el botón Guardar”, “abre ajustes del sistema”, “modo texto”.

---

## Desarrollo (compilar desde fuente)

```bash
git clone https://github.com/Max-D-Hollow/Enki.git
cd Enki
./enki.sh                 # compila, firma ad-hoc y abre la app
./enki.sh --build-only    # solo compila y firma
```

El script compila con `swiftc`, genera `bin/Enki.app`, copia recursos e icono y firma. Requiere Xcode Command Line Tools.

Para generar el DMG de release:

```bash
./scripts/make_dmg.sh     # crea dist/Enki.dmg con Enki.app + enlace a Aplicaciones
```

---

## Documentación

En `docs/`: producto, arquitectura, decisiones, roadmap e integración histórica. La demo en vídeo está en `docs/demo.mp4` y las imágenes en `docs/images/`.

---

## Autor

**Maxasum.D.Hollow**

Copyright © Maxasum.D.Hollow. Todos los derechos reservados.
