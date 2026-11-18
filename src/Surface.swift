import SwiftUI
import AppKit
import Quartz
import AVFoundation
import ApplicationServices
import CoreGraphics

// MARK: - Estado de la superficie

enum SurfaceMode: String {
    case search, settings
}

final class SurfaceModel: ObservableObject {
    @Published var mode: SurfaceMode = .search
    @Published var query = ""
    @Published var results: [SearchResult] = []
    @Published var selected = 0
    @Published var answer = ""
    @Published var transcript = ""
    @Published var currentSentence = ""
    @Published var phase: Phase = .idle
    @Published var draft = Config()
    @Published var expanded = false
    @Published var focus = false
    @Published var launcher = false
    @Published var showConfirm = false
    @Published var previewURL: URL?
    @Published var notice = ""
    @Published var settingsTab = 0
    /// El turno en curso es una confirmación: su resultado no vuelve a preguntar.
    var awaitingConfirm = false
    /// Último archivo elegido: se adjunta al preguntar aunque la fila activa sea «Preguntar».
    var attachment: URL?

    let search = SearchManager()
    @Published var cfg = Config()

    var onSubmit: ((String, URL?) -> Void)?
    var onMic: (() -> Void)?
    var onStop: (() -> Void)?
    var onClose: (() -> Void)?
    var onOpen: ((URL) -> Void)?
    var onApply: ((Config) -> Void)?
    var onClearHistory: (() -> Void)?
    var onAvatarFile: ((URL) -> Void)?
    var onPreview: ((Config) -> Void)?
    var onTestVoice: ((String, Double) -> Void)?

    init() {
        search.onResults = { [weak self] incoming in
            guard let self else { return }
            var rows = incoming
            if let a = self.attachment, let i = rows.firstIndex(where: { $0.kind == .ask }) {
                rows[i] = SearchResult(kind: .ask, title: rows[i].title,
                                       detail: rows[i].detail + " · adjunta " + a.lastPathComponent,
                                       url: nil, icon: nil)
            }
            let previous = self.selectedResult?.url
            self.results = rows
            if let previous, let idx = rows.firstIndex(where: { $0.url == previous }) {
                self.selected = idx
            } else {
                self.selected = min(self.selected, max(0, rows.count - 1))
            }
            self.updatePreview()
            self.expanded = true
        }
    }

    func open(_ mode: SurfaceMode, cfg: Config) {
        self.cfg = cfg
        draft = cfg
        self.mode = mode
        query = ""
        results = []
        selected = 0
        answer = ""
        transcript = ""
        currentSentence = ""
        phase = .idle
        launcher = false
        showConfirm = false
        previewURL = nil
        notice = ""
        expanded = mode == .settings
        focus = true
    }

    func searchNow() {
        selected = 0
        attachment = nil
        search.search(query)
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            results = []
            expanded = mode == .settings
            updatePreview()
        }
    }

    var selectedResult: SearchResult? {
        guard selected >= 0, selected < results.count else { return nil }
        return results[selected]
    }

    func move(_ delta: Int) {
        guard !results.isEmpty else { return }
        selected = max(0, min(results.count - 1, selected + delta))
        updatePreview()
    }

    func click(_ index: Int) {
        guard index >= 0, index < results.count else { return }
        selected = index
        updatePreview()
    }

    func updatePreview() {
        guard let r = selectedResult, r.kind != .ask else {
            previewURL = nil
            return
        }
        previewURL = r.url
        if r.kind == .file { attachment = r.url }
    }

    func submit() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        let file = selectedResult?.kind == .file ? selectedResult?.url : attachment
        transcript = q
        answer = ""
        currentSentence = ""
        showConfirm = false
        awaitingConfirm = false
        phase = .thinking
        expanded = true
        onSubmit?(q, file)
    }

    func openSelected() {
        guard let r = selectedResult else { return }
        if r.kind == .ask {
            submit()
        } else if let url = r.url {
            onOpen?(url)
        }
    }

    func push(text: String) { answer = text }
    func push(sentence: String) { currentSentence = sentence }

    func stop() {
        showConfirm = false
        onStop?()
    }

    func close() {
        focus = false
        onClose?()
    }

    /// Confirmación de acciones: Enter/Sí manda el visto bueno como turno nuevo.
    func answerConfirmation(_ yes: Bool) {
        showConfirm = false
        guard yes else {
            notice = "Cancelado."
            return
        }
        transcript = "Sí, adelante."
        answer = ""
        currentSentence = ""
        phase = .thinking
        expanded = true
        awaitingConfirm = true
        onSubmit?("Sí, adelante. Ejecuta exactamente lo que acabas de proponer.", nil)
    }

    func apply() {
        onApply?(draft)
        notice = "Ajustes guardados."
    }

    func pickAvatar() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .tiff, .heic]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "Usar como avatar"
        panel.message = "Elige una imagen (mejor PNG con fondo transparente)."
        if panel.runModal() == .OK, let url = panel.url {
            onAvatarFile?(url)
        }
    }

    /// Frases para pintar la respuesta y resaltar la que suena.
    var sentences: [String] {
        answer.components(separatedBy: CharacterSet(charactersIn: ".!?…\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var currentIndex: Int? {
        let needle = currentSentence.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return nil }
        return sentences.firstIndex { $0 == needle || needle.contains($0) || $0.contains(needle) }
    }
}

