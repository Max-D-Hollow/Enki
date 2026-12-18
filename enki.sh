#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="$ROOT/bin/Enki.app"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -swift-version 5 \
  -o "$APP/Contents/MacOS/enki" \
  "$ROOT"/src/*.swift \
  -framework AppKit -framework AVFoundation -framework CoreGraphics -framework ApplicationServices \
  -framework SwiftUI -framework Quartz

cp "$ROOT/src/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/assets/avatar.png" "$APP/Contents/Resources/avatar.png"
if [ -f "$ROOT/assets/AppIcon.icns" ]; then
  cp "$ROOT/assets/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

# Los AppleDouble (._*) que crea el volumen al copiar recursos invalidan la
# firma («resource fork, Finder information, or similar detritus not allowed»)
# y macOS acaba mostrando «Enki está dañada y no se puede abrir».
find "$APP" \( -name '._*' -o -name '.DS_Store' \) -delete
xattr -cr "$APP"

# Firma ad-hoc con requisito por identificador: si el requisito fuese el cdhash
# (lo que hace `codesign -s -` por defecto), macOS invalidaría el permiso de
# Grabación de pantalla en cada recompilación y lo volvería a pedir en bucle.
codesign --force --sign - \
  --identifier dev.maxasum.invocacion \
  --requirements '=designated => identifier "dev.maxasum.invocacion"' \
  "$APP"
# En volúmenes sin xattrs nativos, firmar recrea los AppleDouble; fuera.
find "$APP" \( -name '._*' -o -name '.DS_Store' \) -delete
codesign --verify --deep --strict "$APP"

# Compilar no reinicia nada: si ya corre, se cierra para abrir el binario nuevo.
# El patrón no depende de la ruta: sobrevive a mover el proyecto de carpeta.
if [[ "${1:-}" == "--build-only" ]]; then
  echo "built $APP"
  exit 0
fi
pkill -f '/Enki.app/Contents/MacOS/enki' 2>/dev/null || true
sleep 0.4
# Lanzada desde una terminal de OpenCode heredaría su sesión y creería estar anidada.
env -u OPENCODE -u OPENCODE_SESSION_ID -u OPENCODE_TERMINAL -u AI_AGENT open "$APP"
echo "built & opened $APP"
