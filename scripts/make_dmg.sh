#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/bin/Enki.app"
VOL="Enki"
DMG="$ROOT/dist/Enki-0.0.1.dmg"

if [[ ! -d "$APP" ]]; then
  echo "No existe $APP. Ejecuta ./enki.sh primero." >&2
  exit 1
fi

mkdir -p "$ROOT/dist"
rm -f "$DMG"

echo "Creando DMG en $DMG..."
hdiutil create -volname "$VOL" -srcfolder "$APP" -ov -format UDZO "$DMG"
echo "Listo: $DMG"
