import AppKit
import Carbon
import Combine
import CoreMotion
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = Settings.shared
    private let tracker = HeadTracker()
    private let camera = CameraTracker()
    private let shield = ShieldController()

    private var statusItem: NSStatusItem!
    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let cameraLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let angleLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let enableItem = NSMenuItem(title: L("Protection on"), action: #selector(toggleEnabled), keyEquivalent: "")
    private let recenterItem = NSMenuItem(title: L("Recenter"), action: #selector(recenter), keyEquivalent: "")

    private var recenterHotKey: HotKey?
    private var escapeHotKey: HotKey?
    private var dismissed = false // flou effacé par Échap jusqu'au retour de l'attention
    private var airpodsDeviation: Deviation?
    private var cameraReading: CameraReading?
    private var lastDeviation: Deviation?
    private var lastDirection: LookDirection = .left
    private var outsideSince: Date? // début de la perte d'attention
    private var settingsWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildStatusItem()
        registerRecenterHotKey()

        tracker.onDeviation = { [weak self] d in self?.airpodsDeviation = d; self?.evaluate() }
        tracker.onStatusChange = { [weak self] in self?.refreshMenu() }
        camera.onReading = { [weak self] r in self?.cameraReading = r; self?.evaluate() }
        camera.onStatusChange = { [weak self] in self?.refreshMenu() }
        shield.onVisibilityChange = { [weak self] _ in self?.updateEscapeHotKey() }

        // Tout changement de réglage peut allumer/éteindre une source (et le voyant de la caméra).
        settings.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.applySources() }
        }.store(in: &cancellables)
        applySources()

        if ProcessInfo.processInfo.environment["LOOKAWAY_DEMO"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.shield.preview() }
        }
    }

    /// Démarre ou arrête chaque source selon les réglages. Idempotent.
    private func applySources() {
        let on = settings.enabled
        if on && settings.source.usesAirPods { tracker.start() } else { tracker.stop(); airpodsDeviation = nil }
        if on && settings.source.usesCamera { camera.start() } else { camera.stop(); cameraReading = nil }
        camera.setUseEyes(settings.useEyes)
        refreshMenu()
        evaluate()
    }

    // MARK: Logique du flou

    /// Combine les sources : un écart d'angle (le plus grand des deux) ou une perte d'attention franche
    /// vue par la caméra (personne, deuxième visage, yeux fermés) qui floute entièrement.
    private func evaluate() {
        var deviation: Deviation?
        var forced = false

        if settings.source.usesAirPods, let d = airpodsDeviation { deviation = d }
        if settings.source.usesCamera, let r = cameraReading {
            if r.faceCount == 0 && settings.blurWhenAbsent { forced = true }
            if r.faceCount >= 2 && settings.blurOnSecondFace { forced = true }
            if settings.useEyes && r.eyesClosed { forced = true }
            if let d = r.deviation, d.magnitude > (deviation?.magnitude ?? -1) { deviation = d }
        }

        lastDeviation = deviation
        if let d = deviation { lastDirection = d.direction }
        updateAngleLine()
        if shield.isPreviewing { return }

        guard settings.enabled, forced || deviation != nil else {
            outsideSince = nil
            shield.hide(); return
        }
        let over = forced ? Double.infinity : deviation!.magnitude - settings.comfortZone
        if over <= 0 {
            dismissed = false
            outsideSince = nil
            shield.hide()
            return
        }
        if outsideSince == nil { outsideSince = Date() }
        // Délai : la perte d'attention doit durer un moment avant que le flou démarre.
        let waited = Date().timeIntervalSince(outsideSince!)
        if dismissed || waited < settings.triggerDelay {
            shield.hide()
        } else {
            // Flou complet ou perte d'attention franche : tout ou rien, la durée d'apparition fait le fondu.
            let cover = (settings.uniformBlur || forced) ? 1 : over / max(settings.transitionDistance, 1)
            shield.setTarget(cover, direction: lastDirection)
        }
    }

    /// Échap n'est capturé globalement que lorsque le flou est visible.
    private func updateEscapeHotKey() {
        if shield.isVisible {
            if escapeHotKey == nil {
                escapeHotKey = HotKey(keyCode: UInt32(kVK_Escape), modifiers: 0) { [weak self] in
                    self?.dismissed = true
                    self?.shield.hide(immediate: true)
                }
            }
        } else {
            escapeHotKey = nil
        }
    }

    private func registerRecenterHotKey() {
        recenterHotKey = nil
        recenterHotKey = HotKey(keyCode: settings.recenterKeyCode, modifiers: settings.recenterModifiers) { [weak self] in
            self?.recenter()
        }
        recenterItem.title = LF("Recenter (%@)", settings.recenterShortcutDisplay)
    }

    // MARK: Barre de menus

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusLine.isEnabled = false
        cameraLine.isEnabled = false
        angleLine.isEnabled = false
        enableItem.target = self
        recenterItem.target = self

        menu.addItem(statusLine)
        menu.addItem(cameraLine)
        menu.addItem(angleLine)
        menu.addItem(.separator())
        menu.addItem(enableItem)
        menu.addItem(recenterItem)
        menu.addItem(.separator())
        let settingsItem = NSMenuItem(title: L("Settings…"), action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(NSMenuItem(title: L("Quit Lookaway"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) { refreshMenu() }

    private func refreshMenu() {
        let source = settings.source
        let active = (source.usesAirPods && tracker.isConnected) || (source.usesCamera && camera.isRunning)
        let symbol = settings.enabled ? (active ? "eye" : "eye.trianglebadge.exclamationmark") : "eye.slash"
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Lookaway")
        enableItem.state = settings.enabled ? .on : .off

        statusLine.isHidden = !source.usesAirPods
        if CMHeadphoneMotionManager.authorizationStatus() == .denied {
            statusLine.title = L("Motion access denied (System Settings › Privacy & Security)")
        } else if let err = tracker.lastError, !tracker.isConnected {
            statusLine.title = err
        } else {
            statusLine.title = tracker.isConnected ? L("AirPods connected") : L("Waiting for compatible AirPods…")
        }

        cameraLine.isHidden = !source.usesCamera
        if let err = camera.lastError, !camera.isRunning {
            cameraLine.title = err
        } else if !camera.isRunning {
            cameraLine.title = L("Camera off")
        } else {
            switch camera.lastFaceCount {
            case nil: cameraLine.title = L("Camera starting…")
            case 0?: cameraLine.title = L("Camera: nobody in front of the screen")
            case 1?: cameraLine.title = L("Camera: you")
            case let n?: cameraLine.title = LF("Camera: %d people", n)
            }
        }
        updateAngleLine()
    }

    private func updateAngleLine() {
        if let d = lastDeviation {
            angleLine.title = LF("Deviation: %.0f° (comfort zone %.0f°)", d.magnitude, settings.comfortZone)
            angleLine.isHidden = false
        } else {
            angleLine.isHidden = true
        }
    }

    // MARK: Actions

    @objc private func toggleEnabled() {
        settings.enabled.toggle()
    }

    @objc private func recenter() {
        tracker.recenter()
        camera.recenter()
        dismissed = false
        outsideSince = nil
        shield.hide(immediate: true)
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let view = SettingsView(
                onPreview: { [weak self] in self?.shield.preview() },
                onShortcutChange: { [weak self] in self?.registerRecenterHotKey() }
            )
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = L("Lookaway Settings")
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
