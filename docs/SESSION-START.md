# Empezar una sesión nueva

Pega esto como primer mensaje (o léelo antes de tocar nada). Está escrito para que un agente sin contexto entienda el proyecto en un minuto.

---

Estamos en `/Volumes/VM/invocation`, el proyecto independiente de **Invocación**: una app nativa de macOS (Swift + AppKit) que se invoca con `⌃fn`, escucha, transcribe con whisper en local, piensa con OpenCode y responde con la voz del sistema. La interfaz es una píldora flotante de 322×62 que aparece donde está el cursor y desaparece al terminar.

Antes vivía dentro de Herdr, con dos mods que hacían de lanzador y de panel de ajustes. **Ya se retiraron**: la app es independiente y Herdr no la contiene. Los mods antiguos están en `reference/herdr-mods/` solo como referencia. La app conserva una API local (`state.json`, `SIGUSR1`, `SIGUSR2`, `command.txt`) y usa `hc` únicamente para el destino «agentes».

Lee, en este orden: `README.md`, `docs/PRODUCT.md`, `docs/ARCHITECTURE.md`, `docs/DESIGN.md`, `docs/DECISIONS.md`, `docs/ROADMAP.md`. El HTML de `design/preview.html` enseña la interfaz sin compilar.

**La prioridad es el punto 1 del roadmap:** llevar los ajustes dentro de la app. Hoy solo se pueden editar a mano en `~/Library/Application Support/Invocacion/data/config.json`, porque el panel era el mod retirado. El resto (lápiz, destinos, voz, sesión) funciona.

Reglas del proyecto: cambios pequeños y verificados; compilar con `./build.sh` antes de dar algo por hecho; nada de dependencias nuevas si el sistema ya lo resuelve; la estética manda (negro cálido, hueso, rojo usuario / verde agente, una sola superficie). No tocar Herdr.

Antes de empezar, confirma conmigo estas decisiones:

1. ¿Los ajustes van en una ventana normal, en un panel flotante o en una pestaña de la propia píldora?
2. ¿La app sigue siendo solo de barra de menús (`.accessory`) o quieres icono en el Dock?
3. ¿Mantenemos `hc` como destino opcional o lo quitamos del todo?
4. ¿El siguiente hito es solo la UI de ajustes o también empaquetado (icono, firma, login item)?

---

## Contexto técnico mínimo

- Compilar: `./build.sh` → `bin/Invocacion.app`. Ejecutar: `open bin/Invocacion.app`.
- Datos: `~/Library/Application Support/Invocacion/` (`config.json`, `state.json`, `voices.json`, `logs/`, `models/`).
- Dependencias: `whisper-cli`, `sox`, `opencode`, `say`; `hc` solo para agentes.
- Permisos: micrófono, Accesibilidad, Grabación de pantalla.
- Firma ad-hoc con requisito por identificador: no cambiarla o el permiso de pantalla se rompe en cada build.
- El repo privado del proyecto está en GitHub (`Max-D-Hollow/invocacion`).
