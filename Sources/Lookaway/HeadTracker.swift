import CoreMotion
import Foundation

enum LookDirection { case left, right, up, down }

struct Deviation {
    /// Rotation horizontale (°) par rapport au centre calibré. Positif = tête tournée vers la gauche.
    var yaw: Double
    /// Rotation verticale (°). Positif = tête levée.
    var pitch: Double

    var magnitude: Double { max(abs(yaw), abs(pitch)) }

    var direction: LookDirection {
        if abs(yaw) >= abs(pitch) { return yaw >= 0 ? .left : .right }
        return pitch >= 0 ? .up : .down
    }
}

/// Lit l'orientation de la tête via les capteurs des AirPods compatibles (suivi dynamique de la tête).
final class HeadTracker: NSObject, CMHeadphoneMotionManagerDelegate {
    private let manager = CMHeadphoneMotionManager()
    private var reference: CMAttitude?
    private var latest: CMAttitude?
    private var smoothed: Deviation?

    private(set) var isConnected = false
    private(set) var lastError: String?

    var onDeviation: ((Deviation?) -> Void)?
    var onStatusChange: (() -> Void)?

    static var authorizationStatus: CMAuthorizationStatus { CMHeadphoneMotionManager.authorizationStatus() }

    func start() {
        guard !manager.isDeviceMotionActive else { return }
        manager.delegate = self
        guard manager.isDeviceMotionAvailable else {
            lastError = L("Head tracking is not available on this Mac")
            onStatusChange?()
            return
        }
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            guard let self else { return }
            if let error {
                self.lastError = error.localizedDescription
                self.onStatusChange?()
                return
            }
            guard let motion else { return }
            self.handle(motion.attitude)
        }
    }

    func stop() {
        guard manager.isDeviceMotionActive else { return }
        manager.stopDeviceMotionUpdates()
        smoothed = nil
        isConnected = false
    }

    /// Définit l'orientation actuelle comme « regarder l'écran ».
    func recenter() {
        reference = latest?.copy() as? CMAttitude
        smoothed = nil
    }

    private func handle(_ attitude: CMAttitude) {
        if !isConnected { isConnected = true; lastError = nil; onStatusChange?() }
        latest = attitude
        if reference == nil { recenter() } // calibrage automatique à la première mesure
        guard let ref = reference, let rel = attitude.copy() as? CMAttitude else { return }
        rel.multiply(byInverseOf: ref)

        let raw = Deviation(yaw: rel.yaw * 180 / .pi, pitch: rel.pitch * 180 / .pi)
        // Filtre passe-bas pour lisser les micro-mouvements.
        let a = 0.35
        if let s = smoothed {
            smoothed = Deviation(yaw: s.yaw + a * (raw.yaw - s.yaw), pitch: s.pitch + a * (raw.pitch - s.pitch))
        } else {
            smoothed = raw
        }
        onDeviation?(smoothed)
    }

    // MARK: CMHeadphoneMotionManagerDelegate

    func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) {
        DispatchQueue.main.async {
            self.isConnected = true
            self.onStatusChange?()
        }
    }

    func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        DispatchQueue.main.async {
            self.isConnected = false
            self.smoothed = nil
            self.onDeviation?(nil)
            self.onStatusChange?()
        }
    }
}
