# Empezar una sesión nueva

Pega esto como primer mensaje (o léelo antes de tocar nada). Está escrito para que un agente sin contexto entienda el proyecto en un minuto.

---

Estamos en `/Volumes/VM/Enki`, el proyecto independiente de **Enki**: una app nativa de macOS (Swift + AppKit) que se invoca con `⌃fn`, escucha, transcribe con whisper en local, piensa con OpenCode y responde con la voz del sistema. La interfaz es una píldora flotante (600×88) que aparece en la posición elegida y desaparece al terminar; un clic en la onda abre la superficie tipo Spotlight.

Antes vivía dentro de Herdr, con dos mods que hacían de lanzador y de panel de ajustes. **Ya se retiraron**: la app es independiente y Herdr no la contiene. Los mods antiguos están en `reference/herdr-mods/` solo como referencia. La app conserva una API local (`state.json`, `SIGUSR1`, `SIGUSR2`, `command.txt`) y usa `hc` únicamente para el destino «agentes».

Lee, en este orden: `README.md`, `docs/PRODUCT.md`, `docs/ARCHITECTURE.md`, `docs/DESIGN.md`, `docs/DECISIONS.md`, `docs/ROADMAP.md`. El HTML de `design/preview.html` enseña la interfaz sin compilar.

**La prioridad es el punto 1 del roadmap:** llevar los ajustes dentro de la app. Hoy solo se pueden editar a mano en `~/Library/Application Support/Enki/data/config.json`, porque el panel era el mod retirado. El resto (lápiz, destinos, voz, sesión) funciona.

Reglas del proyecto: cambios pequeños y verificados; compilar con `./enki.sh` antes de dar algo por hecho; nada de dependencias nuevas si el sistema ya lo resuelve; la estética manda (negro cálido, hueso, rojo usuario / verde agente, una sola superficie). No tocar Herdr.

Decisiones ya tomadas (no volver a preguntarlas):

1. Los ajustes viven **dentro de la píldora**, que se expande; también se abren desde **Ajustes…** en el menú de la barra.
2. La app se queda como agente de barra de menús (`.accessory`), sin Dock.
3. `hc` se mantiene como destino opcional; si no está, el destino desaparece sin errores.
4. El menú de la barra: **Invocar (⌃fn)**, **Ajustes…**, **Lápiz**, **Salir**.
5. Dirección futura: la píldora expandida puede convertirse en un campo tipo Spotlight para escribir o dictar órdenes.

Sigue abierto: tamaño máximo de la píldora expandida, scroll interno y comportamiento del teclado.

---

## Contexto técnico mínimo

- Compilar y ejecutar: `./enki.sh` → compila y abre `bin/Enki.app`.
- Datos: `~/Library/Application Support/Enki/` (`config.json`, `state.json`, `voices.json`, `logs/`, `models/`).
- Dependencias: `whisper-cli`, `sox`, `opencode`, `say`; `hc` solo para agentes.
- Permisos: micrófono, Accesibilidad, Grabación de pantalla.
- Firma ad-hoc con requisito por identificador: no cambiarla o el permiso de pantalla se rompe en cada build.
- El repo privado del proyecto está en GitHub (`Max-D-Hollow/enki`).