// MARK: - Colores

extension Color {
    init?(hexString: String) {
        var s = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(.sRGB,
                  red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255)
    }

    var hexString: String {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return "#FFFFFF" }
        let r = Int((c.redComponent * 255).rounded())
        let g = Int((c.greenComponent * 255).rounded())
        let b = Int((c.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

private func nsHex(_ s: String) -> NSColor {
    NSColor(hexString: s) ?? .systemRed
}

// MARK: - Cristal

struct GlassBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.material = material
    }
}

private func avatarImage(_ path: String) -> NSImage? {
    if !path.isEmpty, let img = NSImage(contentsOfFile: path), img.size.width > 0 {
        return img
    }
    if let r = Bundle.main.resourceURL {
        let u = r.appendingPathComponent("avatar.png")
        if FileManager.default.fileExists(atPath: u.path) { return NSImage(contentsOf: u) }
    }
    return NSImage(named: "avatar")
}

// MARK: - Campo de texto con teclas

struct KeyField: NSViewRepresentable {
    @Binding var text: String
    var focus: Bool
    var placeholder: String
    var textColor: NSColor
    var onSubmit: () -> Void
    var onMove: (Int) -> Void
    var onCancel: () -> Void

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: KeyField

        init(_ parent: KeyField) { self.parent = parent }

        func controlTextDidChange(_ obj: Notification) {
            guard let f = obj.object as? NSTextField else { return }
            parent.text = f.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView,
                     doCommandBy sel: Selector) -> Bool {
            switch sel {
            case #selector(NSResponder.moveUp(_:)):
                parent.onMove(-1); return true
            case #selector(NSResponder.moveDown(_:)):
                parent.onMove(1); return true
            case #selector(NSResponder.insertNewline(_:)):
                parent.onSubmit(); return true
            case #selector(NSResponder.cancelOperation(_:)):
                parent.onCancel(); return true
            default:
                return false
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let f = NSTextField()
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = .systemFont(ofSize: 19, weight: .regular)
        f.textColor = textColor
        f.placeholderString = placeholder
        f.delegate = context.coordinator
        f.lineBreakMode = .byTruncatingTail
        return f
    }

    func updateNSView(_ f: NSTextField, context: Context) {
        context.coordinator.parent = self
        if f.stringValue != text { f.stringValue = text }
        f.textColor = textColor
        f.placeholderString = placeholder
        if focus, f.window != nil, f.currentEditor() == nil {
            DispatchQueue.main.async {
                f.window?.makeFirstResponder(f)
            }
        }
    }
}

// MARK: - Vista principal

struct SurfaceView: View {
    @ObservedObject var m: SurfaceModel

