import AppKit
import AVFoundation
import ApplicationServices
import SwiftUI

/// Estado detectado de dependencias externas.
struct DepStatus {
    var hasOpenCode: Bool
    var hasWhisper: Bool
    var hasSox: Bool
    var hasModel: Bool
}

final class OnboardingModel: ObservableObject {
    @Published var step: Int = 0
    @Published var depStatus = DepStatus(hasOpenCode: false, hasWhisper: false, hasSox: false, hasModel: false)
    @Published var checking = false
    @Published var message = ""
    @Published var agentName = "ENKI"
    @Published var sessionName = "Enki"
    @Published var autonomy = "full"
    @Published var language = "es"

    func refreshDeps(paths: Paths) {
        checking = true
        DispatchQueue.global(qos: .userInitiated).async {
            let oc = Tools.opencode != nil
            let wh = Tools.whisper != nil
            let sox = Tools.sox != nil
            let modelPath = paths.modelURL(Config()).path
            let hasModel = FileManager.default.fileExists(atPath: modelPath)
            DispatchQueue.main.async {
                self.depStatus = DepStatus(hasOpenCode: oc, hasWhisper: wh, hasSox: sox, hasModel: hasModel)
                self.checking = false
            }
        }
    }
}

struct OnboardingView: View {
    @ObservedObject var model: OnboardingModel
    var onFinish: () -> Void
    var onOpenPrivacy: (String) -> Void
    var paths: Paths

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.08, green: 0.08, blue: 0.10), Color(red: 0.12, green: 0.12, blue: 0.14)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 20) {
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
                        Text("Configuración inicial")
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    Spacer()
                }
                Divider().overlay(Color.white.opacity(0.15))

                if model.step == 0 {
                    depsStep
                } else if model.step == 1 {
                    permsStep
                } else if model.step == 2 {
                    agentStep
                } else if model.step == 3 {
                    prefsStep
                } else {
                    doneStep
                }

                Spacer()
                HStack {
                    if model.step > 0 {
                        Button("Atrás") { model.step -= 1 }
                            .buttonStyle(.bordered)
                    }
                    Spacer()
                    if model.step < 4 {
                        Button(model.step == 3 ? "Finalizar" : "Continuar") {
                            if model.step == 3 { onFinish() }
                            else { model.step += 1 }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(red: 0.21, green: 0.88, blue: 0.48))
                    } else {
                        Button("Empezar a usar Enki") { onFinish() }
                            .buttonStyle(.borderedProminent)
                            .tint(Color(red: 0.21, green: 0.88, blue: 0.48))
                    }
                }
            }
            .padding(28)
            .frame(width: 640, height: 520)
        }
    }

    private var depsStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Dependencias")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
            Text("Enki necesita estas herramientas para funcionar al 100%. Si falta alguna, instálala y pulsa “Comprobar de nuevo”.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))

            Group {
                depRow("OpenCode (opencode)", ok: model.depStatus.hasOpenCode, hint: "brew install opencode  (o desde opencode.ai)")
                depRow("whisper-cli", ok: model.depStatus.hasWhisper, hint: "brew install whisper-cpp  (proporciona whisper-cli)")
                depRow("sox", ok: model.depStatus.hasSox, hint: "brew install sox  (opcional pero recomendado)")
                depRow("Modelo Whisper", ok: model.depStatus.hasModel, hint: "Descarga ggml-small-q5_1.bin en ~/Library/Application Support/Enki/models/")
            }

            HStack {
                Button(model.checking ? "Comprobando…" : "Comprobar de nuevo") {
                    model.refreshDeps(paths: paths)
                }
                .disabled(model.checking)
                if model.depStatus.hasOpenCode && model.depStatus.hasWhisper && model.depStatus.hasModel {
                    Label("Listo para continuar", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.system(size: 12))
                }
            }
        }
    }

    private func depRow(_ title: String, ok: Bool, hint: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle")
                .foregroundStyle(ok ? .green : .orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.white)
                Text(hint).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            }
        }
    }

    private var permsStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Permisos de macOS")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
            Text("Enki necesita estos permisos para dictar, usar atajos globales y señalar en pantalla.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))

            VStack(alignment: .leading, spacing: 10) {
                permRow("Micrófono", desc: "Dictado por voz.") {
                    AVCaptureDevice.requestAccess(for: .audio) { _ in
                        DispatchQueue.main.async { self.model.message = "Permiso de micrófono actualizado." }
                    }
                }
                permRow("Accesibilidad", desc: "Atajos ⌃fn y ⇧⌃fn.") {
                    let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                    _ = AXIsProcessTrustedWithOptions(opts)
                }
                permRow("Grabación de pantalla", desc: "Señalar y leer texto en pantalla.") {
                    _ = CGRequestScreenCaptureAccess()
                }
            }
            Text("Tras conceder permisos en Ajustes del Sistema, vuelve aquí y continúa.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    private func permRow(_ title: String, desc: String, action: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(title).foregroundStyle(.white)
                Text(desc).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
            Button("Solicitar / Abrir") { action() }
                .buttonStyle(.bordered)
        }
    }

    private var agentStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Agente y sesión (OpenCode)")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
            Text("Puedes usar el agente por defecto de OpenCode. Aquí defines un nombre de sesión para Enki (se puede cambiar luego en Ajustes).")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))

            LabeledContent("Nombre de sesión") {
                TextField("Enki", text: $model.sessionName)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
            }
            .foregroundStyle(.white)

            Text("Si ya tienes sesiones en OpenCode, Enki creará/usarás la sesión indicada por nombre cuando sea posible; en esta versión inicial se prioriza una sesión propia de voz.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    private var prefsStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Preferencias iniciales")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)

            Picker("Idioma de respuesta", selection: $model.language) {
                Text("Español").tag("es")
                Text("Català").tag("ca")
                Text("English").tag("en")
            }
            .pickerStyle(.segmented)
            .frame(width: 320)

            Picker("Autonomía", selection: $model.autonomy) {
                Text("Completa").tag("full")
                Text("Parcial").tag("partial")
                Text("Mínima").tag("minimal")
            }
            .pickerStyle(.segmented)
            .frame(width: 360)

            Text("Puedes cambiar todo esto luego en Ajustes.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    private var doneStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Todo listo")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
            Text("Pulsa “Empezar a usar Enki”. Usa ⌃fn para hablar y ⇧⌃fn para escribir. El engranaje abre Ajustes.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))
        }
    }
}

