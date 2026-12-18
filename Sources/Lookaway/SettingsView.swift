import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings = Settings.shared
    var onPreview: () -> Void
    var onShortcutChange: () -> Void

    @State private var recording = false
    @State private var monitor: Any?
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section("Détection") {
                LabeledContent("Zone de confort") {
                    HStack {
                        Slider(value: $settings.comfortZone, in: 2...30, step: 1)
                        Text("\(Int(settings.comfortZone))°").monospacedDigit().frame(width: 36, alignment: .trailing)
                    }
                }
                LabeledContent("Couverture totale à") {
                    HStack {
                        Slider(value: $settings.transitionDistance, in: 5...45, step: 1)
                        Text("+\(Int(settings.transitionDistance))°").monospacedDigit().frame(width: 36, alignment: .trailing)
                    }
                }
                Text("Le flou commence au-delà de la zone de confort et couvre tout l'écran \(Int(settings.transitionDistance))° plus loin.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Voile") {
                LabeledContent("Intensité") {
                    Slider(value: $settings.blurStrength, in: 0.3...1)
                }
                Picker("Sens du balayage", selection: $settings.followHead) {
                    Text("Dans le sens de la tête").tag(true)
                    Text("Depuis le côté regardé").tag(false)
                }
                Text(settings.followHead
                     ? "Tête tournée vers la gauche : le flou part du bord droit et avance vers la gauche."
                     : "Tête tournée vers la gauche : le flou part du bord gauche et avance vers la droite.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Aperçu du voile", action: onPreview)
            }

            Section("Timing") {
                LabeledContent("Délai avant le flou") {
                    HStack {
                        Slider(value: $settings.triggerDelay, in: 0...3, step: 0.1)
                        Text(seconds(settings.triggerDelay)).monospacedDigit().frame(width: 44, alignment: .trailing)
                    }
                }
                LabeledContent("Durée d'apparition") {
                    HStack {
                        Slider(value: $settings.fadeInDuration, in: 0...2, step: 0.05)
                        Text(seconds(settings.fadeInDuration)).monospacedDigit().frame(width: 44, alignment: .trailing)
                    }
                }
                LabeledContent("Durée de disparition") {
                    HStack {
                        Slider(value: $settings.fadeOutDuration, in: 0...2, step: 0.05)
                        Text(seconds(settings.fadeOutDuration)).monospacedDigit().frame(width: 44, alignment: .trailing)
                    }
                }
                Text("Le délai est le temps passé hors de la zone de confort avant que le flou démarre. Les durées règlent la vitesse à laquelle le voile couvre puis libère l'écran.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Raccourcis") {
                LabeledContent("Recentrer") {
                    Button(recording ? "Tapez un raccourci…" : settings.recenterShortcutDisplay) {
                        recording ? stopRecording() : startRecording()
                    }
                }
                Text("Échap efface toujours un voile actif, jusqu'à ce que vous regardiez à nouveau l'écran.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Général") {
                Toggle("Lancer à l'ouverture de session", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in setLaunchAtLogin(on) }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .onDisappear { stopRecording() }
    }

    private func seconds(_ v: Double) -> String {
        String(format: "%.2g s", v).replacingOccurrences(of: ".", with: ",")
    }

    private func startRecording() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { stopRecording(); return nil } // Échap annule
            let mods = Settings.carbonModifiers(from: event.modifierFlags)
            guard mods != 0 else { NSSound.beep(); return nil } // exige au moins un modificateur
            settings.recenterKeyCode = UInt32(event.keyCode)
            settings.recenterModifiers = mods
            settings.recenterKeyLabel = event.charactersIgnoringModifiers ?? "?"
            stopRecording()
            onShortcutChange()
            return nil
        }
    }

    private func stopRecording() {
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