    /// En ajustes manda el borrador: lo que tocas se ve al instante en esta superficie.
    private var skin: Config { m.mode == .settings ? m.draft : m.cfg }
    private var accent: Color { Color(nsColor: nsHex(skin.colorUser)) }
    private var borderTint: Color { Color(nsColor: nsHex(skin.colorBorder)) }
    private var borderOpacity: Double { skin.borderEnabled ? skin.borderAlpha : 0 }
    private var backgroundAlpha: Double { skin.transparent ? max(0.05, min(1, skin.opacity)) : 1 }
    private var glassAlpha: Double { skin.transparent ? max(0, min(1, skin.blurRadius / 40)) : 1 }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
            if m.mode == .settings {
                SettingsView(m: m)
            } else {
                resultsArea
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            ZStack {
                GlassBackground().opacity(glassAlpha)
                LinearGradient(colors: [Color.black.opacity(0.28 * backgroundAlpha),
                                        Color.black.opacity(0.48 * backgroundAlpha)],
                               startPoint: .top, endPoint: .bottom)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(borderTint.opacity(0.55 * borderOpacity), lineWidth: 1.2)
        )
        .padding(14)
        .shadow(color: borderTint.opacity(0.25 * borderOpacity), radius: 22)
        .tint(accent)
        .onExitCommand { m.close() }
    }

    private var header: some View {
        HStack(spacing: 14) {
            AvatarView(path: skin.avatar) { m.mode = .settings }
            if m.mode == .settings {
                Text("Ajustes")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
            } else {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.35))
                KeyField(text: $m.query, focus: m.focus,
                         placeholder: "¿En qué puedo ayudarte?",
                         textColor: .white,
                         onSubmit: { m.openSelected() },
                         onMove: { m.move($0) },
                         onCancel: { m.close() })
                    .frame(height: 30)
                    .onChange(of: m.query) { _ in m.searchNow() }
                if m.phase == .thinking || m.phase == .speaking {
                    ProgressView().controlSize(.small)
                }
            }
            controls
        }
        .padding(.horizontal, 18)
        .frame(height: 76)
    }

    private var controls: some View {
        HStack(spacing: 6) {
            IconButton("mic", tip: "Hablar") { m.onMic?() }
            IconButton("square.fill", tip: "Abortar y cerrar") { m.stop() }
            IconButton("gearshape", tip: "Ajustes") { m.mode = .settings }
            IconButton("chevron.up", tip: "Buscar") { m.mode = .search }
            IconButton("xmark", tip: "Cerrar") { m.close() }
        }
    }

