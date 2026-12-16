import SwiftUI
import AppKit
import Quartz
import AVFoundation
import ApplicationServices
import CoreGraphics

// MARK: - Estado de la superficie

enum SurfaceMode: String {
    case voice, search, settings
}

/// La onda tiene su propio modelo: sus 30 fps solo repintan el `Canvas` de la
/// onda, no toda la superficie. Antes cada `waveTick` invalidaba la vista
/// completa (cabecera, respuesta, lista y ajustes) 30 veces por segundo.
final class WaveModel: ObservableObject {
    static let columns = 26

    @Published var levels = [Float](repeating: 0.05, count: WaveModel.columns)
    @Published var tick = 0
    @Published var phase: Phase = .idle
    var envelope: VoiceEnvelope?
    private var envIndex = 0
    private var timer: Timer?

    func setPhase(_ p: Phase) {
        phase = p
        switch p {
        case .listening, .speaking, .thinking, .transcribing:
            start()
        case .idle, .error:
            stop()
            for i in levels.indices { levels[i] = 0.05 }
        }
    }

    func push(_ level: Float) {
        levels.removeFirst()
        levels.append(max(0, min(1, level)))
    }

    func speech(_ env: VoiceEnvelope) {
        envelope = env
        envIndex = 0
        setPhase(.speaking)
    }

