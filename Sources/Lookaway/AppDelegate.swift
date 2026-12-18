import AppKit
import Carbon
import Combine
import CoreMotion
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = Settings.shared
    private let tracker = HeadTracker()
    private let shield = ShieldController()

    private var statusItem: NSStatusItem!
    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let angleLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let enableItem = NSMenuItem(title: "Protection active", action: #selector(toggleEnabled), keyEquivalent: "")
    private let recenterItem = NSMenuItem(title: "Recentrer", action: #selector(recenter), keyEquivalent: "")

    private var recenterHotKey: HotKey?
    private var escapeHotKey: HotKey?
    private var dismissed = false // voile effacé par Échap jusqu'au retour dans la zone de confort
    private var lastDeviation: Deviation?
    private var outsideSince: Date? // début de la sortie de la zone de confort
    private var settingsWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildStatusItem()
        registerRecenterHotKey()

        tracker.onDeviation = { [weak self] d in self?.handle(d) }
        tracker.onStatusChange = { [weak self] in self?.refreshMenu() }
        shield.onVisibilityChange = { [weak self] _ in self?.updateEscapeHotKey() }
        tracker.start()

        settings.$enabled.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshMenu(); self?.handle(self?.lastDeviation) }
        }.store(in: &cancellables)

        refreshMenu()

        if ProcessInfo.processInfo.environment["LOOKAWAY_DEMO"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.shield.preview() }
        }
    }

    // MARK: Logique du voile

    private func handle(_ deviation: Deviation?) {
        lastDeviation = deviation
        if shield.isPreviewing { return }
        updateAngleLine()

        guard settings.enabled, let d = deviation else {
            outsideSince = nil
            shield.hide(); return
        }
        let over = d.magnitude - settings.comfortZone
        if over <= 0 {
            dismissed = false
            outsideSince = nil
            shield.hide()
            return
        }
        if outsideSince == nil { outsideSince = Date() }
        // Délai : il faut rester hors de la zone de confort un moment avant que le flou démarre.
        let waited = Date().timeIntervalSince(outsideSince!)
        if dismissed || waited < settings.triggerDelay {
            shield.hide()
        } else {
            // Flou complet : tout ou rien selon l'angle, la durée d'apparition fait le fondu.
            let cover = settings.uniformBlur ? 1 : over / max(settings.transitionDistance, 1)
            shield.setTarget(cover, direction: d.direction)
        }
    }

    /// Échap n'est capturé globalement que lorsque le voile est visible.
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
        recenterItem.title = "Recentrer (\(settings.recenterShortcutDisplay))"
    }

    // MARK: Barre de menus

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusLine.isEnabled = false
        angleLine.isEnabled = false
        enableItem.target = self
        recenterItem.target = self

        menu.addItem(statusLine)
        menu.addItem(angleLine)
        menu.addItem(.separator())
        menu.addItem(enableItem)
        menu.addItem(recenterItem)
        menu.addItem(.separator())
        let settingsItem = NSMenuItem(title: "Réglages…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(NSMenuItem(title: "Quitter Lookaway", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) { refreshMenu() }

    private func refreshMenu() {
        let symbol = settings.enabled ? (tracker.isConnected ? "eye" : "eye.trianglebadge.exclamationmark") : "eye.slash"
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Lookaway")
        enableItem.state = settings.enabled ? .on : .off

        if CMHeadphoneMotionManager.authorizationStatus() == .denied {
            statusLine.title = "Accès aux mouvements refusé (Réglages Système › Confidentialité)"
        } else if let err = tracker.lastError, !tracker.isConnected {
            statusLine.title = err
        } else {
            statusLine.title = tracker.isConnected ? "AirPods connectés" : "En attente d'AirPods compatibles…"
        }
        updateAngleLine()
    }

    private func updateAngleLine() {
        if let d = lastDeviation {
            angleLine.title = String(format: "Écart : %.0f° (zone de confort %.0f°)", d.magnitude, settings.comfortZone)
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
            window.title = "Réglages de Lookaway"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
