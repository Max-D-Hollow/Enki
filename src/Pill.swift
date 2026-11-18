import AppKit

enum Phase: String {
    case idle, listening, transcribing, thinking, speaking, error
}

/// Píldora compacta: cristal oscuro, borde rojo, avatar sin marco y onda de voz.
final class PillView: NSView {
    var phase: Phase = .idle {
        didSet { needsDisplay = true }
    }
    var waveColor = NSColor.systemRed
    var accentColor = NSColor(calibratedRed: 0.2, green: 0.88, blue: 0.48, alpha: 1)
    /// Borde y halo: color y opacidad propios, independientes de la onda.
    var borderColor = NSColor.systemRed
    var borderAlpha: CGFloat = 1
    var levels = [Float](repeating: 0, count: 26)
    var frameIndex = 0
    var avatar: NSImage?
    var errorFlash = false
    /// Opacidad del fondo (solo el fondo; avatar, onda y botones van siempre a plena).
    var backgroundAlpha: CGFloat = 1
    /// Escala 0.6 – 1.5: la ventana crece y el dibujo se escala con ella.
    var scale: CGFloat = 1 {
        didSet { needsDisplay = true }
    }
    var onDragEnd: ((NSPoint) -> Void)?
    var onPencil: (() -> Void)?
    var onTap: (() -> Void)?
    var onMic: (() -> Void)?
    var onStop: (() -> Void)?
    var onGear: (() -> Void)?
    var onExpand: (() -> Void)?
    var onClose: (() -> Void)?
    /// Modo dibujo activo (el lápiz se enciende).
    var drawing = false {
        didSet { needsDisplay = true }
    }

    let columns = 26
    let baseSize = NSSize(width: 600, height: 88)

    private var dragStart: NSPoint?
    private var downPoint: NSPoint?
    private var pressed: Control?
    private var hovered: Control?
    private var hoverWave = false
    private var moved = false
    private var tracking: NSTrackingArea?

    private enum Control: CaseIterable {
        case avatar, mic, stop, pencil, gear, expand, close
    }

    private var controlSize: CGFloat { 30 }

    private func rect(_ c: Control) -> NSRect {
        let y = (baseSize.height - controlSize) / 2
        let gap: CGFloat = 6
        let right = baseSize.width - 18 - controlSize
        let step = controlSize + gap
        switch c {
        case .avatar:
            return NSRect(x: 16, y: (baseSize.height - 60) / 2, width: 60, height: 60)
        case .close:  return NSRect(x: right, y: y, width: controlSize, height: controlSize)
        case .expand: return NSRect(x: right - step, y: y, width: controlSize, height: controlSize)
        case .gear:   return NSRect(x: right - step * 2, y: y, width: controlSize, height: controlSize)
        case .pencil: return NSRect(x: right - step * 3, y: y, width: controlSize, height: controlSize)
        case .stop:   return NSRect(x: right - step * 4, y: y, width: controlSize, height: controlSize)
        case .mic:    return NSRect(x: right - step * 5, y: y, width: controlSize, height: controlSize)
        }
    }

    /// Misma zona que el campo de texto de la superficie: es lo que abre el modo texto.
    private var waveRect: NSRect {
        NSRect(x: 118, y: 12, width: rect(.mic).minX - 12 - 118,
               height: baseSize.height - 24)
    }

    /// Punto del ratón en la geometría de referencia.
    private func basePoint(_ event: NSEvent) -> NSPoint {
        let p = convert(event.locationInWindow, from: nil)
        return NSPoint(x: p.x / scale, y: p.y / scale)
    }

    private func scaled(_ r: NSRect) -> NSRect {
        NSRect(x: r.minX * scale, y: r.minY * scale,
               width: r.width * scale, height: r.height * scale)
    }

    override var isFlipped: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func push(_ level: Float) {
        levels.removeFirst()
        levels.append(max(0, min(1, level)))
    }