    private var resultsArea: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                if m.phase != .idle || !m.answer.isEmpty {
                    answerCard
                }
                if m.launcher {
                    launcherGrid
                } else {
                    resultList
                }
                footer
            }
            if m.previewURL != nil {
                Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1)
                PreviewPane(url: m.previewURL)
                    .frame(width: 340)
            }
        }
    }

    private var resultList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(m.results.enumerated()), id: \.offset) { i, row in
                        ResultRow(row: row, selected: i == m.selected,
                                  accent: accent)
                            .onTapGesture { m.click(i) }
                            .onTapGesture(count: 2) { m.click(i); m.openSelected() }
                            .id(i)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
            .onChange(of: m.selected) { v in
                withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(v, anchor: .center) }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var launcherGrid: some View {
        let apps = m.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? m.search.allAppResults()
            : m.results.filter { $0.kind == .app }
        return ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 5),
                      spacing: 16) {
                ForEach(Array(apps.enumerated()), id: \.offset) { _, app in
                    Button {
                        if let url = app.url { m.onOpen?(url) }
                    } label: {
                        VStack(spacing: 6) {
                            if let icon = app.icon {
                                Image(nsImage: icon).resizable().frame(width: 46, height: 46)
                            }
                            Text(app.title)
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
        }
        .frame(maxHeight: .infinity)
    }

    private var answerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !m.transcript.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Text("TÚ")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color(nsColor: nsHex(skin.colorUser)))
                        .padding(.top, 3)
                    Text(m.transcript)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.55))
                        .textSelection(.enabled)
                    Spacer(minLength: 0)
                }
            }
            if m.phase == .thinking && m.answer.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Pensando…")
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            if !m.answer.isEmpty {
                Text(styledAnswer)
                    .font(.system(size: 15))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if m.showConfirm {
                HStack(spacing: 10) {
                    Text("¿Lo hago?")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.75))
                    Button("Sí") { m.answerConfirmation(true) }
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                    Button("No") { m.answerConfirmation(false) }
                        .buttonStyle(.bordered)
                    Text("Enter / Esc")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.3))
                }
                .padding(.top, 2)
            }
            if !m.notice.isEmpty {
                Text(m.notice)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.4))
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.045))
        .overlay(alignment: .leading) {
            Rectangle().fill(Color(nsColor: nsHex(skin.colorAgent)).opacity(0.5))
                .frame(width: 2)
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
    }

    private var styledAnswer: AttributedString {
        var out = AttributedString()
        let sentences = m.sentences
        let current = m.currentIndex
        let agent = Color(nsColor: nsHex(skin.colorAgent))
        for (i, s) in sentences.enumerated() {
            var part = AttributedString(s + ". ")
            if let current, i == current, m.phase == .speaking {
                part.foregroundColor = agent
            } else if m.phase == .speaking, let current, i > current {
                part.foregroundColor = Color.white.opacity(0.4)
            } else {
                part.foregroundColor = Color.white.opacity(0.9)
            }
            out += part
        }
        if sentences.isEmpty, !m.answer.isEmpty {
            out = AttributedString(m.answer)
            out.foregroundColor = Color.white.opacity(0.9)
        }
        return out
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text(m.launcher ? "Aplicaciones" : "\(m.results.count) resultados")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.3))
            Spacer()
            Button {
                m.launcher.toggle()
            } label: {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(m.launcher ? 0.95 : 0.45))
            }
            .buttonStyle(.plain)
            .help("Lanzador de aplicaciones")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.18))
    }
}

private struct IconButton: View {
    let name: String
    let tip: String
    let action: () -> Void

    init(_ name: String, tip: String, action: @escaping () -> Void) {
        self.name = name
        self.tip = tip
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 30, height: 30)
                .background(Color.white.opacity(0.06))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .help(tip)
    }
}

private struct AvatarView: View {
    let path: String
    let action: () -> Void

    var body: some View {
        Group {
            if let img = avatarImage(path) {
                Image(nsImage: img).resizable().scaledToFit()
            } else {
                Image(systemName: "sparkles")
                    .font(.system(size: 26))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
        .frame(width: 60, height: 60)
        .onTapGesture(perform: action)
        .help("Ajustes")
    }
}

private struct ResultRow: View {
    let row: SearchResult
    let selected: Bool
    let accent: Color

    var body: some View {
        HStack(spacing: 10) {
            if let icon = row.icon {
                Image(nsImage: icon).resizable().frame(width: 26, height: 26)
            } else {
                Image(systemName: row.kind == .ask ? "sparkles" : "doc")
                    .font(.system(size: 16))
                    .foregroundStyle(accent)
                    .frame(width: 26, height: 26)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(row.kind == .ask ? "Preguntar a Enki" : row.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                if !row.detail.isEmpty {
                    Text(row.detail)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.38))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if row.kind == .ask {
                Text("↵")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.3))
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 44)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(selected ? accent.opacity(0.12) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(selected ? accent.opacity(0.5) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
    }
}

private struct PreviewPane: View {
    let url: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(url?.lastPathComponent ?? "")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.top, 10)
            if let url {
                QuickLook(url: url)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.15))
    }
}

struct QuickLook: NSViewRepresentable {
    let url: URL?

    func makeNSView(context: Context) -> NSView {
        let box = NSView()
        if let v = QLPreviewView(frame: .zero, style: .normal) {
            v.autostarts = true
            v.translatesAutoresizingMaskIntoConstraints = false
            box.addSubview(v)
            NSLayoutConstraint.activate([
                v.leadingAnchor.constraint(equalTo: box.leadingAnchor),
                v.trailingAnchor.constraint(equalTo: box.trailingAnchor),
                v.topAnchor.constraint(equalTo: box.topAnchor),
                v.bottomAnchor.constraint(equalTo: box.bottomAnchor),
            ])
        }
        return box
    }

