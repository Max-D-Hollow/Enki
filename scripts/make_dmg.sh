#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/bin/Enki.app"
VERSION="0.0.1"
DMG="$ROOT/dist/Enki.dmg"

if [[ ! -d "$APP" ]]; then
  echo "No existe $APP. Compilando..."
  "$ROOT/enki.sh" --build-only
fi

mkdir -p "$ROOT/dist"
rm -f "$DMG"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

# Contenido tipico de instalacion: Enki.app + enlace a Aplicaciones.
ditto --norsrc --noextattr "$APP" "$STAGE/Enki.app"
chmod -R u+rwX,go+rX "$STAGE/Enki.app"
# Sin AppleDouble ni metadatos que rompan la firma dentro del volumen.
find "$STAGE/Enki.app" \( -name '._*' -o -name '.DS_Store' \) -delete
xattr -cr "$STAGE/Enki.app"
ln -s /Applications "$STAGE/Applications"

echo "Creando DMG en ${DMG}..."
hdiutil create -volname "Enki $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
echo "Listo: ${DMG}"
shasum -a 256 "$DMG"