    func setLevels(_ v: [Float]) {
        levels = Array(v.suffix(columns))
        while levels.count < columns { levels.insert(0, at: 0) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.scaleBy(x: scale, y: scale)

        let pill = NSBezierPath(roundedRect: NSRect(origin: .zero, size: baseSize).insetBy(dx: 1, dy: 1),
                                xRadius: 26, yRadius: 26)

        // Mismo cristal que la superficie: oscuro, sin tinte de fondo.
        let top = NSColor(calibratedWhite: 0, alpha: 0.28 * backgroundAlpha)
        let bottom = NSColor(calibratedWhite: 0, alpha: 0.48 * backgroundAlpha)
        if let grad = NSGradient(starting: top, ending: bottom) {
            grad.draw(in: pill, angle: -90)
        } else {
            top.setFill()
            pill.fill()
        }

        // Halo y borde: color propio, opacidad propia y posibilidad de apagarlos.
        let edge = errorFlash ? NSColor.systemRed : borderColor
        let edgeAlpha = errorFlash ? max(borderAlpha, 0.55) : borderAlpha
        if edgeAlpha > 0 {
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 18, color: edge.withAlphaComponent(0.5 * edgeAlpha).cgColor)
            edge.withAlphaComponent(0.55 * edgeAlpha).setStroke()
            pill.lineWidth = 1.2
            pill.stroke()
            ctx.restoreGState()
        }

        drawAvatar()
        drawSearch()
        if hoverWave { drawWaveHover() }
        drawWave()
        drawControls()
        ctx.restoreGState()
    }

    /// Misma lupa que la superficie, para que la zona se lea como el campo de texto.
    private func drawSearch() {
        let r = NSRect(x: 90, y: (baseSize.height - 18) / 2, width: 18, height: 18)
        drawSymbol("magnifyingglass", in: r, color: NSColor.white.withAlphaComponent(0.35))
    }

    private func drawWaveHover() {
        NSColor.white.withAlphaComponent(0.05).setFill()
        NSBezierPath(roundedRect: waveRect, xRadius: 10, yRadius: 10).fill()
    }