    func updateNSView(_ box: NSView, context: Context) {
        guard let url, let v = box.subviews.first as? QLPreviewView else { return }
        v.previewItem = url as NSURL
    }
}

// MARK: - Ajustes

struct SettingsView: View {
    @ObservedObject var m: SurfaceModel

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $m.settingsTab) {
                Text("Apariencia").tag(0)
                Text("Voz").tag(1)
                Text("Sesión").tag(2)
                Text("Permisos").tag(3)
                Text("Autonomía").tag(4)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 18)
            .padding(.vertical, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch m.settingsTab {
                    case 0: appearance
                    case 1: voice
                    case 2: session
                    case 3: permissions
                    default: autonomy
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                Text(m.notice)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
                Spacer()
                Button("Cerrar") { m.close() }
                    .buttonStyle(.bordered)
                Button("Aplicar") { m.apply() }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(nsColor: nsHex(m.draft.colorUser)))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Color.black.opacity(0.18))
        }
        .onChange(of: m.draft) { _ in m.onPreview?(m.draft) }
    }

    private var appearance: some View {
        VStack(alignment: .leading, spacing: 14) {
            Group {
                Toggle("Cristal (transparente y desenfocado)", isOn: $m.draft.transparent)
                Labeled("Opacidad del fondo", value: $m.draft.opacity, range: 0.05...1, format: "%.2f")
                Labeled("Desenfoque", value: $m.draft.blurRadius, range: 0...40, format: "%.0f")
                Labeled("Tamaño", value: $m.draft.scale, range: 0.6...1.5, format: "%.2f")
            }
            Text("Colocación")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.55))
            positionGrid
            HStack(spacing: 24) {
                colorPicker("Onda del usuario", key: $m.draft.colorUser)
                colorPicker("Onda del agente", key: $m.draft.colorAgent)
            }
            HStack(spacing: 16) {
                Toggle("Borde y halo", isOn: $m.draft.borderEnabled)
                if m.draft.borderEnabled {
                    colorPicker("Color del borde", key: $m.draft.colorBorder)
                }
            }
            Labeled("Opacidad del borde", value: $m.draft.borderAlpha,
                    range: 0...1, format: "%.2f")
            HStack(spacing: 12) {
                AvatarView(path: m.draft.avatar) { m.pickAvatar() }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Avatar")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                    Text("PNG transparente, escalado dentro de la píldora sin marco.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.35))
                    HStack {
                        Button("Cambiar imagen…") { m.pickAvatar() }
                            .buttonStyle(.bordered)
                        Button("Restaurar") { m.draft.avatar = "" }
                            .buttonStyle(.bordered)
                    }
                }
            }
        }
        .foregroundStyle(.white.opacity(0.85))
        .toggleStyle(.switch)
    }

    private var positionGrid: some View {
        let options: [(String, String, String)] = [
            ("topLeft", "arrow.up.left", "Arriba izquierda"),
            ("top", "arrow.up", "Arriba centro"),
            ("topRight", "arrow.up.right", "Arriba derecha"),
            ("left", "arrow.left", "Izquierda"),
            ("center", "circle", "Centro"),
            ("right", "arrow.right", "Derecha"),
            ("bottomLeft", "arrow.down.left", "Abajo izquierda"),
            ("bottom", "arrow.down", "Abajo centro"),
            ("bottomRight", "arrow.down.right", "Abajo derecha"),
        ]
        return HStack(spacing: 18) {
            VStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { r in
                    HStack(spacing: 8) {
                        ForEach(0..<3, id: \.self) { c in
                            let o = options[r * 3 + c]
                            Button {
                                m.draft.position = o.0
                            } label: {
                                Image(systemName: o.1)
                                    .font(.system(size: 12))
                                    .frame(width: 32, height: 26)
                                    .background(m.draft.position == o.0
                                                ? Color(nsColor: nsHex(m.draft.colorUser)).opacity(0.3)
                                                : Color.white.opacity(0.06))
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            .help(o.2)
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                positionButton("Libre (arrastra la píldora)", "hand.draw", "free")
                Text("En «Libre» se recuerda siempre la última posición.")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.3))
            }
        }
    }

    private func positionButton(_ title: String, _ icon: String, _ value: String) -> some View {
        Button {
            m.draft.position = value
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 11))
                Text(title).font(.system(size: 11))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(m.draft.position == value
                        ? Color(nsColor: nsHex(m.draft.colorUser)).opacity(0.25)
                        : Color.white.opacity(0.06))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func colorPicker(_ title: String, key: Binding<String>) -> some View {
        HStack(spacing: 10) {
            ColorPicker("", selection: Binding(
                get: { Color(hexString: key.wrappedValue) ?? .red },
                set: { key.wrappedValue = $0.hexString }
            ), supportsOpacity: false)
            .labelsHidden()
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))
        }
    }

    private var voice: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Idioma", selection: $m.draft.language) {
                Text("Español").tag("es")
                Text("Català").tag("ca")
                Text("English").tag("en")
            }
            .onChange(of: m.draft.language) { _ in m.draft.voice = "" }

            let items = Voices.all.filter { $0.lang.hasPrefix(m.draft.language + "_") }
            Picker("Voz", selection: $m.draft.voice) {
                Text("Automática").tag("")
                ForEach(items, id: \.name) { v in
                    Text("\(v.name) · \(v.lang)").tag(v.name)
                }
            }
            Labeled("Velocidad", value: $m.draft.rate, range: 120...260, format: "%.0f")
            Button("Probar voz") {
                let name = m.draft.voice.isEmpty
                    ? (Voices.pick(m.draft.language) ?? "Mónica")
                    : m.draft.voice
                m.onTestVoice?(name, m.draft.rate)
            }
            .buttonStyle(.bordered)
        }
        .foregroundStyle(.white.opacity(0.85))
    }

    private var session: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Nombre de la sesión")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.55))
            TextField("ENKI", text: $m.draft.sessionName)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .padding(8)
                .background(Color.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            Text("Así aparece en la lista de sesiones de OpenCode.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.35))
            Toggle("Guardar historial", isOn: $m.draft.historyEnabled)
            HStack {
                Text("Renovar cada \(m.draft.refreshDays) días")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.7))
                Stepper("", value: $m.draft.refreshDays, in: 1...30)
                    .labelsHidden()
            }
            Button("Borrar historial ahora") { m.onClearHistory?() }
                .buttonStyle(.bordered)
                .tint(.red)
            Text("Borra la sesión y crea otra vacía con el mismo nombre.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.35))
        }
        .foregroundStyle(.white.opacity(0.85))
        .toggleStyle(.switch)
    }

    struct PermissionItem: Identifiable {
        let id: String
        let title: String
        let detail: String
        let granted: Bool
    }

    private var permissions: some View {
        let items = permissionItems()
        return VStack(alignment: .leading, spacing: 12) {
            ForEach(items) { p in
                HStack(spacing: 10) {
                    Image(systemName: p.granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(p.granted ? .green : .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.title).font(.system(size: 13, weight: .medium))
                        Text(p.detail)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.35))
                    }
                    Spacer()
                    Button("Abrir") { openPrivacy(p.id) }
                        .buttonStyle(.bordered)
                }
            }
            Text("El micrófono se pide al hablar. El resto de permisos deben concederse en Ajustes del Sistema; tras concederlos, macOS puede pedir reiniciar la app.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.35))
                .padding(.top, 6)
        }
        .foregroundStyle(.white.opacity(0.85))
    }

    private var autonomy: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("", selection: $m.draft.autonomy) {
                Text("Completa").tag("full")
                Text("Parcial").tag("partial")
                Text("Mínima").tag("minimal")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            VStack(alignment: .leading, spacing: 8) {
                Text(autonomyTitle)
                    .font(.system(size: 13, weight: .semibold))
                Text(autonomyDetail)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Ningún nivel permite borrar datos del sistema por su cuenta: lo destructivo siempre se pregunta, igual que en OpenCode.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.35))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white.opacity(0.85))
    }

    private var autonomyTitle: String {
        switch m.draft.autonomy {
        case "minimal": return "Mínima: pregunta por todo"
        case "partial": return "Parcial: actúa en lo cotidiano, pregunta en lo serio"
        default: return "Completa: actúa dentro de lo que pides"
        }
    }

    private var autonomyDetail: String {
        switch m.draft.autonomy {
        case "minimal":
            return "Antes de cualquier acción propone el plan y pregunta. La pregunta aparece en la píldora: Enter o «Sí» para aceptar, Esc o «No» para rechazar."
        case "partial":
            return "Abre archivos, busca, resume y navega sin preguntar. Pide permiso antes de borrar, publicar, enviar o tocar repositorios y cuentas."
        default:
            return "Ejecuta directamente lo necesario para cumplir lo que pides. Aun así, lo destructivo o irreversible se pregunta."
        }
    }
}

