import AppKit

/// Una fila del panel: una app o un archivo.
struct SearchResult {
    enum Kind: Equatable { case app, file }

    let kind: Kind
    let title: String
    let detail: String
    let url: URL?
    var icon: NSImage?
}

/// Búsqueda local: apps en memoria y archivos por Spotlight (`mdfind`).
/// Los nombres llegan primero; el contenido, con retardo, para no frenar el tecleo.
final class SearchManager {
    private let home = NSHomeDirectory()
    private var work: DispatchWorkItem?
    private var token = 0
    private var apps: [AppEntry] = []
    private var icons: [String: NSImage] = [:]
    /// `mdfind` puede tardar más que el tecleo. Se guarda el proceso vivo para
    /// matarlo cuando llega una consulta nueva; antes seguía corriendo y sus
    /// resultados se descartaban, pero el coste ya estaba pagado.
    private var currentProcess: Process?
    private let processLock = NSLock()

    var onResults: (([SearchResult]) -> Void)?

    private struct AppEntry {
        let name: String
        let url: URL
        let folder: String
    }

    init() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let found = SearchManager.scanApps()
            DispatchQueue.main.async { self?.apps = found }
        }
    }

    func reset() {
        work?.cancel()
        work = nil
        token += 1
        stopProcess()
    }

    func search(_ raw: String) {
        work?.cancel()
        stopProcess()
        token += 1
        let t = token
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            onResults?([])
            return
        }

        // Una letra no merece dos `mdfind` ni un recorrido de carpetas: las apps
        // se resuelven en memoria y el resto espera a que haya algo que buscar.
        if query.count < 2 {
            onResults?(matchApps(query))
            return
        }

        let w = DispatchWorkItem { [weak self] in
            guard let self, self.token == t else { return }

            // Las apps van siempre primero: son lo que más se abre desde aquí.
            var results: [SearchResult] = self.matchApps(query)

            let names = self.files(query, content: false)
            guard self.token == t else { return }
            Log.write("buscar (\(query.count) car.): \(results.count + names.count) inmediatos")
            results += names
            self.deliver(results, token: t)

            // El contenido solo cuando la consulta ya tiene cuerpo y el usuario
            // ha dejado de teclear. Si llega otra consulta, no se lanza.
            guard query.count >= 3, self.token == t else { return }
            var extra = self.files(query, content: true)
            guard self.token == t else { return }
            // Sin índice (o sin Acceso total al disco) se busca a mano, pero solo
            // como último recurso y con una consulta suficientemente concreta.
            if names.isEmpty, query.count >= 4 { extra += self.walkNames(query) }
            extra = extra.filter { r in !results.contains { $0.url == r.url } }
            guard !extra.isEmpty else { return }
            self.deliver(results + extra, token: t)
        }
        work = w
        // 180 ms: suficiente para agrupar el tecleo sin sentirse lento.
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.18, execute: w)
    }

    private func deliver(_ results: [SearchResult], token t: Int) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.token == t else { return }
            self.onResults?(results)
        }
    }

    // MARK: apps

    private static func scanApps() -> [AppEntry] {
        let fm = FileManager.default
        let roots = ["/Applications", "/System/Applications",
                     "/System/Applications/Utilities",
                     NSHomeDirectory() + "/Applications"]
        var seen = Set<String>()
        var out: [AppEntry] = []
        for root in roots {
            var folders = [root]
            // Un nivel de subcarpetas (Adobe, Microsoft Office…).
            if let subs = try? fm.contentsOfDirectory(atPath: root) {
                folders += subs.compactMap { sub in
                    let p = root + "/" + sub
                    var isDir: ObjCBool = false
                    guard fm.fileExists(atPath: p, isDirectory: &isDir), isDir.boolValue,
                          sub.hasSuffix(".app") == false else { return nil }
                    return p
                }
            }
            for folder in folders {
                guard let items = try? fm.contentsOfDirectory(atPath: folder) else { continue }
                for item in items where item.hasSuffix(".app") {
                    let path = folder + "/" + item
                    guard seen.insert(path).inserted else { continue }
                    let name = (item as NSString).deletingPathExtension
                    out.append(AppEntry(name: name, url: URL(fileURLWithPath: path),
                                        folder: (folder as NSString).abbreviatingWithTildeInPath))
                }
            }
        }
        return out.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func allAppResults(limit: Int = 40) -> [SearchResult] {
        apps.prefix(limit).map { app in
            SearchResult(kind: .app, title: app.name, detail: app.folder, url: app.url,
                         icon: icon(for: app.url))
        }
    }

    private func matchApps(_ query: String) -> [SearchResult] {
        let needle = query.folding(options: [.diacriticInsensitive, .caseInsensitive],
                                   locale: .current)
        return apps.filter {
            $0.name.folding(options: [.diacriticInsensitive, .caseInsensitive],
                            locale: .current).contains(needle)
        }
        .prefix(4)
        .map { app in
            SearchResult(kind: .app, title: app.name, detail: app.folder, url: app.url,
                         icon: icon(for: app.url))
        }
    }

    // MARK: archivos

    private func files(_ query: String, content: Bool) -> [SearchResult] {
        var args = ["-onlyin", home]
        if !content { args += ["-onlyin", "/Applications"] }
        if content {
            args.append(query)
        } else {
            args += ["-name", query]
        }
        guard let out = run("/usr/bin/mdfind", args) else { return [] }

        var seen = Set<String>()
        var results: [SearchResult] = []
        let needles = query.folding(options: [.diacriticInsensitive, .caseInsensitive],
                                    locale: .current)
        for line in out.split(separator: "\n").prefix(120) {
            let path = String(line)
            guard seen.insert(path).inserted else { continue }
            guard !path.contains("/Library/Application Support/"),
                  !path.contains("/Library/Group Containers/"),
                  !path.contains("/Library/Caches/"), !path.contains("/Library/Containers/"),
                  !path.contains("/Library/Developer/"), !path.contains("/Library/Logs/"),
                  !path.contains("/Library/Preferences/"),
                  !path.hasPrefix("/System/"), !path.hasPrefix("/private/"),
                  !path.contains("/.Trash/"), !path.contains("/node_modules/"),
                  !path.contains("/.git/"), !path.contains("/.build/"),
                  !path.contains("/.cache/"), !path.contains("/.local/") else { continue }
            let url = URL(fileURLWithPath: path)
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .nameKey,
                                                           .isPackageKey, .contentModificationDateKey])
            if values?.isPackage == true { continue }
            let name = values?.name ?? url.lastPathComponent
            guard !name.hasPrefix(".") else { continue }
            let title = values?.isDirectory == true ? name + "/" : name
            // Los nombres que empiezan por lo escrito van primero.
            let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive],
                                      locale: .current)
            if !content && !folded.contains(needles) { continue }
            results.append(SearchResult(
                kind: .file, title: title,
                detail: (url.deletingLastPathComponent().path as NSString)
                    .abbreviatingWithTildeInPath,
                url: url, icon: icon(for: url)))
            if results.count >= (content ? 14 : 10) { break }
        }
        if !content {
            results.sort {
                let a = $0.title.folding(options: [.diacriticInsensitive, .caseInsensitive],
                                         locale: .current).hasPrefix(needles)
                let b = $1.title.folding(options: [.diacriticInsensitive, .caseInsensitive],
                                         locale: .current).hasPrefix(needles)
                return a && !b
            }
        }
        return results
    }

    /// Sin índice de Spotlight, recorre las carpetas visibles del usuario (profundidad corta).
    private func walkNames(_ query: String) -> [SearchResult] {
        let needle = query.folding(options: [.diacriticInsensitive, .caseInsensitive],
                                   locale: .current)
        guard needle.count >= 2 else { return [] }
        let fm = FileManager.default
        let roots = [home + "/Documents", home + "/Desktop", home + "/Downloads",
                     home + "/Library/Mobile Documents/com~apple~CloudDocs",
                     home + "/Library/Mobile Documents/iCloud~md~obsidian/Documents"]
        var found: [SearchResult] = []
        var seen = Set<String>()
        var visited = 0
        for root in roots where fm.fileExists(atPath: root) {
            let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .nameKey]
            guard let e = fm.enumerator(at: URL(fileURLWithPath: root),
                                        includingPropertiesForKeys: keys,
                                        options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                        errorHandler: { _, _ in true }) else { continue }
            for case let url as URL in e {
                visited += 1
                if visited > 4000 || found.count >= 10 { break }
                guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
                else { continue }
                let name = url.lastPathComponent
                let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive],
                                          locale: .current)
                guard folded.contains(needle), seen.insert(url.path).inserted else { continue }
                found.append(SearchResult(
                    kind: .file, title: name + "/",
                    detail: (url.deletingLastPathComponent().path as NSString)
                        .abbreviatingWithTildeInPath,
                    url: url, icon: icon(for: url)))
            }
        }
        return found
    }

    func icon(for url: URL) -> NSImage {
        if let hit = icons[url.path] { return hit }
        let img = NSWorkspace.shared.icon(forFile: url.path)
        img.size = NSSize(width: 32, height: 32)
        icons[url.path] = img
        return img
    }

    private func run(_ tool: String, _ args: [String]) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        processLock.lock()
        currentProcess = p
        processLock.unlock()
        guard (try? p.run()) != nil else {
            processLock.lock()
            if currentProcess === p { currentProcess = nil }
            processLock.unlock()
            return nil
        }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        processLock.lock()
        if currentProcess === p { currentProcess = nil }
        processLock.unlock()
        return String(data: data, encoding: .utf8)
    }

    private func stopProcess() {
        processLock.lock()
        let p = currentProcess
        currentProcess = nil
        processLock.unlock()
        if let p, p.isRunning { p.terminate() }
    }
}
