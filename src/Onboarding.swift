import AppKit
import AVFoundation
import ApplicationServices
import SwiftUI

// MARK: - Modelo

struct DepStatus: Equatable {
    var hasBrew = false
    var hasOpenCode = false
    var hasWhisper = false
    var hasSox = false
    var hasModel = false

    /// Lo imprescindible para hablar con Enki.
    var ready: Bool { hasOpenCode && hasWhisper && hasModel }
    var allReady: Bool { ready && hasSox }
}

struct OCAgentItem: Identifiable, Equatable {
    let id: String
    let name: String
    let mode: String
    let detail: String
}

struct OCSessionItem: Identifiable, Equatable {
    let id: String
    let title: String
    let directory: String
}

struct PermStatus: Equatable {
    var mic = false
    var access = false
    var screen = false
    var disk = false
}

final class OnboardingModel: ObservableObject {
    @Published var step = 0

    // Dependencias
    @Published var depStatus = DepStatus()
    @Published var checking = false
    @Published var installing = false
    @Published var installStatus = ""
    @Published var installProgress: Double?
    @Published var needsBrew = false
    @Published var allowSkipDeps = false

    // Permisos
    @Published var perms = PermStatus()

    // Agente y sesión
    @Published var agentID = ""
    @Published var agents: [OCAgentItem] = []
    @Published var agentsLoading = false
    @Published var agentMessage = ""
    @Published var newAgentName = "enki"
    @Published var sessions: [OCSessionItem] = []
    @Published var sessionsLoading = false
    @Published var sessionChoice = "__new__"
    @Published var sessionName = "ENKI"

    // Preferencias
    @Published var autonomy = "full"
    @Published var language = "es"

    private var pollTimer: Timer?

    deinit { pollTimer?.invalidate() }

    // MARK: Dependencias

    static func modelURL(_ paths: Paths) -> URL {
        paths.root.appendingPathComponent("models/ggml-small-q5_1.bin")
    }