private func Labeled(_ title: String, value: Binding<Double>,
                     range: ClosedRange<Double>, format: String) -> some View {
    HStack(spacing: 12) {
        Text(title)
            .font(.system(size: 12))
            .frame(width: 150, alignment: .leading)
        Slider(value: value, in: range)
        Text(String(format: format, value.wrappedValue))
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(.white.opacity(0.45))
            .frame(width: 42, alignment: .trailing)
    }
    .foregroundStyle(.white.opacity(0.7))
}

// MARK: - Permisos

func permissionItems() -> [SettingsView.PermissionItem] {
    let mic = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    let access = AXIsProcessTrusted()
    let screen = CGPreflightScreenCaptureAccess()
    let disk: Bool = {
        let probe = NSHomeDirectory() + "/Library/Safari"
        return (try? FileManager.default.contentsOfDirectory(atPath: probe)) != nil
    }()
    return [
        .init(id: "micro", title: "Micrófono", detail: mic ? "Concedido" : "Se pedirá al hablar",
              granted: mic),
        .init(id: "access", title: "Accesibilidad", detail: access ? "Concedido (atajo ⌃fn)" : "Necesario para el atajo global",
              granted: access),
        .init(id: "screen", title: "Grabación de pantalla", detail: screen ? "Concedido (señalar en pantalla)" : "Necesario para señalar elementos",
              granted: screen),
        .init(id: "disk", title: "Acceso total al disco", detail: disk ? "Concedido (índice completo)" : "Añade Enki.app en Ajustes del Sistema para ver iCloud y todo tu disco",
              granted: disk),
        .init(id: "automation", title: "Automatización", detail: "Se pedirá la primera vez que se controle otra app",
              granted: true),
    ]
}