    /// Avatar escalado, sin recorte circular ni marco: un PNG transparente entra limpio.
    private func drawAvatar() {
        let box = rect(.avatar)
        guard let img = avatar, img.size.width > 0, img.size.height > 0 else { return }
        let ratio = min(box.width / img.size.width, box.height / img.size.height)
        let w = img.size.width * ratio
        let hh = img.size.height * ratio
        let r = NSRect(x: box.midX - w / 2, y: box.midY - hh / 2, width: w, height: hh)
        NSGraphicsContext.current?.imageInterpolation = .high
        img.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1)
    }

    private func drawWave() {
        let area = waveRect
        let midY = area.midY
        let gap = area.width / CGFloat(columns)
        let barW = max(3, gap * 0.42)
        let radius = barW / 2

        var values = levels
        var tint = waveColor
        switch phase {
        case .thinking:
            tint = accentColor
            values = (0..<columns).map { i in
                let t = Double(i) * 0.42 - Double(frameIndex) * 0.16
                return Float(0.18 + 0.45 * (0.5 + 0.5 * sin(t)))
            }
        case .transcribing:
            tint = accentColor
            values = levels.map { $0 * 0.55 }
        case .idle, .error:
            values = levels.map { _ in 0.05 }
        default:
            break
        }

        for c in 0..<columns {
            let a = CGFloat(max(0, min(1, values[c])))
            let cx = area.minX + gap * (CGFloat(c) + 0.5)
            let bh = max(barW, 6 + a * 34)
            let r = NSRect(x: cx - barW / 2, y: midY - bh / 2, width: barW, height: bh)
            let alpha: CGFloat = phase == .idle ? 0.22 : (0.35 + a * 0.65)
            tint.withAlphaComponent(alpha).setFill()
            NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
        }
    }

    private func drawControls() {
        for control in Control.allCases where control != .avatar {
            let r = rect(control)
            if hovered == control || pressed == control {
                NSColor.white.withAlphaComponent(pressed == control ? 0.16 : 0.08).setFill()
                NSBezierPath(ovalIn: r.insetBy(dx: 2, dy: 2)).fill()
            }
            switch control {
            case .stop:
                let side: CGFloat = 10
                let sq = NSRect(x: r.midX - side / 2, y: r.midY - side / 2, width: side, height: side)
                NSColor.white.withAlphaComponent(hovered == control ? 0.95 : 0.7).setFill()
                NSBezierPath(roundedRect: sq, xRadius: 2.5, yRadius: 2.5).fill()
            case .mic:
                let name = phase == .listening ? "mic.fill" : "mic"
                let tint = phase == .listening ? waveColor : NSColor.white.withAlphaComponent(0.6)
                drawSymbol(name, in: r, color: tint)
            case .pencil:
                let tint = drawing ? waveColor : NSColor.white.withAlphaComponent(0.6)
                drawSymbol("pencil", in: r, color: tint)
            case .gear:
                drawSymbol("gearshape", in: r, color: NSColor.white.withAlphaComponent(0.6))
            case .expand:
                drawSymbol("chevron.up", in: r, color: NSColor.white.withAlphaComponent(0.6))
            case .close:
                drawSymbol("xmark", in: r, color: NSColor.white.withAlphaComponent(0.6))
            case .avatar:
                break
            }
        }
    }

    private func drawSymbol(_ name: String, in r: NSRect, color: NSColor) {
        guard let icon = PillView.symbol(name, size: 13, color: color) else { return }
        let s = icon.size
        icon.draw(in: NSRect(x: r.midX - s.width / 2, y: r.midY - s.height / 2,
                             width: s.width, height: s.height))
    }

    /// SF Symbol teñido a un color, para no depender de glifos de texto.
    static func symbol(_ name: String, size: CGFloat, color: NSColor) -> NSImage? {
        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil),
              let img = base.withSymbolConfiguration(
                NSImage.SymbolConfiguration(pointSize: size, weight: .regular)) else { return nil }
        let out = NSImage(size: img.size)
        out.lockFocus()
        img.draw(in: NSRect(origin: .zero, size: img.size))
        color.set()
        NSRect(origin: .zero, size: img.size).fill(using: .sourceAtop)
        out.unlockFocus()
        out.isTemplate = false
        return out
    }

    // MARK: ratón

    private func control(at p: NSPoint) -> Control? {
        Control.allCases.first { rect($0).contains(p) }
    }

    override func mouseDown(with event: NSEvent) {
        let point = basePoint(event)
        downPoint = point
        moved = false
        if let c = control(at: point) {
            pressed = c
            needsDisplay = true
            return
        }
        dragStart = NSEvent.mouseLocation
    }

    override func mouseDragged(with event: NSEvent) {
        guard pressed == nil, let start = dragStart, let win = window else { return }
        let now = NSEvent.mouseLocation
        moved = true
        win.setFrameOrigin(NSPoint(x: win.frame.origin.x + (now.x - start.x),
                                   y: win.frame.origin.y + (now.y - start.y)))
        dragStart = now
    }

    override func mouseUp(with event: NSEvent) {
        let point = basePoint(event)
        defer {
            pressed = nil
            dragStart = nil
            downPoint = nil
            needsDisplay = true
        }
        if let c = pressed {
            guard rect(c).contains(point) else { return }
            switch c {
            case .avatar, .gear: onGear?()
            case .mic: onMic?()
            case .stop: onStop?()
            case .pencil: onPencil?()
            case .expand: onExpand?()
            case .close: onClose?()
            }
            return
        }
        if !moved {
            // Solo la onda (el hueco del texto) abre la superficie; el resto arrastra.
            if waveRect.contains(point) { onTap?() }
        } else {
            if let win = window {
                let frame = win.frame
                let mouse = NSEvent.mouseLocation
                let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
                    ?? NSScreen.main
                if let vis = screen?.visibleFrame {
                    var o = frame.origin
                    o.x = min(max(o.x, vis.minX + 8), vis.maxX - frame.width - 8)
                    o.y = min(max(o.y, vis.minY + 8), vis.maxY - frame.height - 8)
                    win.setFrameOrigin(o)
                }
                onDragEnd?(win.frame.origin)
            }
        }
    }

    override func resetCursorRects() {
        for c in Control.allCases { addCursorRect(scaled(rect(c)), cursor: .pointingHand) }
        addCursorRect(scaled(waveRect), cursor: .pointingHand)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseMoved(with event: NSEvent) {
        let p = basePoint(event)
        let h = control(at: p)
        let w = h == nil && waveRect.contains(p)
        if h != hovered || w != hoverWave {
            hovered = h
            hoverWave = w
            needsDisplay = true
        }
    }

    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }

    override func mouseExited(with event: NSEvent) {
        if hovered != nil || hoverWave {
            hovered = nil
            hoverWave = false
            needsDisplay = true
        }
    }
}

final class PillPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class PillController {
    private let window: PillPanel
    private let blurView = NSVisualEffectView()
    let view = PillView()
    private var timer: Timer?
    private var previewTimer: Timer?
    private var envelope: VoiceEnvelope?
    private var envIndex = 0
    private var currentPhase: Phase = .idle

