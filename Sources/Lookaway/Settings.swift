import AppKit
import Carbon
import Combine

/// Réglages persistés dans UserDefaults.
final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    /// Angle (°) en dessous duquel les mouvements de tête sont ignorés. 2–30, défaut 15.
    @Published var comfortZone: Double { didSet { d.set(comfortZone, forKey: "comfortZone") } }
    /// Distance angulaire (°) entre le début du flou et la couverture totale. 5–45, défaut 18.
    @Published var transitionDistance: Double { didSet { d.set(transitionDistance, forKey: "transitionDistance") } }
    /// Intensité du voile, 0.3–1.
    @Published var blurStrength: Double { didSet { d.set(blurStrength, forKey: "blurStrength") } }
    /// Protection active ou non.
    @Published var enabled: Bool { didSet { d.set(enabled, forKey: "enabled") } }
    /// true : le voile part du bord opposé et avance dans le sens de la tête
    /// (tête à gauche → le flou part de la droite vers la gauche).
    /// false : le voile part du bord vers lequel on regarde.
    @Published var followHead: Bool { didSet { d.set(followHead, forKey: "followHead") } }
    /// true : tout l'écran se floute d'un bloc (fondu uniforme) dès la sortie de la zone de confort,
    /// sans balayage directionnel. false : voile qui balaie l'écran selon l'angle.
    @Published var uniformBlur: Bool { didSet { d.set(uniformBlur, forKey: "uniformBlur") } }

    /// Temps (s) passé hors de la zone de confort avant que le flou démarre. 0–3, défaut 0.
    @Published var triggerDelay: Double { didSet { d.set(triggerDelay, forKey: "triggerDelay") } }
    /// Durée (s) d'une couverture complète à l'apparition. 0–2, défaut 0,3.
    @Published var fadeInDuration: Double { didSet { d.set(fadeInDuration, forKey: "fadeInDuration") } }
    /// Durée (s) d'un effacement complet quand on regarde de nouveau l'écran. 0–2, défaut 0,15.
    @Published var fadeOutDuration: Double { didSet { d.set(fadeOutDuration, forKey: "fadeOutDuration") } }

    /// Raccourci global de recentrage (codes Carbon).
    @Published var recenterKeyCode: UInt32 { didSet { d.set(Int(recenterKeyCode), forKey: "recenterKeyCode") } }
    @Published var recenterModifiers: UInt32 { didSet { d.set(Int(recenterModifiers), forKey: "recenterModifiers") } }
    @Published var recenterKeyLabel: String { didSet { d.set(recenterKeyLabel, forKey: "recenterKeyLabel") } }

    private init() {
        d.register(defaults: [
            "comfortZone": 15.0,
            "transitionDistance": 18.0,
            "blurStrength": 1.0,
            "enabled": true,
            "followHead": true,
            "uniformBlur": false,
            "triggerDelay": 0.0,
            "fadeInDuration": 0.3,
            "fadeOutDuration": 0.15,
            "recenterKeyCode": kVK_ANSI_L,
            "recenterModifiers": controlKey | optionKey | cmdKey,
            "recenterKeyLabel": "L",
        ])
        comfortZone = d.double(forKey: "comfortZone")
        transitionDistance = d.double(forKey: "transitionDistance")
        blurStrength = d.double(forKey: "blurStrength")
        enabled = d.bool(forKey: "enabled")
        followHead = d.bool(forKey: "followHead")
        uniformBlur = d.bool(forKey: "uniformBlur")
        triggerDelay = d.double(forKey: "triggerDelay")
        fadeInDuration = d.double(forKey: "fadeInDuration")
        fadeOutDuration = d.double(forKey: "fadeOutDuration")
        recenterKeyCode = UInt32(d.integer(forKey: "recenterKeyCode"))
        recenterModifiers = UInt32(d.integer(forKey: "recenterModifiers"))
        recenterKeyLabel = d.string(forKey: "recenterKeyLabel") ?? "L"
    }

    /// Représentation lisible du raccourci, ex. « ⌃⌥⌘L ».
    var recenterShortcutDisplay: String {
        var s = ""
        if recenterModifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if recenterModifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if recenterModifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if recenterModifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s + recenterKeyLabel.uppercased()
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if flags.contains(.command) { m |= UInt32(cmdKey) }
        if flags.contains(.option) { m |= UInt32(optionKey) }
        if flags.contains(.control) { m |= UInt32(controlKey) }
        if flags.contains(.shift) { m |= UInt32(shiftKey) }
        return m
    }
}
