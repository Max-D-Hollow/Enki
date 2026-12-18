# Enki — desarrollado por Maxasum.D.Hollow
cask "enki" do
  version "0.0.1"
  sha256 "45ecca240ccb774d2f5738f9dfb406b8f972ec06393a3e109eb7513c1991aac3"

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