# Roadmap

Orden pensado para que cada paso deje la app usable. No es una lista de deseos: los tres primeros son lo que separa «proyecto» de «producto».

## 1. Ajustes dentro de la píldora (bloqueante)

Hoy la única UI de ajustes era el mod retirado; sin él, `config.json` se edita a mano. Portar las cinco secciones a la propia píldora:

- [ ] Expansión de la cápsula (322×62 → panel) con transición corta, cierre con Esc y clic fuera.
- [ ] Entrada **Ajustes…** en el menú de la barra que abre/cierra la misma superficie.
- [ ] Altura máxima y scroll si no cabe; foco de teclado y Tab entre controles.
- [ ] Colores con campo hex y muestras; validación antes de guardar.
- [ ] Píldora: tamaño, transparencia, opacidad, desenfoque y posición, con vista previa real (reutilizar `PillController.preview`).
- [ ] Sesión: días de retención y botón de renovar (`brain.rotateSession`).
- [ ] Voz: idioma, lista agrupada por género desde `Voices`, ritmo, botón de prueba («Hola, soy …»).
- [ ] Aplicar / Revertir; nada se escribe hasta aplicar.
- [ ] Abrir desde el menú de la barra y con `⌘,`.

Decisión pendiente: ventana normal vs panel flotante; ¿la app deja de ser `.accessory`?

## 2. Desacoplar Herdr del todo

- [ ] Sacar `hc` de `Destination.agents()` detrás de un adaptador opcional (`AgentBridge`): si no existe, el destino no aparece y no hay errores en el log.
- [ ] Sustituir `pkill -USR1` como forma de invocar por algo propio: URL scheme `invocacion://toggle` o CLI.
- [ ] Decidir si `state.json` y `command.txt` siguen siendo API pública o se vuelven internos.

## 3. Arranque y presencia

- [ ] Login item (SMAppService) y arranque sin ventana.
- [ ] Instancia única (si ya corre, la segunda invoca en vez de duplicar).
- [ ] Icono propio en la barra (ahora `◇`/`◉` son glifos) y en el bundle.
- [ ] Atajo configurable, con detección de conflicto.

## 4. Empaquetado

- [ ] Icono `.icns`, versión y «Acerca de».
- [ ] Firma estable (Developer ID) y notarización; sin ella, el permiso de pantalla se rompe al recompilar.
- [ ] DMG o ZIP con instrucciones; actualizaciones (Sparkle o comprobación manual).
- [ ] `Info.plist` con las descripciones de permisos revisadas.

## 5. Modelo y transcripción

- [ ] Detectar el modelo al arrancar y ofrecer descarga con progreso y checksum.
- [ ] Elegir tamaño (small / large-v3-turbo) desde ajustes; medir latencia.
- [ ] Fallback si falta `sox` (usar el WAV nativo, ya funciona).
- [ ] Wake word o push-to-talk alternativo, si el producto lo pide.

## 6. Cerebro y proveedores

- [ ] Abstraer `Brain` (protocolo): OpenCode hoy; API directa o modelo local mañana.
- [ ] Streaming de texto a la píldora (mostrar la frase que se está diciendo).
- [ ] Cancelación inmediata de la petición y de `say` (ya existe; revisar fugas).
- [ ] Historial de turnos consultable, sin convertirlo en un chat.

## 7. Calidad

- [ ] Tests de `Config` (migraciones), `StreamParser` (frases), `Voices.parse` (locale) y `VoiceEnvelope`.
- [ ] `swift test` o un runner mínimo; hoy no hay ninguno.
- [ ] Log rotativo y un botón «abrir log» en ajustes.
- [ ] Reproducir el bug del permiso de pantalla en una instalación limpia.

## 8. Extras (solo si el producto los pide)

- [ ] Traducción simultánea (hablar en un idioma y responder en otro).
- [ ] Resumen al final del turno.
- [ ] Más destinos (portapapeles, notas, correo).
- [ ] Linux: la lógica de audio/whisper es portable; AppKit, `say` y Vision no. Sería otro frontend, no un port directo.

## Lo que no se hará

- Volver a poner la UI de ajustes en Herdr.
- Convertir la app en un chat con ventana permanente.
- Telemetría o envío de audio a la nube sin pedirlo explícitamente.
