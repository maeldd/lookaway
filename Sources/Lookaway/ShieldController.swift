import AppKit

/// Fenêtre plein écran, transparente aux clics, au-dessus de tout, qui porte le voile flouté.
private final class ShieldWindow: NSWindow {
    let blurView = NSVisualEffectView()
    let tintLayer = CALayer()
    let tintMask = CAGradientLayer()

    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        setFrame(screen.frame, display: false)

        let root = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        root.wantsLayer = true
        root.autoresizingMask = [.width, .height]

        // Le flou « derrière la fenêtre » est calculé par le WindowServer :
        // pas besoin de capturer l'écran.
        blurView.frame = root.bounds
        blurView.autoresizingMask = [.width, .height]
        blurView.material = .fullScreenUI
        blurView.blendingMode = .behindWindow
        blurView.state = .active
        root.addSubview(blurView)

        // Voile teinté par-dessus le flou pour masquer le texte plus franchement.
        tintLayer.frame = root.bounds
        tintLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        tintLayer.backgroundColor = NSColor.windowBackgroundColor.cgColor
        tintMask.frame = root.bounds
        tintMask.colors = [NSColor.black.cgColor, NSColor.clear.cgColor]
        tintLayer.mask = tintMask
        root.layer?.addSublayer(tintLayer)

        contentView = root
    }
}

extension LookDirection {
    var opposite: LookDirection {
        switch self {
        case .left: return .right
        case .right: return .left
        case .up: return .down
        case .down: return .up
        }
    }
}

/// Affiche et anime le voile sur tous les écrans selon la progression (0 = net, 1 = couvert).
final class ShieldController {
    private var windows: [ShieldWindow] = []
    private(set) var progress: Double = 0
    private var direction: LookDirection = .left
    private var lastMaskKey = ""
    private var previewTimer: Timer?

    // Animation vers la cible, à vitesse limitée par les durées d'apparition/disparition.
    private var target: Double = 0
    private var targetDirection: LookDirection = .left
    private var animTimer: Timer?
    private var lastTick = Date()

    /// Appelé quand le voile devient visible ou invisible.
    var onVisibilityChange: ((Bool) -> Void)?

    var isVisible: Bool { progress > 0 }

