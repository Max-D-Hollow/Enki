# Enki — desarrollado por Maxasum.D.Hollow
cask "enki" do
  version "0.0.1"
  sha256 "ff82402fc14dfd2697164d5793be938b561ee7df1fa960599b2b7d8d42107946"

  url "https://github.com/Max-D-Hollow/homebrew-enki/releases/download/v#{version}/Enki.dmg"
  name "Enki"
  desc "Asistente de voz y búsqueda para macOS con integración OpenCode (Maxasum.D.Hollow)"
  homepage "https://github.com/Max-D-Hollow/Enki"

  app "Enki.app"

  zap trash: [
    "~/Library/Application Support/Enki",
    "~/Library/Preferences/dev.maxasum.invocacion.plist",
  ]
end