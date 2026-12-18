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
    String(format: "%.2f s", locale: .current, v)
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
            Section(L("Source")) {
                Picker(L("Detect attention with"), selection: $settings.source) {
                    Text(L("AirPods")).tag(TrackingSource.airpods)
                    Text(L("Camera")).tag(TrackingSource.camera)
                    Text(L("AirPods + Camera")).tag(TrackingSource.both)
                }
                if settings.source.usesCamera {
                    Toggle(L("Blur when nobody is in front of the screen"), isOn: $settings.blurWhenAbsent)
                    Toggle(L("Blur when someone else is looking"), isOn: $settings.blurOnSecondFace)
                    Toggle(L("Use eye tracking (experimental)"), isOn: $settings.useEyes)
                    Text(L("The camera is analyzed on your Mac only: no image is stored or sent. Its green light stays on while Lookaway uses it."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            Section(L("Detection")) {
                SliderRow(title: L("Comfort zone"), value: $settings.comfortZone,
                          range: 2...30, step: 1, format: degrees)
                if !settings.uniformBlur {
                    SliderRow(title: L("Full cover at"), value: $settings.transitionDistance,
                              range: 5...45, step: 1, format: { "+" + degrees($0) })
                }
                Text(settings.uniformBlur
                     ? LF("The whole screen blurs as soon as your head turns past %d°.", Int(settings.comfortZone))
                     : LF("The blur starts past %d° and covers the whole screen at %d°.", Int(settings.comfortZone), Int(settings.comfortZone + settings.transitionDistance)))
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section(L("Effect")) {
                Picker(L("Blur type"), selection: $settings.uniformBlur) {
                    Text(L("Sweeping veil")).tag(false)
                    Text(L("Full blur")).tag(true)
                }
                if !settings.uniformBlur {
                    Picker(L("Sweep direction"), selection: $settings.followHead) {
                        Text(L("With the head")).tag(true)
                        Text(L("From the side you look at")).tag(false)
                    }
                }
                SliderRow(title: L("Intensity"), value: $settings.blurStrength,
                          range: 0.3...1, step: 0.05, format: { $0.formatted(.percent.precision(.fractionLength(0))) })
                Text(settings.uniformBlur
                     ? L("The whole screen fades to blur at once, with no sweeping effect.")
                     : settings.followHead
                        ? L("Head turned left: the blur starts at the right edge and moves left.")
                        : L("Head turned left: the blur starts at the left edge and moves right."))
                    .font(.caption).foregroundStyle(.secondary)
                Button(L("Preview"), action: onPreview)
            }

            Section(L("Timing")) {
                SliderRow(title: L("Delay before blur"), value: $settings.triggerDelay,
                          range: 0...3, step: 0.1, format: seconds)
                SliderRow(title: L("Fade-in duration"), value: $settings.fadeInDuration,
                          range: 0...2, step: 0.05, format: seconds)
                SliderRow(title: L("Fade-out duration"), value: $settings.fadeOutDuration,
                          range: 0...2, step: 0.05, format: seconds)
                Text(L("The delay is how long your head must stay outside the comfort zone before the blur starts. The durations set how fast the screen blurs and clears again."))
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section(L("Shortcuts")) {
                LabeledContent(L("Recenter")) {
                    Button(recording ? L("Type a shortcut…") : settings.recenterShortcutDisplay) {
                        recording ? stopRecording() : startRecording()
                    }
                }
                Text(L("Esc always clears an active blur until you look back at the screen."))
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section(L("General")) {
                Toggle(L("Launch at login"), isOn: $launchAtLogin)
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
