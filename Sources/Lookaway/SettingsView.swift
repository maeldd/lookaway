import AppKit
import ServiceManagement
import SwiftUI

/// Curseur sans graduations : la valeur est arrondie au pas, affichée à droite dans une largeur fixe.
private struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 12) {
                Slider(value: Binding(
                    get: { value },
                    set: { value = min(max(($0 / step).rounded() * step, range.lowerBound), range.upperBound) }
                ), in: range)
                .controlSize(.small)
                Text(format(value))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 52, alignment: .trailing)
            }
            .frame(width: 230)
        }
    }
}

private func degrees(_ v: Double) -> String { "\(Int(v.rounded()))°" }
private func seconds(_ v: Double) -> String {
    String(format: "%.2f s", v).replacingOccurrences(of: ".", with: ",")
}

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
                SliderRow(title: "Zone de confort", value: $settings.comfortZone,
                          range: 2...30, step: 1, format: degrees)
                if !settings.uniformBlur {
                    SliderRow(title: "Couverture totale à", value: $settings.transitionDistance,
                              range: 5...45, step: 1, format: { "+" + degrees($0) })
                }
                Text(settings.uniformBlur
                     ? "L'écran se floute entièrement dès que la tête dépasse \(Int(settings.comfortZone))°."
                     : "Le flou commence au-delà de \(Int(settings.comfortZone))° et couvre tout l'écran à \(Int(settings.comfortZone + settings.transitionDistance))°.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Effet") {
                Picker("Type de flou", selection: $settings.uniformBlur) {
                    Text("Voile qui balaie l'écran").tag(false)
                    Text("Flou complet").tag(true)
                }
                if !settings.uniformBlur {
                    Picker("Sens du balayage", selection: $settings.followHead) {
                        Text("Dans le sens de la tête").tag(true)
                        Text("Depuis le côté regardé").tag(false)
                    }
                }
                SliderRow(title: "Intensité", value: $settings.blurStrength,
                          range: 0.3...1, step: 0.05, format: { "\(Int(($0 * 100).rounded())) %" })
                Text(settings.uniformBlur
                     ? "Tout l'écran se floute d'un coup, en fondu, sans effet de balayage."
                     : settings.followHead
                        ? "Tête tournée vers la gauche : le flou part du bord droit et avance vers la gauche."
                        : "Tête tournée vers la gauche : le flou part du bord gauche et avance vers la droite.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Aperçu", action: onPreview)
            }

            Section("Timing") {
                SliderRow(title: "Délai avant le flou", value: $settings.triggerDelay,
                          range: 0...3, step: 0.1, format: seconds)
                SliderRow(title: "Durée d'apparition", value: $settings.fadeInDuration,
                          range: 0...2, step: 0.05, format: seconds)
                SliderRow(title: "Durée de disparition", value: $settings.fadeOutDuration,
                          range: 0...2, step: 0.05, format: seconds)
                Text("Le délai est le temps passé hors de la zone de confort avant que le flou démarre. Les durées règlent la vitesse à laquelle l'écran se floute puis redevient net.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Raccourcis") {
                LabeledContent("Recentrer") {
                    Button(recording ? "Tapez un raccourci…" : settings.recenterShortcutDisplay) {
                        recording ? stopRecording() : startRecording()
                    }
                }
                Text("Échap efface toujours un flou actif, jusqu'à ce que vous regardiez à nouveau l'écran.")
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
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
        .onDisappear { stopRecording() }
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