    private let base = NSSize(width: 600, height: 88)
    private var scale: CGFloat = 1
    var size: NSSize {
        NSSize(width: (base.width * scale).rounded(), height: (base.height * scale).rounded())
    }

    init() {
        let s0 = NSSize(width: 600, height: 88)
        window = PillPanel(contentRect: NSRect(origin: .zero, size: s0),
                           styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.ignoresMouseEvents = false
        window.hidesOnDeactivate = false

        blurView.frame = NSRect(origin: .zero, size: s0)
        blurView.material = .hudWindow
        blurView.blendingMode = .behindWindow
        blurView.state = .active
        blurView.wantsLayer = true
        blurView.layer?.cornerRadius = 26
        blurView.layer?.masksToBounds = true
        blurView.autoresizingMask = [.width, .height]

        let container = NSView(frame: NSRect(origin: .zero, size: s0))
        container.addSubview(blurView)
        view.frame = NSRect(origin: .zero, size: s0)
        view.autoresizingMask = [.width, .height]
        container.addSubview(view)
        window.contentView = container

        view.avatar = NSImage(contentsOf: assetURL("avatar.png"))
        window.alphaValue = 0
    }

    private func assetURL(_ name: String) -> URL {
        if let r = Bundle.main.resourceURL {
            let u = r.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: u.path) { return u }
        }
        return Bundle.main.bundleURL
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("assets/\(name)")
    }

    private func avatarImage(_ cfg: Config) -> NSImage? {
        if !cfg.avatar.isEmpty, let img = NSImage(contentsOfFile: cfg.avatar),
           img.size.width > 0 {
            return img
        }
        return NSImage(contentsOf: assetURL("avatar.png"))
    }

    func apply(_ cfg: Config, userColor: NSColor, agentColor: NSColor) {
        style(cfg, userColor: userColor, agentColor: agentColor)
        // Un cambio de ajustes a mitad de respuesta no devuelve la onda al color de escucha.
        if currentPhase == .speaking { view.waveColor = agentColor }
        resize(cfg)
    }

    /// Fondo, escala y desenfoque. No toca el alfa de la ventana: así solo cambia el fondo.
    private func style(_ cfg: Config, userColor: NSColor, agentColor: NSColor) {
        view.waveColor = userColor
        view.accentColor = agentColor
        view.borderColor = NSColor(hexString: cfg.colorBorder) ?? userColor
        view.borderAlpha = CGFloat(cfg.borderEnabled ? max(0, min(1, cfg.borderAlpha)) : 0)
        view.avatar = avatarImage(cfg)
        view.scale = CGFloat(max(0.6, min(1.5, cfg.scale)))
        view.backgroundAlpha = cfg.transparent ? CGFloat(max(0.05, min(1, cfg.opacity))) : 1
        // El cristal es la base, igual que en la superficie; el ajuste solo lo hace tan transparente como se pida.
        blurView.isHidden = false
        blurView.alphaValue = cfg.transparent ? CGFloat(max(0, min(1, cfg.blurRadius / 40))) : 1
    }

    private func resize(_ cfg: Config) {
        scale = CGFloat(max(0.6, min(1.5, cfg.scale)))
        let s = size
        if window.frame.size != s {
            var f = window.frame
            f.size = s
            window.setFrame(f, display: true)
        }
        blurView.layer?.cornerRadius = 26
    }

