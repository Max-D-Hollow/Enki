import Foundation

/// Estado del turno de voz. Vive aquí porque la píldora AppKit ya no existe.
enum Phase: String {
    case idle, listening, transcribing, thinking, speaking, error
}

struct Config: Equatable {
    // Voz: vacía = la del idioma, elegida entre las del sistema.
    var language = "es"              // es | ca | en
    var voice = ""
    var rate = 190.0
    var colorUser = "#FF2D2D"
    var colorAgent = "#35E07A"
    var colorBorder = "#FF2D2D"      // borde y halo de la píldora y la superficie
    var borderAlpha = 1.0            // 0 = invisibles
    var borderEnabled = true
    var model = "models/ggml-small-q5_1.bin"
    // Fijos: el turno se corta al instante con ⌃fn; sin voz se cierra solo a los 10 s.
    var maxSeconds = 300.0
    var silenceSeconds = 10.0

    // Píldora
    var position = "center"          // free | topLeft … bottomRight | center
    var scale = 1.0                  // 0.6 – 1.5, escala todo
    var transparent = false          // transparencia + desenfoque juntos
    var opacity = 1.0
    var blurRadius = 18.0
    var freeX = 0.0                  // 0 = sin posición guardada
    var freeY = 0.0

    // Sesión de Enki
    var refreshDays = 7              // 1 – 30 días
    var sessionName = "ENKI"
    var agent = ""                   // agente de OpenCode; vacío = por defecto
    var historyEnabled = true
    var autonomy = "full"            // full | partial | minimal

    // Avatar: vacío = el del bundle; si no, ruta absoluta o relativa al root
    var avatar = ""
    var onboarded = false

    // Señalización (fija; ya no se ajusta)
    var markerPreset = "ringLabel"   // ringLabel | ring | arrow
    var markerSeconds = 3.0

    static func load(_ p: Paths) -> Config {
        var c = Config()
        guard let d = try? Data(contentsOf: p.configFile),
              let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else {
            c.save(p)
            return c
        }
        if let v = o["voice"] as? String { c.voice = v }
        if let v = o["language"] as? String { c.language = v }
        // Configuración anterior al selector: la voz vuelve a Automática para seguir al idioma.
        else { c.voice = ""; c.save(p) }
        c.language = ["es", "ca", "en"].contains(c.language) ? c.language : "es"
        if let v = o["rate"] as? Double { c.rate = v }
        if let v = o["colorUser"] as? String { c.colorUser = v }
        if let v = o["colorAgent"] as? String { c.colorAgent = v }
        if let v = o["colorBorder"] as? String { c.colorBorder = v }
        if let v = o["borderAlpha"] as? Double { c.borderAlpha = v }
        if let v = o["borderEnabled"] as? Bool { c.borderEnabled = v }
        if let v = o["model"] as? String { c.model = v }
        if let v = o["position"] as? String { c.position = v }
        // Las posiciones junto al cursor se retiraron: pasan al centro.
        if c.position == "cursor" || c.position == "follow" || c.position == "corner" {
            c.position = "center"
        }
        if let v = o["scale"] as? Double { c.scale = v }
        // `blur` era el interruptor antiguo: se hereda como «transparente».
        if let v = o["transparent"] as? Bool { c.transparent = v }
        else if let v = o["blur"] as? Bool { c.transparent = v }
        if let v = o["opacity"] as? Double { c.opacity = v }
        if let v = o["blurRadius"] as? Double { c.blurRadius = v }
        if let v = o["freeX"] as? Double { c.freeX = v }
        if let v = o["freeY"] as? Double { c.freeY = v }
        if let v = o["refreshDays"] as? Int { c.refreshDays = v }
        if let v = o["sessionName"] as? String, !v.isEmpty { c.sessionName = v }
        if let v = o["agent"] as? String { c.agent = v }
        if let v = o["historyEnabled"] as? Bool { c.historyEnabled = v }
        if let v = o["autonomy"] as? String { c.autonomy = v }
        if let v = o["avatar"] as? String { c.avatar = v }
        if let v = o["onboarded"] as? Bool { c.onboarded = v }
        if let v = o["markerPreset"] as? String { c.markerPreset = v }
        if let v = o["markerSeconds"] as? Double { c.markerSeconds = v }
        c.scale = max(0.6, min(1.5, c.scale))
        c.borderAlpha = max(0, min(1, c.borderAlpha))
        c.refreshDays = max(1, min(30, c.refreshDays))
        return c
    }