    private func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.tick &+= 1
            guard self.phase == .speaking, let env = self.envelope, !env.values.isEmpty else { return }
            let v = self.envIndex < env.values.count ? env.values[self.envIndex] : 0.03
            self.envIndex += 1
            self.push(v)
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        envelope = nil
        envIndex = 0
    }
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
    @Published var focus = false
    @Published var launcher = false
    /// El lápiz está dibujando: enciende su icono en la cabecera de voz.
    @Published var drawing = false
    @Published var showConfirm = false
    @Published var previewURL: URL?
    @Published var notice = ""
    @Published var settingsTab = 0
    /// Alturas medidas por la vista: el panel crece justo lo que pide el contenido.
    @Published var answerHeight: CGFloat = 0
    /// El turno en curso es una confirmación: su resultado no vuelve a preguntar.
    var awaitingConfirm = false
    /// Último archivo elegido: se adjunta si se pregunta sin resultado seleccionado.
    var attachment: URL?
    /// Modo al que vuelve el engranaje cuando se cierran los ajustes.
    var backMode: SurfaceMode = .search
    /// Onda aislada: sus actualizaciones a 30 fps no repintan toda la superficie.
    let wave = WaveModel()

    let search = SearchManager()
    @Published var cfg = Config()

    var onSubmit: ((String, URL?) -> Void)?
    var onMic: (() -> Void)?
    var onPencil: (() -> Void)?
    var onStop: (() -> Void)?
    var onClose: (() -> Void)?
    var onOpen: ((URL) -> Void)?
    var onApply: ((Config) -> Void)?
    var onClearHistory: (() -> Void)?
    var onAvatarFile: ((URL) -> Void)?
    var onTestVoice: ((String, Double) -> Void)?
    var onWaveTap: (() -> Void)?
    var onDragEnd: (() -> Void)?

    init() {
        search.onResults = { [weak self] incoming in
            guard let self else { return }
            let previous = self.selectedResult?.url
            self.results = incoming
            if let previous, let idx = incoming.firstIndex(where: { $0.url == previous }) {
                self.selected = idx
            } else {
                self.selected = min(self.selected, max(0, incoming.count - 1))
            }
            self.updatePreview()
        }
    }

    /// La piel que se pinta: en ajustes manda el borrador, para ver los cambios al instante.
    var active: Config { mode == .settings ? draft : cfg }

    var answerVisible: Bool {
        !answer.isEmpty || !transcript.isEmpty || showConfirm || !notice.isEmpty
            || phase == .thinking
    }

    var footerVisible: Bool {
        mode == .search && (launcher || !results.isEmpty)
    }

    /// Alto exacto de la lista: filas de 44, separación de 2 y margen de 8 arriba y abajo.
    var listBoxHeight: CGFloat {
        let n = results.count
        guard n > 0 else { return 0 }
        return CGFloat(n) * 44 + CGFloat(n - 1) * 2 + 16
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
        wave.setPhase(.idle)
        launcher = false
        showConfirm = false
        previewURL = nil
        notice = ""
        focus = mode == .search
    }

    func searchNow() {
        selected = 0
        attachment = nil
        search.search(query)
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            results = []
            updatePreview()
        }
    }

    // MARK: modos de la píldora única

    /// Turno de voz nuevo: la píldora vuelve a su forma compacta y escucha.
    func prepareVoiceTurn() {
        mode = .voice
        search.reset()
        query = ""
        results = []
        selected = 0
        answer = ""
        transcript = ""
        currentSentence = ""
        previewURL = nil
        launcher = false
        showConfirm = false
        notice = ""
        focus = false
    }

    /// Clic en la onda: se sigue en la misma píldora, ya con el campo de texto.
    func enterText(clearQuery: Bool = true) {
        mode = .search
        if clearQuery {
            query = ""
            results = []
            selected = 0
            previewURL = nil
        }
        launcher = false
        focus = true
    }

    func showSettings() {
        if mode != .settings { backMode = mode }
        draft = cfg
        mode = .settings
        focus = false
        notice = ""
    }

    func leaveSettings() {
        mode = backMode
        focus = mode == .search
    }

    // MARK: onda

    func setPhase(_ p: Phase) {
        phase = p
        wave.setPhase(p)
    }

    func push(_ level: Float) {
        wave.push(level)
    }

    func speech(_ env: VoiceEnvelope) {
        phase = .speaking
        wave.speech(env)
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
        guard let r = selectedResult else {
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
        onSubmit?(q, file)
    }

    func openSelected() {
        guard let r = selectedResult else { submit(); return }
        if let url = r.url { onOpen?(url) }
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

// MARK: - Onda y arrastre de la cabecera

private struct AnswerHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// La misma onda de la antigua píldora, ahora dentro de la superficie.
private struct Waveform: View {
    @ObservedObject var wave: WaveModel
    let user: Color
    let agent: Color

    private var columns: Int { WaveModel.columns }

    var body: some View {
        Canvas { ctx, size in
            let gap = size.width / CGFloat(columns)
            let barW = max(3, gap * 0.42)
            let midY = size.height / 2
            var values = wave.levels.count == columns ? wave.levels
                : [Float](repeating: 0.05, count: columns)
            var tint = user
            var flat = false
            switch wave.phase {
            case .speaking:
                tint = agent
            case .thinking:
                tint = agent
                values = (0..<columns).map { i in
                    let t = Double(i) * 0.42 - Double(wave.tick) * 0.16
                    return Float(0.18 + 0.45 * (0.5 + 0.5 * sin(t)))
                }
            case .transcribing:
                tint = agent
                values = values.map { $0 * 0.55 }
            case .idle, .error:
                flat = true
                values = values.map { _ in 0.05 }
                if wave.phase == .error { tint = .red }
            case .listening:
                break
            }
            for c in 0..<columns {
                let a = CGFloat(max(0, min(1, values[c])))
                let h = max(barW, 6 + a * 34)
                let r = CGRect(x: gap * (CGFloat(c) + 0.5) - barW / 2,
                               y: midY - h / 2, width: barW, height: h)
                let alpha: CGFloat = flat ? 0.22 : (0.35 + a * 0.65)
                ctx.fill(Path(roundedRect: r, cornerRadius: barW / 2),
                         with: .color(tint.opacity(alpha)))
            }
        }
    }
}

/// Zona de arrastre de la cabecera: mueve la ventana y, si no se movió, hace clic.
private struct HeaderDrag: NSViewRepresentable {
    var onClick: (() -> Void)?
    var onEnd: (() -> Void)?

    func makeNSView(context: Context) -> DragView {
        let v = DragView()
        v.onClick = onClick
        v.onEnd = onEnd
        return v
    }

    func updateNSView(_ v: DragView, context: Context) {
        v.onClick = onClick
        v.onEnd = onEnd
    }

    final class DragView: NSView {
        var onClick: (() -> Void)?
        var onEnd: (() -> Void)?
        private var start: NSPoint?
        private var moved = false

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            start = NSEvent.mouseLocation
            moved = false
        }

        override func mouseDragged(with event: NSEvent) {
            guard let s = start, let w = window else { return }
            let now = NSEvent.mouseLocation
            if !moved, hypot(now.x - s.x, now.y - s.y) < 2 { return }
            moved = true
            w.setFrameOrigin(NSPoint(x: w.frame.origin.x + now.x - s.x,
                                     y: w.frame.origin.y + now.y - s.y))
            start = now
        }

        override func mouseUp(with event: NSEvent) {
            defer { start = nil; moved = false }
            if moved { onEnd?() } else { onClick?() }
        }
    }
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
    private var skin: Config { m.active }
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
        .onPreferenceChange(AnswerHeightKey.self) { h in
            DispatchQueue.main.async { m.answerHeight = h }
        }
        .onExitCommand { m.close() }
    }

    private var header: some View {
        HStack(spacing: 14) {
            AvatarView(path: skin.avatar) {
                m.mode == .settings ? m.leaveSettings() : m.showSettings()
            }
            if m.mode == .settings {
                HStack {
                    Text("Ajustes")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                    Spacer()
                }
                .frame(height: 76)
                .overlay(HeaderDrag(onEnd: { m.onDragEnd?() }))
            } else if m.mode == .voice {
                // La onda ocupa el hueco del texto: es la misma píldora, sin campo.
                Waveform(wave: m.wave,
                         user: Color(nsColor: nsHex(skin.colorUser)),
                         agent: Color(nsColor: nsHex(skin.colorAgent)))
                    .frame(height: 44)
                    .overlay(HeaderDrag(onClick: { m.onWaveTap?() },
                                        onEnd: { m.onDragEnd?() }))
                    .help("Cambiar a texto")
            } else {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.35))
                    .frame(width: 24, height: 44)
                    .overlay(HeaderDrag(onEnd: { m.onDragEnd?() }))
                    .help("Arrastra para mover la píldora")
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
            IconButton(m.phase == .listening ? "mic.fill" : "mic",
                       tip: m.phase == .listening ? "Terminar de escuchar" : "Hablar",
                       active: m.phase == .listening, tint: accent) { m.onMic?() }
            IconButton("square.fill", tip: "Abortar y cerrar") { m.stop() }
            if m.mode == .voice {
                IconButton("pencil",
                           tip: m.drawing ? "Lápiz: soltar el ratón" : "Dibujar en pantalla",
                           active: m.drawing, tint: accent) { m.onPencil?() }
            }
            IconButton("gearshape",
                       tip: m.mode == .settings ? "Volver" : "Ajustes",
                       active: m.mode == .settings, tint: accent) {
                m.mode == .settings ? m.leaveSettings() : m.showSettings()
            }
        }
    }

    private var resultsArea: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                if m.answerVisible {
                    answerCard
                }
                if m.launcher {
                    launcherGrid
                } else {
                    resultList
                }
                if m.footerVisible {
                    footer
                }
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
                VStack(spacing: 2) {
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
        .background(GeometryReader { g in
            Color.clear.preference(key: AnswerHeightKey.self, value: g.size.height)
        })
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
    var active = false
    var tint: Color?
    let action: () -> Void

    init(_ name: String, tip: String, active: Bool = false, tint: Color? = nil,
         action: @escaping () -> Void) {
        self.name = name
        self.tip = tip
        self.active = active
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(active ? (tint ?? .white) : .white.opacity(0.6))
                .frame(width: 30, height: 30)
                .background(Color.white.opacity(active ? 0.12 : 0.06))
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
                Image(systemName: "doc")
                    .font(.system(size: 16))
                    .foregroundStyle(accent)
                    .frame(width: 26, height: 26)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(row.title)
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
    }

    private var appearance: some View {
        VStack(alignment: .leading, spacing: 14) {
            Group {
                Toggle("Cristal (transparente y desenfocado)", isOn: $m.draft.transparent)
                Labeled("Opacidad del fondo", value: $m.draft.opacity, range: 0.05...1, format: "%.2f")
                Labeled("Desenfoque", value: $m.draft.blurRadius, range: 0...40, format: "%.0f")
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
    /// Pantalla donde se abrió: crece y se mueve ahí aunque el ratón vaya a otra.
    private var screen: NSScreen?
    private var sinks: [Any] = []
    private var monitors: [Any] = []
    private var fitWork: DispatchWorkItem?
    private(set) var visible = false
    /// Clic fuera: se desactiva mientras se dibuja con el lápiz.
    var outsideCloseAllowed: (() -> Bool)?
    /// Nueva posición tras arrastrar la cabecera (la guarda la app).
    var onMoved: ((NSPoint) -> Void)?

    init() {
        panel = SurfacePanel(contentRect: NSRect(x: 0, y: 0, width: 640, height: 105),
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

        for trigger in [model.$mode.map { _ in () }.eraseToAnyPublisher(),
                        model.$previewURL.map { _ in () }.eraseToAnyPublisher(),
                        model.$results.map { _ in () }.eraseToAnyPublisher(),
                        model.$launcher.map { _ in () }.eraseToAnyPublisher(),
                        model.$phase.map { _ in () }.eraseToAnyPublisher(),
                        model.$answerHeight.map { _ in () }.eraseToAnyPublisher()] {
            sinks.append(trigger.receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.scheduleFit() })
        }
        sinks.append(model.$draft.receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.visible, self.model.mode == .settings else { return }
                self.fit()
                self.place(cfg: self.model.active)
            })

        model.onDragEnd = { [weak self] in self?.finishDrag() }
        installMonitors()
    }

    var shown: Bool { visible }

    func show(_ mode: SurfaceMode, cfg: Config) {
        previous = NSWorkspace.shared.frontmostApplication
        screen = screenUnderMouse()
        model.open(mode, cfg: cfg)
        Log.write("superficie: mostrar \(mode.rawValue)")
        fit(force: true)
        place(cfg: cfg)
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
        if model.mode == .settings { model.draft = cfg }
        guard visible else { return }
        fit()
        place(cfg: cfg)
    }

    func hide(restoreFocus: Bool = true) {
        guard visible else { return }
        Log.write("superficie: ocultar")
        visible = false
        screen = nil
        model.focus = false
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            self?.panel.orderOut(nil)
        }
        // Solo dejamos el foco donde estaba si nadie lo ha tomado ya (clic fuera).
        if restoreFocus, let app = previous, app != NSRunningApplication.current,
           NSWorkspace.shared.frontmostApplication == NSRunningApplication.current {
            app.activate(options: [])
        }
        previous = nil
    }

    func push(text: String) { model.push(text: text) }
    func push(sentence: String) { model.push(sentence: sentence) }
    func phase(_ p: Phase) { model.setPhase(p) }
    func pushLevel(_ level: Float) { model.push(level) }
    func speech(_ env: VoiceEnvelope) { model.speech(env) }

    func setQuery(_ q: String) {
        model.query = q
        model.searchNow()
        focusField()
    }

    /// Misma píldora, ahora con el campo de texto.
    func textMode() {
        model.enterText()
        fit()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            self.fit()
            self.focusField()
        }
    }

    /// Reabre sobre un archivo concreto (resultado de una pregunta por voz).
    func presentResult(_ url: URL, cfg: Config) {
        if !visible { show(.search, cfg: cfg) }
        model.previewURL = url
    }

    func presentConfirm(cfg: Config) {
        if !visible { show(.search, cfg: cfg) }
    }

    private func activeScreen() -> NSScreen {
        screen ?? screenUnderMouse()
    }

    private func screenUnderMouse() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.screens.first ?? NSScreen.main!
    }

    /// Alto justo: cabecera + lo que mida el contenido, con un máximo de pantalla.
    private func desiredSize() -> NSSize {
        let vis = activeScreen().visibleFrame
        let maxW = max(320, vis.width - 40)
        let maxH = max(200, vis.height - 60)
        if model.mode == .settings {
            return NSSize(width: min(900, maxW), height: min(660, maxH))
        }
        let wide = model.previewURL != nil
        var h: CGFloat = 28 + 77
        if model.answerVisible { h += model.answerHeight }
        h += model.mode == .search && model.launcher ? 344 : model.listBoxHeight
        if model.footerVisible { h += 34 }
        if model.previewURL != nil { h = max(h, 430) }
        return NSSize(width: min(wide ? 880 : 640, maxW),
                      height: min(max(h, 105), maxH))
    }

    /// Varios cambios del modelo llegan en el mismo ciclo (texto, fase, altura).
    /// Un solo `fit` por ciclo evita encadenar animaciones de tamaño.
    private func scheduleFit() {
        fitWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.fit() }
        fitWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02, execute: w)
    }

    private func fit(force: Bool = false) {
        guard visible || force else { return }
        let size = desiredSize()
        if force {
            // Al abrir manda la posición configurada, no el tamaño anterior.
            var f = panel.frame
            f.size = size
            panel.setFrame(f, display: true)
            place(cfg: model.active)
            return
        }
        let vis = activeScreen().visibleFrame
        let old = panel.frame
        var f = old
        // El panel crece sin saltar: se queda fijo el borde que marca la posición.
        let pos = model.active.position
        switch pos {
        case "bottomLeft", "bottom", "bottomRight":
            f.origin.y = old.minY
            f.origin.x = old.midX - size.width / 2
        case "left", "right", "center":
            f.origin.y = old.midY - size.height / 2
            f.origin.x = old.midX - size.width / 2
        default: // presets superiores y posición libre: el borde superior no se mueve
            f.origin.y = old.maxY - size.height
            f.origin.x = pos == "free" ? old.minX : old.midX - size.width / 2
        }
        f.size = size
        f.origin.x = min(max(f.origin.x, vis.minX + 8), vis.maxX - size.width - 8)
        f.origin.y = min(max(f.origin.y, vis.minY + 8), vis.maxY - size.height - 8)
        guard f != panel.frame else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            panel.animator().setFrame(f, display: true)
        }
    }

    /// La misma posición configurada vale para voz, texto y ajustes.
    private func place(cfg: Config) {
        let vis = activeScreen().visibleFrame
        let s = panel.frame.size
        var origin: NSPoint
        if cfg.position == "free", cfg.freeX != 0 || cfg.freeY != 0 {
            origin = NSPoint(x: cfg.freeX, y: cfg.freeY)
        } else if ["topLeft", "top", "topRight", "left", "center", "right",
                   "bottomLeft", "bottom", "bottomRight"].contains(cfg.position) {
            origin = anchored(cfg.position, vis, size: s)
        } else {
            origin = anchored("center", vis, size: s)
        }
        origin.x = min(max(origin.x, vis.minX + 8), vis.maxX - s.width - 8)
        origin.y = min(max(origin.y, vis.minY + 8), vis.maxY - s.height - 8)
        panel.setFrameOrigin(origin)
    }

    private func anchored(_ position: String, _ vis: NSRect, size: NSSize) -> NSPoint {
        let mx: CGFloat = 28
        let my: CGFloat = 32
        let left = vis.minX + mx
        let right = vis.maxX - size.width - mx
        let centerX = vis.midX - size.width / 2
        let bottom = vis.minY + my
        let top = vis.maxY - size.height - my
        let middleY = vis.midY - size.height / 2
        switch position {
        case "topLeft": return NSPoint(x: left, y: top)
        case "top": return NSPoint(x: centerX, y: top)
        case "topRight": return NSPoint(x: right, y: top)
        case "left": return NSPoint(x: left, y: middleY)
        case "center": return NSPoint(x: centerX, y: middleY)
        case "right": return NSPoint(x: right, y: middleY)
        case "bottomLeft": return NSPoint(x: left, y: bottom)
        case "bottom": return NSPoint(x: centerX, y: bottom)
        case "bottomRight": return NSPoint(x: right, y: bottom)
        default: return NSPoint(x: centerX, y: bottom)
        }
    }

    /// Suelta del arrastre: nunca deja la píldora fuera de la pantalla.
    private func finishDrag() {
        let mid = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        if let target = NSScreen.screens.first(where: { NSMouseInRect(mid, $0.frame, false) }) {
            screen = target
        }
        let vis = activeScreen().visibleFrame
        let f = panel.frame
        var o = f.origin
        o.x = min(max(o.x, vis.minX + 8), vis.maxX - f.width - 8)
        o.y = min(max(o.y, vis.minY + 8), vis.maxY - f.height - 8)
        if o != f.origin { panel.setFrameOrigin(o) }
        onMoved?(panel.frame.origin)
    }

    /// Clic fuera cierra; el lápiz y las ventanas propias (color, avisos) no cuentan.
    private func installMonitors() {
        if let m = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown],
            handler: { [weak self] _ in self?.outsideClick() }) {
            monitors.append(m)
        }
        if let m = NSEvent.addLocalMonitorForEvents(
            matching: [.keyDown],
            handler: { [weak self] e in
                guard let self, self.visible, e.keyCode == 53,
                      NSApp.modalWindow == nil else { return e }
                self.model.close()
                return nil
            }) {
            monitors.append(m)
        }
    }

    private func outsideClick() {
        guard visible, outsideCloseAllowed?() ?? true else { return }
        let p = NSEvent.mouseLocation
        guard !panel.frame.contains(p) else { return }
        Log.write("clic fuera: cerrar en \(Int(p.x)),\(Int(p.y)) panel \(panel.frame)")
        DispatchQueue.main.async { [weak self] in
            guard let self, self.visible else { return }
            self.model.close()
        }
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
