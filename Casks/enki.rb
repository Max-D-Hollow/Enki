# Enki — desarrollado por Maxasum.D.Hollow
cask "enki" do
  version "0.0.1"
  sha256 "935a3e5b2633bb8c657212138bffca4c29fefdd48b56ed8be07148fc70990668"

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