func openPrivacy(_ id: String) {
    let map = ["micro": "Privacy_Microphone", "access": "Privacy_Accessibility",
               "screen": "Privacy_ScreenCapture", "disk": "Privacy_AllFiles",
               "automation": "Privacy_Automation"]
    guard let key = map[id],
          let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(key)") else { return }
    NSWorkspace.shared.open(url)
}

// MARK: - Ventana

final class SurfacePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class SurfaceController {
    let model = SurfaceModel()
    private let panel: SurfacePanel
    private var previous: NSRunningApplication?
    private var sinks: [Any] = []
    private(set) var visible = false

    init() {
        panel = SurfacePanel(contentRect: NSRect(x: 0, y: 0, width: 640, height: 120),
                             styleMask: [.borderless, .fullSizeContentView],
                             backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.alphaValue = 0

        let host = NSHostingView(rootView: SurfaceView(m: model))
        host.autoresizingMask = [.width, .height]
        panel.contentView = host

        sinks.append(model.$expanded.receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.fit() })
        sinks.append(model.$mode.receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.fit() })
    }

    var shown: Bool { visible }

    func show(_ mode: SurfaceMode, cfg: Config) {
        previous = NSWorkspace.shared.frontmostApplication
        model.open(mode, cfg: cfg)
        Log.write("superficie: mostrar \(mode.rawValue)")
        fit(force: true)
        place()
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.makeKey()
        NSApp.activate(ignoringOtherApps: true)
        visible = true
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            panel.animator().alphaValue = 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.fit(force: true)
            self?.focusField()
        }
    }

    func refresh(cfg: Config) {
        model.cfg = cfg
        if mode() == .settings { model.draft = cfg }
    }

    private func mode() -> SurfaceMode { model.mode }

    func hide(restoreFocus: Bool = true) {
        guard visible else { return }
        Log.write("superficie: ocultar")
        visible = false
        model.focus = false
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            self?.panel.orderOut(nil)
        }
        if restoreFocus, let app = previous, app != NSRunningApplication.current {
            app.activate(options: [])
        }
        previous = nil
    }

    func push(text: String) { model.push(text: text) }
    func push(sentence: String) { model.push(sentence: sentence) }
    func phase(_ p: Phase) { model.phase = p }

    func setQuery(_ q: String) {
        model.query = q
        model.searchNow()
        focusField()
    }

    /// Reabre sobre un archivo concreto (resultado de una pregunta por voz).
    func presentResult(_ url: URL, cfg: Config) {
        if !visible {
            previous = NSWorkspace.shared.frontmostApplication
            model.open(.search, cfg: cfg)
            fit(force: true)
            place()
            panel.orderFrontRegardless()
            panel.makeKey()
            NSApp.activate(ignoringOtherApps: true)
            visible = true
            panel.alphaValue = 1
            self.focusField()
        }
        model.previewURL = url
        model.expanded = true
    }

    func presentConfirm(cfg: Config) {
        if !visible {
            previous = NSWorkspace.shared.frontmostApplication
            model.open(.search, cfg: cfg)
            fit(force: true)
            place()
            panel.orderFrontRegardless()
            panel.makeKey()
            NSApp.activate(ignoringOtherApps: true)
            visible = true
            panel.alphaValue = 1
            self.focusField()
        }
        model.expanded = true
    }

    private func activeScreen() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.screens.first ?? NSScreen.main!
    }

    private func fit(force: Bool = false) {
        guard visible || force else { return }
        let vis = activeScreen().visibleFrame
        var size: NSSize
        if model.mode == .settings {
            size = NSSize(width: min(900, vis.width - 80), height: min(660, vis.height - 80))
        } else if model.expanded || !model.answer.isEmpty || model.phase != .idle {
            size = NSSize(width: min(880, vis.width - 80), height: min(620, vis.height - 80))
        } else {
            size = NSSize(width: min(640, vis.width - 80), height: 144)
        }
        var f = panel.frame
        f.size = size
        f.origin = NSPoint(x: vis.midX - size.width / 2,
                           y: vis.midY - size.height / 2 + 40)
        f.origin.x = min(max(f.origin.x, vis.minX + 8), vis.maxX - size.width - 8)
        f.origin.y = min(max(f.origin.y, vis.minY + 8), vis.maxY - size.height - 8)
        guard f != panel.frame else { return }
        if force {
            panel.setFrame(f, display: true)
        } else {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                panel.animator().setFrame(f, display: true)
            }
        }
    }

    private func place() {
        let vis = activeScreen().visibleFrame
        let s = panel.frame.size
        var origin = NSPoint(x: vis.midX - s.width / 2, y: vis.midY - s.height / 2 + 40)
        origin.x = min(max(origin.x, vis.minX + 8), vis.maxX - s.width - 8)
        origin.y = min(max(origin.y, vis.minY + 8), vis.maxY - s.height - 8)
        panel.setFrameOrigin(origin)
    }

    /// El campo de texto no existe hasta que la vista se monta: se busca al final.
    private func focusField() {
        panel.makeKey()
        NSApp.activate(ignoringOtherApps: true)
        guard let field = firstTextField(panel.contentView) else { return }
        panel.makeFirstResponder(field)
    }

    private func firstTextField(_ view: NSView?) -> NSTextField? {
        guard let view else { return nil }
        if let f = view as? NSTextField, f.isEditable { return f }
        for sub in view.subviews {
            if let f = firstTextField(sub) { return f }
        }
        return nil
    }
}