    static func fileSize(_ url: URL) -> Int64 {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attrs?[.size] as? NSNumber)?.int64Value ?? 0
    }

    static func detectDeps(_ paths: Paths) -> DepStatus {
        let brew = Tools.find("brew", fallbacks: ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"])
        let oc = Tools.find("opencode", fallbacks: ["/opt/homebrew/bin/opencode", "/Users/maxasum/.local/bin/opencode"])
        let wh = Tools.find("whisper-cli", fallbacks: ["/Users/maxasum/.local/bin/whisper-cli", "/opt/homebrew/bin/whisper-cli"])
        let sx = Tools.find("sox", fallbacks: ["/opt/homebrew/bin/sox"])
        let size = fileSize(modelURL(paths))
        return DepStatus(hasBrew: brew != nil, hasOpenCode: oc != nil, hasWhisper: wh != nil,
                         hasSox: sx != nil, hasModel: size > 1_000_000)
    }

    func refreshDeps(paths: Paths) {
        checking = true
        DispatchQueue.global(qos: .userInitiated).async {
            let s = Self.detectDeps(paths)
            DispatchQueue.main.async {
                self.depStatus = s
                self.needsBrew = !s.hasBrew && !s.allReady
                self.checking = false
            }
        }
    }

    private static func cleanEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        for k in ["OPENCODE", "OPENCODE_SESSION_ID", "OPENCODE_TERMINAL", "AI_AGENT"] {
            env.removeValue(forKey: k)
        }
        env["PATH"] = "/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
            + (env["PATH"].map { ":" + $0 } ?? "")
        return env
    }

    private static func runShell(_ command: String, extraEnv: [String: String] = [:],
                                 onLine: ((String) -> Void)? = nil) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-lc", command]
        var env = cleanEnvironment()
        for (k, v) in extraEnv { env[k] = v }
        p.environment = env
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        let lock = NSLock()
        var buffer = Data()
        pipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            guard !d.isEmpty else { return }
            lock.lock()
            buffer.append(d)
            let data = buffer
            lock.unlock()
            guard let text = String(data: data, encoding: .utf8) else { return }
            let lines = text.split(whereSeparator: { $0 == "\n" || $0 == "\r" })
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            if let last = lines.last { onLine?(last) }
        }
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        pipe.fileHandleForReading.readabilityHandler = nil
        return p.terminationStatus
    }

    private static func runCapture(_ executable: String, _ args: [String],
                                   cwd: String? = nil) -> (Int32, Data) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: executable)
        p.arguments = args
        p.environment = cleanEnvironment()
        if let cwd { p.currentDirectoryURL = URL(fileURLWithPath: cwd) }
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return (-1, Data()) }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, data)
    }

    func installMissing(paths: Paths) {
        guard !installing else { return }
        installing = true
        installProgress = nil
        installStatus = "Preparando instalación…"
        DispatchQueue.global(qos: .userInitiated).async {
            guard let brew = Tools.find("brew", fallbacks: ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"]) else {
                DispatchQueue.main.async {
                    self.installing = false
                    self.needsBrew = true
                    self.installStatus = "Homebrew no está instalado. Copia el comando y ejecútalo en Terminal; después vuelve y pulsa «Comprobar de nuevo»."
                }
                return
            }

            var formulas: [String] = []
            if Tools.find("opencode", fallbacks: ["/opt/homebrew/bin/opencode", "/Users/maxasum/.local/bin/opencode"]) == nil {
                formulas.append("opencode")
            }
            if Tools.find("whisper-cli", fallbacks: ["/Users/maxasum/.local/bin/whisper-cli", "/opt/homebrew/bin/whisper-cli"]) == nil {
                formulas.append("whisper-cpp")
            }
            if Tools.find("sox", fallbacks: ["/opt/homebrew/bin/sox"]) == nil {
                formulas.append("sox")
            }

            if !formulas.isEmpty {
                DispatchQueue.main.async {
                    self.installStatus = "Instalando con Homebrew: \(formulas.joined(separator: ", "))…"
                    self.installProgress = nil
                }
                let status = Self.runShell("\(brew) install \(formulas.joined(separator: " "))",
                                           extraEnv: ["HOMEBREW_NO_AUTO_UPDATE": "1",
                                                      "HOMEBREW_NO_INSTALL_CLEANUP": "1"],
                                           onLine: { line in
                    DispatchQueue.main.async { self.installStatus = line }
                })
                if status != 0 {
                    DispatchQueue.main.async { self.installStatus = "Homebrew devolvió un error. Revisa el detalle o inténtalo de nuevo." }
                }
            }

            let model = Self.modelURL(paths)
            if Self.fileSize(model) <= 1_000_000 {
                DispatchQueue.main.async {
                    self.installStatus = "Descargando modelo Whisper (≈190 MB)…"
                    self.installProgress = 0
                }
                let ok = Self.downloadModel(to: model) { p in
                    DispatchQueue.main.async {
                        self.installProgress = p
                        self.installStatus = "Descargando modelo Whisper… \(Int(p * 100)) %"
                    }
                }
                if !ok {
                    DispatchQueue.main.async {
                        self.installing = false
                        self.installProgress = nil
                        self.installStatus = "No se pudo descargar el modelo Whisper. Revisa la conexión e inténtalo de nuevo."
                        self.refreshDeps(paths: paths)
                    }
                    return
                }
            }

            let s = Self.detectDeps(paths)
            DispatchQueue.main.async {
                self.depStatus = s
                self.installing = false
                self.installProgress = nil
                self.needsBrew = false
                if s.allReady {
                    self.installStatus = "Todo instalado y listo."
                } else if s.ready {
                    self.installStatus = "Dependencias principales listas (sox opcional no disponible)."
                } else {
                    self.installStatus = "Faltan dependencias. Revisa el detalle o inténtalo de nuevo."
                }
            }
        }
    }

    private static let modelDownloadURL =
        URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small-q5_1.bin")!
    private static let modelExpectedBytes: Double = 190_085_487

    private static func downloadModel(to dest: URL, onProgress: @escaping (Double) -> Void) -> Bool {
        let fm = FileManager.default
        try? fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        let tmp = dest.appendingPathExtension("download")
        try? fm.removeItem(at: tmp)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
        p.arguments = ["-L", "--fail", "--retry", "2", "-o", tmp.path, modelDownloadURL.absoluteString]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return false }
        while p.isRunning {
            let sz = Double(fileSize(tmp))
            onProgress(min(0.99, sz / modelExpectedBytes))
            Thread.sleep(forTimeInterval: 0.4)
        }
        p.waitUntilExit()
        guard p.terminationStatus == 0, fileSize(tmp) > 1_000_000 else {
            try? fm.removeItem(at: tmp)
            return false
        }
        do {
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            try fm.moveItem(at: tmp, to: dest)
            return true
        } catch {
            try? fm.removeItem(at: tmp)
            return false
        }
    }

    func openBrewTerminal() {
        let cmd = "/bin/bash -c \"$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\""
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(cmd, forType: .string)
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app"))
        installStatus = "Comando de Homebrew copiado al portapapeles. Pégalo en Terminal, instálalo y vuelve a pulsar «Comprobar de nuevo»."
    }

    // MARK: Permisos

    func refreshPermissions() {
        let mic = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        let access = AXIsProcessTrusted()
        let screen = CGPreflightScreenCaptureAccess()
        let probe = NSHomeDirectory() + "/Library/Safari"
        let disk = (try? FileManager.default.contentsOfDirectory(atPath: probe)) != nil
        DispatchQueue.main.async {
            let p = PermStatus(mic: mic, access: access, screen: screen, disk: disk)
            if p != self.perms { self.perms = p }
        }
    }

    func requestMicrophone() {
        AVCaptureDevice.requestAccess(for: .audio) { _ in self.refreshPermissions() }
    }

    func requestAccessibility() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    func requestScreen() {
        _ = CGRequestScreenCaptureAccess()
    }

    func beginPermissionPolling() {
        refreshPermissions()
        guard pollTimer == nil else { return }
        let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.refreshPermissions()
        }
        RunLoop.main.add(t, forMode: .common)
        pollTimer = t
    }

    func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    // MARK: Agente y sesión

    func loadAgentsAndSessions() {
        agentsLoading = true
        sessionsLoading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let (agents, sessions) = Self.fetchAgentsAndSessions()
            DispatchQueue.main.async {
                self.agents = agents
                self.sessions = sessions
                self.agentsLoading = false
                self.sessionsLoading = false
                if self.sessionChoice != "__new__",
                   !sessions.contains(where: { $0.id == self.sessionChoice }) {
                    self.sessionChoice = "__new__"
                }
            }
        }
    }

    private static func fetchAgentsAndSessions() -> ([OCAgentItem], [OCSessionItem]) {
        var agents: [OCAgentItem] = []
        var sessions: [OCSessionItem] = []
        let opencode = Tools.find("opencode", fallbacks: ["/opt/homebrew/bin/opencode", "/Users/maxasum/.local/bin/opencode"])

        if let opencode {
            let (code, data) = runCapture(opencode, ["api", "GET", "/api/agent"])
            if code == 0,
               let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
               let arr = obj["data"] as? [[String: Any]] {
                var seen = Set<String>()
                for o in arr {
                    guard let id = o["id"] as? String, !id.isEmpty else { continue }
                    if (o["hidden"] as? Bool) == true { continue }
                    let mode = (o["mode"] as? String) ?? "primary"
                    if mode != "primary" && mode != "all" { continue }
                    if !seen.insert(id).inserted { continue }
                    let name = (o["name"] as? String) ?? id
                    let detail = (o["description"] as? String) ?? ""
                    agents.append(OCAgentItem(id: id, name: name, mode: mode, detail: detail))
                }
            }

            let (sc, sdata) = runCapture(opencode, ["session", "list", "--format", "json"],
                                         cwd: NSHomeDirectory())
            if sc == 0,
               let arr = (try? JSONSerialization.jsonObject(with: sdata)) as? [[String: Any]] {
                var seen = Set<String>()
                for o in arr {
                    guard let id = o["id"] as? String, id.hasPrefix("ses_"), seen.insert(id).inserted else { continue }
                    let rawTitle = (o["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let dir = (o["directory"] as? String) ?? ""
                    sessions.append(OCSessionItem(id: id,
                                                  title: rawTitle.isEmpty ? "Sin título" : rawTitle,
                                                  directory: dir))
                    if sessions.count >= 30 { break }
                }
            }
        }

        // Agentes definidos como archivos Markdown: incluirlos aunque la API
        // tarde un instante en recargar la configuración.
        let agentsDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/opencode/agents")
        if let files = try? FileManager.default.contentsOfDirectory(at: agentsDir, includingPropertiesForKeys: nil) {
            for f in files where f.pathExtension == "md" {
                let id = f.deletingPathExtension().lastPathComponent
                if !agents.contains(where: { $0.id == id }) {
                    agents.append(OCAgentItem(id: id, name: id, mode: "primary",
                                              detail: "Agente local de OpenCode"))
                }
            }
        }

        if agents.isEmpty {
            agents = [
                OCAgentItem(id: "build", name: "Build", mode: "primary",
                            detail: "Agente predeterminado de OpenCode"),
                OCAgentItem(id: "plan", name: "Plan", mode: "primary",
                            detail: "Planificación sin editar archivos"),
            ]
        }
        return (agents, sessions)
    }

    func selectSession(_ id: String) {
        sessionChoice = id
        if id == "__new__" {
            if sessionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { sessionName = "ENKI" }
        } else if let s = sessions.first(where: { $0.id == id }) {
            sessionName = s.title
        }
    }

    func createAgent() {
        let slug = newAgentName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !slug.isEmpty,
              slug.range(of: "^[a-z0-9][a-z0-9_-]*$", options: .regularExpression) != nil else {
            agentMessage = "Nombre no válido: usa minúsculas, números, - o _ (por ejemplo, enki)."
            return
        }
        if agents.contains(where: { $0.id == slug }) {
            agentID = slug
            agentMessage = "El agente «\(slug)» ya existe; queda seleccionado."
            return
        }
        let fm = FileManager.default
        let dir = fm.homeDirectoryForCurrentUser.appendingPathComponent(".config/opencode/agents")
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent("\(slug).md")
            if !fm.fileExists(atPath: url.path) {
                let content = """
                ---
                description: "Asistente de voz y escritura de Enki"
                mode: primary
                ---
                """
                try content.write(to: url, atomically: true, encoding: .utf8)
            }
            agentID = slug
            if !agents.contains(where: { $0.id == slug }) {
                agents.append(OCAgentItem(id: slug, name: slug, mode: "primary",
                                          detail: "Agente dedicado de Enki"))
            }
            agentMessage = "Agente «\(slug)» listo en ~/.config/opencode/agents/\(slug).md"
        } catch {
            agentMessage = "No he podido crear el agente: \(error.localizedDescription)"
        }
    }
}