    init() {
        rebuildWindows()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            self?.rebuildWindows()
        }
    }

    private func rebuildWindows() {
        windows.forEach { $0.orderOut(nil) }
        windows = NSScreen.screens.map { ShieldWindow(screen: $0) }
        lastMaskKey = ""
        apply()
    }

    /// Fixe la couverture visée ; le voile s'en approche au rythme des durées réglées.
    func setTarget(_ value: Double, direction newDirection: LookDirection) {
        target = min(max(value, 0), 1)
        // On garde la direction pendant l'effacement pour éviter que le voile ne saute d'un bord à l'autre.
        if target > 0 { targetDirection = newDirection }
        if animTimer == nil && abs(target - progress) > 0.0001 {
            lastTick = Date()
            animTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
        } else if progress > 0 && target > 0 {
            render(progress: progress, direction: targetDirection)
        }
    }

    private func tick() {
        let now = Date()
        let dt = now.timeIntervalSince(lastTick)
        lastTick = now
        let s = Settings.shared
        let duration = target > progress ? s.fadeInDuration : s.fadeOutDuration
        var next = target
        if duration > 0.01 {
            let step = dt / duration
            next = target > progress ? min(target, progress + step) : max(target, progress - step)
        }
        render(progress: next, direction: targetDirection)
        if abs(next - target) < 0.0001 { stopAnimation() }
    }

    private func stopAnimation() {
        animTimer?.invalidate()
        animTimer = nil
    }

    /// Efface le voile ; `immediate` ignore la durée de disparition (Échap, recentrage).
    func hide(immediate: Bool = false) {
        if immediate {
            stopAnimation()
            target = 0
            render(progress: 0, direction: direction)
        } else {
            setTarget(0, direction: direction)
        }
    }

    private func render(progress newValue: Double, direction newDirection: LookDirection) {
        let p = min(max(newValue, 0), 1)
        let wasVisible = progress > 0
        guard abs(p - progress) > 0.004 || newDirection != direction || (p == 0) != wasVisible
            || lastMaskKey.isEmpty else { return }
        progress = p
        direction = newDirection
        apply()
        if (p > 0) != wasVisible { onVisibilityChange?(p > 0) }
    }

    /// Aperçu : couvre l'écran puis se retire, sans AirPods (simule une tête tournée vers la gauche).
    func preview() {
        stopAnimation()
        previewTimer?.invalidate()
        let start = Date()
        let s = Settings.shared
        let fadeIn = max(s.fadeInDuration, 0.05), fadeOut = max(s.fadeOutDuration, 0.05), hold = 1.5
        previewTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            let e = Date().timeIntervalSince(start)
            let p: Double
            if e < fadeIn { p = e / fadeIn }
            else if e < fadeIn + hold { p = 1 }
            else if e < fadeIn + hold + fadeOut { p = 1 - (e - fadeIn - hold) / fadeOut }
            else { p = 0; t.invalidate(); self.previewTimer = nil; self.target = 0 }
            self.render(progress: p, direction: .left)
        }
    }

    var isPreviewing: Bool { previewTimer != nil }

    private func apply() {
        let strength = Settings.shared.blurStrength
        if progress <= 0 {
            windows.forEach { $0.orderOut(nil) }
            return
        }

        // Le front du voile balaie l'écran depuis le bord vers lequel on regarde.
        // `edge` va de -0.25 (rien de couvert) à 1 (tout couvert).
        // Flou complet : tout l'écran, sans balayage ; la progression devient un fondu d'opacité.
        if Settings.shared.uniformBlur {
            lastMaskKey = "uniform"
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for w in windows {
                w.blurView.maskImage = nil
                w.blurView.alphaValue = 0.6 + 0.4 * strength
                w.tintLayer.opacity = Float(0.15 + 0.6 * strength)
                w.tintMask.locations = [1, 1.25] // masque plein : teinte sur tout l'écran
                w.alphaValue = progress
                if !w.isVisible { w.orderFrontRegardless() }
            }
            CATransaction.commit()
            return
        }

        let feather = 0.25
        let edge = progress * (1 + feather) - feather
        // Bord d'où part le voile : opposé au regard si l'on suit la tête.
        let origin = Settings.shared.followHead ? direction.opposite : direction
        let key = "\(Int(progress * 200))-\(origin)-\(strength)"
        let needsMask = key != lastMaskKey
        lastMaskKey = key

        let (start, end) = Self.points(for: origin)
        let locations = [NSNumber(value: edge), NSNumber(value: edge + feather)]
        let image = needsMask ? Self.maskImage(edge: edge, feather: feather, direction: origin) : nil

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for w in windows {
            if let image {
                w.blurView.maskImage = image
            }
            w.alphaValue = 1
            w.blurView.alphaValue = 0.6 + 0.4 * strength
            w.tintLayer.opacity = Float(0.15 + 0.6 * strength)
            w.tintMask.startPoint = start
            w.tintMask.endPoint = end
            w.tintMask.locations = locations
            if !w.isVisible { w.orderFrontRegardless() }
        }
        CATransaction.commit()
    }

    /// Points de dégradé en coordonnées unitaires du calque (origine en bas à gauche).
    private static func points(for d: LookDirection) -> (CGPoint, CGPoint) {
        switch d {
        case .left: return (CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5))
        case .right: return (CGPoint(x: 1, y: 0.5), CGPoint(x: 0, y: 0.5))
        case .up: return (CGPoint(x: 0.5, y: 1), CGPoint(x: 0.5, y: 0))
        case .down: return (CGPoint(x: 0.5, y: 0), CGPoint(x: 0.5, y: 1))
        }
    }

    /// Masque en niveaux d'alpha pour NSVisualEffectView (étiré à la taille de l'écran).
    private static func maskImage(edge: Double, feather: Double, direction: LookDirection) -> NSImage {
        let size = NSSize(width: 128, height: 128)
        let image = NSImage(size: size, flipped: false) { rect in
            guard let gradient = NSGradient(colorsAndLocations:
                (.black, CGFloat(max(0, min(1, edge)))),
                (.clear, CGFloat(max(0, min(1, edge + feather))))) else { return false }
            // Avant le début du dégradé : opaque si edge > 0.
            let angle: CGFloat
            switch direction {
            case .left: angle = 0
            case .right: angle = 180
            case .up: angle = 270
            case .down: angle = 90
            }
            if edge + feather <= 0 { return true }
            if edge >= 1 { NSColor.black.setFill(); rect.fill(); return true }
            gradient.draw(in: rect, angle: angle)
            return true
        }
        image.resizingMode = .stretch
        image.capInsets = NSEdgeInsetsZero
        return image
    }
}
