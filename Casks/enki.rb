# Enki — desarrollado por Maxasum.D.Hollow
cask "enki" do
  version "0.0.1"
  sha256 "REPLACE_WITH_SHA256_OF_Enki-0.0.1.dmg"

  url "https://github.com/OWNER/REPO/releases/download/v#{version}/Enki-#{version}.dmg"
  name "Enki"
  desc "Asistente de voz y búsqueda para macOS con integración OpenCode (Maxasum.D.Hollow)"
  homepage "https://github.com/OWNER/REPO"

  app "Enki.app"

  zap trash: [
    "~/Library/Application Support/Enki",
    "~/Library/Preferences/dev.maxasum.invocacion.plist",
  ]
end