// MARK: - Vista

struct OnboardingView: View {
    @ObservedObject var model: OnboardingModel
    var paths: Paths
    var onFinish: () -> Void

    private let accent = Color(red: 0.21, green: 0.88, blue: 0.48)

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.08, green: 0.08, blue: 0.10),
                                    Color(red: 0.12, green: 0.12, blue: 0.14)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                header
                Divider().overlay(Color.white.opacity(0.15))
                ScrollView {
                    stepContent
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 4)
                }
                Divider().overlay(Color.white.opacity(0.15))
                footer
            }
            .padding(26)
            .frame(width: 700, height: 600)
        }
        .onAppear {
            if model.step == 1 { model.beginPermissionPolling() }
            if model.step == 2 { model.loadAgentsAndSessions() }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSImage(contentsOf: Bundle.main.bundleURL
                .appendingPathComponent("Contents/Resources/avatar.png")) ?? NSImage())
                .resizable()
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text("Bienvenido a Enki")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Configuración inicial · paso \(model.step + 1) de 5")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch model.step {
        case 0: depsStep
        case 1: permsStep
        case 2: agentStep
        case 3: prefsStep
        default: doneStep
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if model.step > 0 && !model.installing {
                Button("Atrás") { go(model.step - 1) }
                    .buttonStyle(.bordered)
            }
            Spacer()
            switch model.step {
            case 0:
                if !model.depStatus.ready && !model.installing {
                    Button("Continuar de todos modos") {
                        model.allowSkipDeps = true
                        go(1)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                }
                Button("Continuar") { go(1) }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                    .disabled(model.installing || model.checking || (!model.depStatus.ready && !model.allowSkipDeps))
            case 1:
                Button("Continuar") { go(2) }
                    .buttonStyle(.borderedProminent).tint(accent)
            case 2:
                Button("Continuar") { go(3) }
                    .buttonStyle(.borderedProminent).tint(accent)
            case 3:
                Button("Continuar") { go(4) }
                    .buttonStyle(.borderedProminent).tint(accent)
            default:
                Button("Empezar a usar Enki") { onFinish() }
                    .buttonStyle(.borderedProminent).tint(accent)
            }
        }
    }

    private func go(_ destination: Int) {
        if destination == 1 {
            model.refreshPermissions()
            model.beginPermissionPolling()
        } else {
            model.stopPolling()
        }
        if destination == 2 { model.loadAgentsAndSessions() }
        model.step = destination
    }

    // MARK: Dependencias

    private var depsStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Dependencias")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
            Text("Enki usa estas herramientas para escuchar, entender y actuar. Pulsa «Instalar lo que falte» y se instalarán con Homebrew y se descargará el modelo de voz automáticamente.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 10) {
                depRow("Homebrew", ok: model.depStatus.hasBrew, optional: model.depStatus.hasBrew,
                       hint: "Gestor de paquetes para instalar lo que falte.")
                depRow("OpenCode (opencode)", ok: model.depStatus.hasOpenCode, optional: false,
                       hint: "Motor de agentes. Fórmula: opencode")
                depRow("whisper-cli", ok: model.depStatus.hasWhisper, optional: false,
                       hint: "Dictado local con whisper.cpp. Fórmula: whisper-cpp")
                depRow("Modelo Whisper (≈190 MB)", ok: model.depStatus.hasModel, optional: false,
                       hint: "ggml-small-q5_1.bin en ~/Library/Application Support/Enki/models/")
                depRow("sox", ok: model.depStatus.hasSox, optional: true,
                       hint: "Remuestreo de audio (recomendado). Fórmula: sox")
            }

            HStack(spacing: 10) {
                Button(model.installing ? "Instalando…" : (model.depStatus.allReady ? "Todo instalado" : "Instalar lo que falte")) {
                    model.installMissing(paths: paths)
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .disabled(model.installing || model.checking || model.depStatus.allReady || !model.depStatus.hasBrew)

                Button(model.checking ? "Comprobando…" : "Comprobar de nuevo") {
                    model.refreshDeps(paths: paths)
                }
                .buttonStyle(.bordered)
                .disabled(model.installing || model.checking)

                if model.depStatus.ready && !model.depStatus.hasSox {
                    Label("Principal listo", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green).font(.system(size: 12))
                }
            }

            if !model.depStatus.hasBrew && !model.checking {
                HStack(alignment: .center, spacing: 10) {
                    Text("Homebrew no está instalado. Copia el comando oficial y ejecútalo en Terminal; después vuelve y comprueba.")
                        .font(.system(size: 11))
                        .foregroundStyle(.yellow.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Copiar comando y abrir Terminal") { model.openBrewTerminal() }
                        .buttonStyle(.bordered)
                }
            }

            if model.installing || !model.installStatus.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    if model.installing {
                        if let p = model.installProgress {
                            ProgressView(value: p).tint(accent)
                        } else {
                            ProgressView().tint(accent)
                        }
                    }
                    Text(model.installStatus)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func depRow(_ title: String, ok: Bool, optional: Bool, hint: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: ok ? "checkmark.circle.fill" : (optional ? "minus.circle" : "xmark.circle"))
                .foregroundStyle(ok ? .green : (optional ? .yellow : .orange))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.white).font(.system(size: 13, weight: .medium))
                Text(hint).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            }
        }
    }

    // MARK: Permisos

    private var permsStep: some View {
        let granted = [model.perms.mic, model.perms.access, model.perms.screen, model.perms.disk]
            .filter { $0 }.count
        return VStack(alignment: .leading, spacing: 14) {
            Text("Permisos de macOS")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
            Text("Concede todos los permisos para que Enki funcione al 100 %: dictado, atajos, señalización y búsqueda en todo el disco. El estado se actualiza solo.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 12) {
                permRow("Micrófono", "Dictado por voz.", granted: model.perms.mic) {
                    if model.perms.mic {
                        Text("Concedido").font(.system(size: 11)).foregroundStyle(.green)
                    } else {
                        Button("Solicitar") { model.requestMicrophone() }.buttonStyle(.bordered)
                    }
                }
                permRow("Accesibilidad", "Atajos globales ⌃fn y ⇧⌃fn.", granted: model.perms.access) {
                    if model.perms.access {
                        Text("Concedido").font(.system(size: 11)).foregroundStyle(.green)
                    } else {
                        HStack(spacing: 6) {
                            Button("Solicitar") { model.requestAccessibility() }.buttonStyle(.bordered)
                            Button("Abrir") { openPrivacy("access") }.buttonStyle(.bordered)
                        }
                    }
                }
                permRow("Grabación de pantalla", "Señalar, dibujar y leer texto en pantalla.", granted: model.perms.screen) {
                    if model.perms.screen {
                        Text("Concedido").font(.system(size: 11)).foregroundStyle(.green)
                    } else {
                        HStack(spacing: 6) {
                            Button("Solicitar") { model.requestScreen() }.buttonStyle(.bordered)
                            Button("Abrir") { openPrivacy("screen") }.buttonStyle(.bordered)
                        }
                    }
                }
                permRow("Acceso total al disco", "Buscar en iCloud y en todo el Mac.", granted: model.perms.disk) {
                    if model.perms.disk {
                        Text("Concedido").font(.system(size: 11)).foregroundStyle(.green)
                    } else {
                        Button("Abrir ajustes") { openPrivacy("disk") }.buttonStyle(.bordered)
                    }
                }
                permRow("Automatización", "Controlar otras apps cuando se lo pidas.", granted: false) {
                    Button("Abrir ajustes") { openPrivacy("automation") }.buttonStyle(.bordered)
                }
            }

            HStack {
                Text("\(granted) de 4 permisos comprobables concedidos. Algunos cambios requieren reiniciar Enki.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                Spacer()
                Button("Actualizar estado") { model.refreshPermissions() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
    }

    private func permRow<Actions: View>(_ title: String, _ desc: String, granted: Bool,
                                        @ViewBuilder actions: () -> Actions) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(granted ? .green : .orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.white).font(.system(size: 13, weight: .medium))
                Text(desc).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
            actions()
        }
    }

    // MARK: Agente y sesión

    private var agentStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Agente y sesión (OpenCode)")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
            Text("Elige con qué agente de OpenCode hablará Enki y si continuará una sesión existente o empezará una nueva.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Text("Agente").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.75))
                    Picker("", selection: $model.agentID) {
                        Text("Predeterminado de OpenCode").tag("")
                        ForEach(model.agents) { a in
                            Text(a.id == a.name ? a.id : "\(a.name) (\(a.id))").tag(a.id)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: 320)
                    if model.agentsLoading { ProgressView().controlSize(.small) }
                }
                if let selected = model.agents.first(where: { $0.id == model.agentID }),
                   !selected.detail.isEmpty {
                    Text(selected.detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.5))
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    TextField("enki", text: $model.newAgentName)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 160)
                    Button("Crear agente dedicado") { model.createAgent() }
                        .buttonStyle(.bordered)
                    Text("(se guarda en ~/.config/opencode/agents/)")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.4))
                }
                if !model.agentMessage.isEmpty {
                    Text(model.agentMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Divider().overlay(Color.white.opacity(0.12))

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Text("Sesión").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.75))
                    Picker("", selection: Binding(get: { model.sessionChoice },
                                                 set: { model.selectSession($0) })) {
                        Text("Crear una sesión nueva").tag("__new__")
                        ForEach(model.sessions) { s in
                            Text("\(s.title) · \(String(s.id.prefix(14)))").tag(s.id)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: 420)
                    if model.sessionsLoading { ProgressView().controlSize(.small) }
                }
                HStack(spacing: 10) {
                    Text("Nombre").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.75))
                    TextField("ENKI", text: $model.sessionName)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 260)
                }
                if model.sessionChoice == "__new__" {
                    Text("Se creará una sesión nueva con ese nombre la primera vez que hables con Enki.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                } else {
                    Text("Enki continuará la sesión seleccionada y mantendrá su historial.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                }
                Button(model.agentsLoading || model.sessionsLoading ? "Recargando…" : "Recargar agentes y sesiones") {
                    model.loadAgentsAndSessions()
                }
                .buttonStyle(.bordered)
                .disabled(model.agentsLoading || model.sessionsLoading)
            }
        }
    }

    // MARK: Preferencias

    private var prefsStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Preferencias iniciales")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)

            VStack(alignment: .leading, spacing: 6) {
                Text("Idioma de respuesta").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.75))
                Picker("Idioma de respuesta", selection: $model.language) {
                    Text("Español").tag("es")
                    Text("Català").tag("ca")
                    Text("English").tag("en")
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 320)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Autonomía").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.75))
                Picker("Autonomía", selection: $model.autonomy) {
                    Text("Completa").tag("full")
                    Text("Parcial").tag("partial")
                    Text("Mínima").tag("minimal")
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 360)
                Text(autonomyDetail)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("Puedes cambiar esto, la voz y los colores más adelante en Ajustes.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    private var autonomyDetail: String {
        switch model.autonomy {
        case "minimal":
            return "Mínima: antes de cualquier acción propone el plan y pregunta."
        case "partial":
            return "Parcial: abre, busca, resume y navega sin preguntar; pide permiso antes de borrar, publicar, enviar o modificar repositorios."
        default:
            return "Completa: ejecuta directamente lo necesario para cumplir lo que pides; lo destructivo o irreversible se pregunta igualmente."
        }
    }

    // MARK: Fin

    private var doneStep: some View {
        let granted = [model.perms.mic, model.perms.access, model.perms.screen, model.perms.disk]
            .filter { $0 }.count
        let agentText = model.agentID.isEmpty ? "Predeterminado de OpenCode" : model.agentID
        let sessionText = model.sessionChoice == "__new__"
            ? "Nueva · \(model.sessionName)"
            : "Existente · \(model.sessionName)"
        let langText: String
        switch model.language {
        case "ca": langText = "Català"
        case "en": langText = "English"
        default: langText = "Español"
        }
        let autonomyText: String
        switch model.autonomy {
        case "minimal": autonomyText = "Mínima"
        case "partial": autonomyText = "Parcial"
        default: autonomyText = "Completa"
        }
        return VStack(alignment: .leading, spacing: 14) {
            Label("Todo listo", systemImage: "checkmark.seal.fill")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
            Text("Enki ya está configurado. Pulsa «Empezar a usar Enki» para ponerte a trabajar.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))

            VStack(alignment: .leading, spacing: 8) {
                summaryRow("Agente", agentText)
                summaryRow("Sesión", sessionText)
                summaryRow("Idioma", langText)
                summaryRow("Autonomía", autonomyText)
                summaryRow("Permisos", "\(granted) de 4 comprobables concedidos")
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 10))

            Text("Atajos: pulsa ⌃fn para hablar y ⇧⌃fn para escribir o buscar. El engranaje de la píldora abre Ajustes.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    private func summaryRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))
                .frame(width: 90, alignment: .leading)
            Text(value)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.85))
        }
    }
}