    func present(_ phase: Phase, cfg: Config, userColor: NSColor, agentColor: NSColor,
                 envelope: VoiceEnvelope? = nil) {
        previewTimer?.invalidate()
        previewTimer = nil
        currentPhase = phase
        view.phase = phase
        view.errorFlash = phase == .error
        style(cfg, userColor: userColor, agentColor: agentColor)
        // Después de `style`, que vuelve a poner el color de escucha: hablar es del agente.
        view.waveColor = phase == .speaking ? agentColor : userColor
        resize(cfg)
        self.envelope = envelope
        envIndex = 0
        if phase == .idle {
            hide()
            return
        }
        place(cfg)
        window.alphaValue = 0
        window.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            window.animator().alphaValue = 1
        }
        startTimer()
    }

    /// Muestra la píldora real unos instantes con un ajuste provisional (sliders y posición).
    func preview(_ cfg: Config, userColor: NSColor, agentColor: NSColor) {
        guard currentPhase == .idle else { return }
        view.phase = .idle
        view.errorFlash = false
        view.drawing = false
        view.setLevels((0..<view.columns).map { i in
            Float(0.3 + 0.35 * sin(Double(i) * 0.55))
        })
        style(cfg, userColor: userColor, agentColor: agentColor)
        resize(cfg)
        place(cfg)
        window.alphaValue = 1
        window.orderFrontRegardless()
        previewTimer?.invalidate()
        previewTimer = Timer.scheduledTimer(withTimeInterval: 1.4, repeats: false) { [weak self] _ in
            guard let self, self.currentPhase == .idle else { return }
            self.hide()
        }
    }

    /// Nueva frase del asistente: reinicia la envolvente sin reanimar la ventana.
    func speech(_ env: VoiceEnvelope) {
        envelope = env
        envIndex = 0
        currentPhase = .speaking
        view.phase = .speaking
    }

    func hide() {
        previewTimer?.invalidate()
        previewTimer = nil
        currentPhase = .idle
        stopTimer()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.22
            window.animator().alphaValue = 0
        } completionHandler: {
            if self.window.alphaValue < 0.05 { self.window.orderOut(nil) }
        }
    }

    func push(_ level: Float) {
        guard currentPhase == .listening else { return }
        view.push(level)
    }

    private func screenFor(_ point: NSPoint) -> NSScreen? {
        NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } ?? NSScreen.main
    }

    private func place(_ cfg: Config) {
        switch cfg.position {
        case "free":
            if cfg.freeX != 0 || cfg.freeY != 0 {
                let origin = NSPoint(x: cfg.freeX, y: cfg.freeY)
                let screen = screenFor(NSPoint(x: cfg.freeX + size.width / 2, y: cfg.freeY + size.height / 2))
                if let vis = screen?.visibleFrame, vis.intersects(NSRect(origin: origin, size: size)) {
                    // Se recuerda la posición, pero nunca dentro de la barra de menús.
                    let x = min(max(origin.x, vis.minX + 8), vis.maxX - size.width - 8)
                    let y = min(max(origin.y, vis.minY + 8), vis.maxY - size.height - 8)
                    window.setFrameOrigin(NSPoint(x: x, y: y))
                    return
                }
            }
            placeCenter()
        case "topLeft", "top", "topRight", "left", "center", "right",
             "bottomLeft", "bottom", "bottomRight":
            guard let vis = NSScreen.main?.visibleFrame else { return }
            window.setFrameOrigin(anchored(cfg.position, vis))
        default:
            placeCenter()
        }
    }

    /// Sin posición libre guardada, el centro de la pantalla.
    private func placeCenter() {
        guard let vis = NSScreen.main?.visibleFrame else { return }
        window.setFrameOrigin(anchored("center", vis))
    }

    /// Posiciones fijas de la cuadrícula de ajustes, con margen en los bordes.
    private func anchored(_ position: String, _ vis: NSRect) -> NSPoint {
        let mx: CGFloat = 28
        let my: CGFloat = 32
        let p = position
        let left = vis.minX + mx
        let right = vis.maxX - size.width - mx
        let centerX = vis.midX - size.width / 2
        let bottom = vis.minY + my
        let top = vis.maxY - size.height - my
        let middleY = vis.midY - size.height / 2
        switch p {
        case "topLeft": return NSPoint(x: left, y: top)
        case "top": return NSPoint(x: centerX, y: top)
        case "topRight": return NSPoint(x: right, y: top)
        case "left": return NSPoint(x: left, y: middleY)
        case "center": return NSPoint(x: centerX, y: middleY)
        case "right": return NSPoint(x: right, y: middleY)
        case "bottomLeft": return NSPoint(x: left, y: bottom)
        case "bottomRight": return NSPoint(x: right, y: bottom)
        default: return NSPoint(x: centerX, y: bottom)
        }
    }

    private func startTimer() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.view.frameIndex += 1
            if self.currentPhase == .speaking, let env = self.envelope, !env.values.isEmpty {
                if self.envIndex < env.values.count {
                    self.view.push(env.values[self.envIndex])
                    self.envIndex += 1
                } else {
                    self.view.push(0.03)
                }
            }
            self.view.needsDisplay = true
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
}