    func save(_ p: Paths) {
        let o: [String: Any] = [
            "language": language, "voice": voice, "rate": rate, "colorUser": colorUser, "colorAgent": colorAgent,
            "colorBorder": colorBorder, "borderAlpha": borderAlpha, "borderEnabled": borderEnabled,
            "model": model, "maxSeconds": maxSeconds, "silenceSeconds": silenceSeconds,
            "position": position, "scale": scale, "transparent": transparent,
            "opacity": opacity, "blurRadius": blurRadius, "freeX": freeX, "freeY": freeY,
            "refreshDays": refreshDays, "markerPreset": markerPreset, "markerSeconds": markerSeconds,
            "sessionName": sessionName, "agent": agent, "historyEnabled": historyEnabled, "autonomy": autonomy,
            "avatar": avatar, "onboarded": onboarded,
        ]
        guard let d = try? JSONSerialization.data(withJSONObject: o, options: [.prettyPrinted]) else { return }
        try? d.write(to: p.configFile, options: .atomic)
    }
}

struct Paths {
    let root: URL

    init() {
        // Ruta estable y compartible: ~/Library/Application Support/Enki
        root = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Enki")
    }

    /// Dónde vivían los datos antes (junto al bundle). Solo para migrar una vez.
    var legacyRoot: URL {
        Bundle.main.bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    var data: URL { root.appendingPathComponent("data") }
    var logs: URL { root.appendingPathComponent("logs") }
    var assets: URL { root.appendingPathComponent("assets") }
    var configFile: URL { data.appendingPathComponent("config.json") }
    var stateFile: URL { data.appendingPathComponent("state.json") }
    var sessionFile: URL { data.appendingPathComponent("session.json") }
    var voiceSessionFile: URL { data.appendingPathComponent("voice-session.txt") }
    var voiceCreatedFile: URL { data.appendingPathComponent("voice-session-created.txt") }
    var marks: URL { data.appendingPathComponent("marks") }
    var commandFile: URL { data.appendingPathComponent("command.txt") }
    var tmp: URL { data.appendingPathComponent("tmp") }
    var logFile: URL { logs.appendingPathComponent("enki.log") }

    func ensure() {
        let fm = FileManager.default
        migrateRootIfNeeded(fm)
        for d in [data, logs, tmp] {
            try? fm.createDirectory(at: d, withIntermediateDirectories: true)
        }
        migrateIfNeeded(fm)
    }

    /// Rebranding: la carpeta de datos de «Invocación» pasa a «Enki» una sola vez.
    private func migrateRootIfNeeded(_ fm: FileManager) {
        guard !fm.fileExists(atPath: root.path) else { return }
        let old = root.deletingLastPathComponent().appendingPathComponent("Invocacion")
        guard fm.fileExists(atPath: old.path) else { return }
        try? fm.moveItem(at: old, to: root)
    }

    /// Primera ejecución en la ruta nueva: trae el config de la instalación antigua.
    private func migrateIfNeeded(_ fm: FileManager) {
        guard !fm.fileExists(atPath: configFile.path) else { return }
        let old = legacyRoot.appendingPathComponent("data/config.json")
        guard fm.fileExists(atPath: old.path), let d = try? Data(contentsOf: old) else { return }
        try? d.write(to: configFile, options: .atomic)
    }

    func modelURL(_ cfg: Config) -> URL {
        cfg.model.hasPrefix("/") ? URL(fileURLWithPath: cfg.model) : root.appendingPathComponent(cfg.model)
    }
}

enum Log {
    static var file: URL?

    static func write(_ msg: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date()))  \(msg)\n"
        guard let f = file, let d = line.data(using: .utf8) else { return }
        if let h = try? FileHandle(forWritingTo: f) {
            h.seekToEndOfFile(); h.write(d); try? h.close()
        } else {
            try? d.write(to: f)
        }
    }
}

struct StateDoc {
    var phase: String
    var transcript: String
    var reply: String

    static func save(_ p: Paths, phase: String, transcript: String = "", reply: String = "") {
        let o: [String: Any] = [
            "phase": phase,
            "transcript": transcript,
            "reply": reply,
            "at": Int(Date().timeIntervalSince1970),
        ]
        guard let d = try? JSONSerialization.data(withJSONObject: o, options: [.prettyPrinted]) else { return }
        try? d.write(to: p.stateFile, options: .atomic)
    }
}