// MARK: - Ventana

final class OnboardingWindowController {
    private var window: NSPanel?
    private let model = OnboardingModel()

    func show(paths: Paths, currentConfig: Config, onComplete: @escaping (Config) -> Void) {
        model.language = currentConfig.language
        model.autonomy = currentConfig.autonomy
        model.sessionName = currentConfig.sessionName.isEmpty ? "ENKI" : currentConfig.sessionName
        model.agentID = currentConfig.agent
        model.refreshDeps(paths: paths)
        model.refreshPermissions()

        let view = OnboardingView(model: model, paths: paths, onFinish: { [weak self] in
            guard let self else { return }
            var cfg = currentConfig
            cfg.language = self.model.language
            cfg.autonomy = self.model.autonomy
            let trimmed = self.model.sessionName.trimmingCharacters(in: .whitespacesAndNewlines)
            cfg.sessionName = trimmed.isEmpty ? "ENKI" : trimmed
            cfg.agent = self.model.agentID
            cfg.onboarded = true
            self.persistSessionChoice(paths: paths)
            self.model.stopPolling()
            self.window?.close()
            self.window = nil
            onComplete(cfg)
        })

        let host = NSHostingView(rootView: view)
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 700, height: 600),
                            styleMask: [.titled, .closable],
                            backing: .buffered, defer: false)
        panel.title = "Enki · Configuración inicial"
        panel.isMovableByWindowBackground = true
        panel.isOpaque = true
        panel.backgroundColor = NSColor(calibratedRed: 0.09, green: 0.09, blue: 0.11, alpha: 1)
        panel.contentView = host
        panel.center()
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window = panel
    }

    private func persistSessionChoice(paths: Paths) {
        let fm = FileManager.default
        if model.sessionChoice == "__new__" {
            try? fm.removeItem(at: paths.voiceSessionFile)
            try? fm.removeItem(at: paths.voiceCreatedFile)
        } else if !model.sessionChoice.isEmpty {
            try? model.sessionChoice.write(to: paths.voiceSessionFile, atomically: true, encoding: .utf8)
            try? "\(Date().timeIntervalSince1970)".write(to: paths.voiceCreatedFile,
                                                         atomically: true, encoding: .utf8)
        }
    }

    func close() {
        model.stopPolling()
        window?.close()
        window = nil
    }
}
