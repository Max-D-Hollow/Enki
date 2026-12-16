import AppKit
import Foundation

/// Intenciones que no necesitan al modelo. Se resuelven en local para que
/// abrir una app, lanzar una búsqueda o señalar algo sea inmediato.
enum LocalIntent {
    case openApp(String)
    case openURL(URL)
    /// `app` nil = navegador por defecto; si hay app, busca en ese navegador.
    case webSearch(String, app: String?)
    case localSearch(String)
    case mark(String)
    case openSettings
    case openBrowser
    case textMode
}

enum LocalIntentParser {
    static func parse(_ raw: String) -> LocalIntent? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let lower = text.lowercased()

        // «enséñame / dónde está»: señalización, nunca acción.
        for prefix in ["señálame ", "señalame ", "señala ", "muéstrame ", "muestrame ",
                       "dónde está ", "donde esta ", "dónde encuentro ", "donde encuentro ",
                       "point at ", "point to ", "show me "] {
            if lower.hasPrefix(prefix) {
                let target = String(text.dropFirst(prefix.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return target.isEmpty ? nil : .mark(target)
            }
        }

        // Navegador + búsqueda: «abre el navegador y busca X» o
        // «abre Safari y busca X».
        if let range = text.range(of: " y busca ", options: .caseInsensitive) {
            let headRaw = String(text[..<range.lowerBound])
            let head = headRaw.lowercased()
            let query = String(text[range.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !query.isEmpty {
                if head.contains("navegador") || head.contains("browser") {
                    return .webSearch(query, app: nil)
                }
                for prefix in ["abre ", "abrir ", "open ", "lanza ", "inicia "] where head.hasPrefix(prefix) {
                    let app = cleanTarget(String(headRaw.dropFirst(prefix.count)))
                    if isBrowser(app) { return .webSearch(query, app: app) }
                }
            }
        }

        // Búsqueda web explícita.
        for prefix in ["busca en internet ", "busca en google ", "googlea ",
                       "search the web for ", "search web for "] {
            if lower.hasPrefix(prefix) {
                let query = String(text.dropFirst(prefix.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return query.isEmpty ? nil : .webSearch(query, app: nil)
            }
        }

        // Abrir algo: app, URL o ajustes.
        for prefix in ["abre ", "abrir ", "open ", "lanza ", "inicia "] {
            guard lower.hasPrefix(prefix) else { continue }
            let target = cleanTarget(String(text.dropFirst(prefix.count)))
            guard !target.isEmpty else { return nil }
            let t = target.lowercased()
            if t == "el navegador" || t == "la navegación" || t == "la navegacion"
                || t == "navegador" || t == "browser" || t == "el browser" {
                return .openBrowser
            }
            if t == "ajustes" || t == "ajustes del sistema" || t == "preferencias"
                || t == "settings" || t == "system settings" {
                return .openSettings
            }
            if let url = url(from: target) { return .openURL(url) }
            if AppResolver.exists(target) { return .openApp(target) }
        }

        // Búsqueda local: apps y archivos del Mac.
        if lower.hasPrefix("busca ") || lower.hasPrefix("buscar ") || lower.hasPrefix("search ") {
            let query = String(text.dropFirst(lower.hasPrefix("busca ") ? 6
                                             : lower.hasPrefix("buscar ") ? 7 : 7))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return query.isEmpty ? nil : .localSearch(query)
        }

        if lower == "modo texto" || lower == "escribir" || lower == "text mode" {
            return .textMode
        }
        return nil
    }

    private static func isBrowser(_ raw: String) -> Bool {
        let t = raw.lowercased()
        for name in ["navegador", "browser", "safari", "chrome", "firefox", "brave",
                     "arc", "edge", "opera", "zen", "vivaldi"] where t.contains(name) {
            return true
        }
        return false
    }

    private static func cleanTarget(_ raw: String) -> String {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for suffix in [" por favor", " please", ".", "!", "?"] {
            if t.lowercased().hasSuffix(suffix) { t = String(t.dropLast(suffix.count)) }
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func url(from raw: String) -> URL? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.lowercased().hasPrefix("http://") || t.lowercased().hasPrefix("https://") {
            return URL(string: t)
        }
        // Dominio suelto: «abre apple.com».
        if !t.contains(" "), t.contains("."), !t.hasSuffix(".") {
            return URL(string: "https://\(t)")
        }
        return nil
    }
}

enum AppResolver {
    private static let roots: [String] = [
        "/Applications",
        "/System/Applications",
        "/System/Applications/Utilities",
        NSHomeDirectory() + "/Applications",
    ]

    static func exists(_ name: String) -> Bool { url(named: name) != nil }

    /// Nombre visible de una app resuelta, para confirmar con algo legible.
    static func displayName(for raw: String) -> String {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ".app", with: "", options: [.caseInsensitive])
        return clean.isEmpty ? raw : clean
    }

    /// Busca una app instalada por nombre, sin lanzar `open -a` a ciegas.
    /// La lista es pequeña y se recorre en el hilo que llama; el resultado se
    /// cachea para que repetir «abre Safari» no vuelva a tocar el disco.
    static func url(named raw: String) -> URL? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ".app", with: "", options: [.caseInsensitive])
        guard !name.isEmpty else { return nil }
        if let hit = cache[name.lowercased()] { return hit }
        let fm = FileManager.default
        for root in roots {
            var folders = [root]
            if let subs = try? fm.contentsOfDirectory(atPath: root) {
                folders += subs.compactMap { sub in
                    let p = root + "/" + sub
                    var isDir: ObjCBool = false
                    guard fm.fileExists(atPath: p, isDirectory: &isDir), isDir.boolValue,
                          !sub.hasSuffix(".app") else { return nil }
                    return p
                }
            }
            for folder in folders {
                guard let items = try? fm.contentsOfDirectory(atPath: folder) else { continue }
                for item in items where item.hasSuffix(".app") {
                    let base = (item as NSString).deletingPathExtension
                    if base.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame {
                        let url = URL(fileURLWithPath: folder + "/" + item)
                        cache[name.lowercased()] = url
                        return url
                    }
                }
            }
        }
        return nil
    }

    private static var cache: [String: URL] = [:]
}

enum LocalActions {
    @discardableResult
    static func openApp(_ name: String) -> Bool {
        guard let url = AppResolver.url(named: name) else { return false }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
            if let error { Log.write("abrir app \(name): \(error.localizedDescription)") }
        }
        return true
    }

    @discardableResult
    static func openURL(_ url: URL) -> Bool {
        NSWorkspace.shared.open(url)
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:") {
            NSWorkspace.shared.open(url)
        }
    }

    @discardableResult
    static func webSearch(_ query: String, app: String? = nil) -> Bool {
        var comps = URLComponents(string: "https://www.google.com/search")
        comps?.queryItems = [URLQueryItem(name: "q", value: query)]
        guard let url = comps?.url else { return false }
        if let app, let appURL = AppResolver.url(named: app) {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: config) { _, error in
                if let error { Log.write("buscar en \(app): \(error.localizedDescription)") }
            }
            return true
        }
        return NSWorkspace.shared.open(url)
    }

    static func openDefaultBrowser() -> Bool {
        // Abrir una URL https usa el navegador predeterminado del sistema; para
        // «abre el navegador» basta con activar esa app, sin cargar una página.
        guard let probe = URL(string: "https://example.com"),
              let app = NSWorkspace.shared.urlForApplication(toOpen: probe) else { return false }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: app, configuration: config) { _, error in
            if let error { Log.write("abrir navegador: \(error.localizedDescription)") }
        }
        return true
    }


}