final class OnboardingWindowController {
    private var window: NSPanel?
    private let model = OnboardingModel()

    func show(paths: Paths, currentConfig: Config, onComplete: @escaping (Config) -> Void) {
        model.language = currentConfig.language
        model.autonomy = currentConfig.autonomy
        model.sessionName = currentConfig.sessionName
        model.refreshDeps(paths: paths)

        let view = OnboardingView(model: model, onFinish: { [weak self] in
            var cfg = currentConfig
            cfg.language = self?.model.language ?? cfg.language
            cfg.autonomy = self?.model.autonomy ?? cfg.autonomy
            cfg.sessionName = self?.model.sessionName.isEmpty == false ? (self?.model.sessionName ?? cfg.sessionName) : cfg.sessionName
            cfg.onboarded = true
            onComplete(cfg)
            self?.close()
        }, onOpenPrivacy: { id in
            openPrivacyPane(id)
        }, paths: paths)

        let host = NSHostingView(rootView: view)
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 640, height: 520),
                            styleMask: [.titled, .closable, .fullSizeContentView],
                            backing: .buffered, defer: false)
        panel.title = "Enki · Configuración"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.contentView = host
        panel.center()
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window = panel
    }

    func close() {
        window?.close()
        window = nil
    }
}

private func openPrivacyPane(_ id: String) {
    let map = ["micro": "Privacy_Microphone", "access": "Privacy_Accessibility",
               "screen": "Privacy_ScreenCapture", "disk": "Privacy_AllFiles",
               "automation": "Privacy_Automation"]
    guard let key = map[id],
          let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(key)") else { return }
    NSWorkspace.shared.open(url)
}
