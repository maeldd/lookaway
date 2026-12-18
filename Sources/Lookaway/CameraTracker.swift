import AVFoundation
import Vision

/// Ce que la caméra voit à un instant donné.
struct CameraReading {
    /// Nombre de visages suffisamment proches pour regarder l'écran.
    var faceCount: Int
    /// Orientation (tête, et regard si activé) du visage principal, par rapport au centre calibré.
    var deviation: Deviation?
    /// Yeux fermés de façon prolongée (au-delà d'un clignement).
    var eyesClosed: Bool
}

/// Analyse la caméra avec Vision, entièrement sur l'appareil. Aucune image n'est stockée ni envoyée.
final class CameraTracker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    /// Si le sens gauche/droite s'avère inversé sur une caméra donnée, changer ce signe.
    private static let yawSign: Double = 1
    /// Visages plus petits que cette fraction de la hauteur de l'image : trop loin pour lire l'écran.
    private static let minFaceHeight: CGFloat = 0.08
    /// Durée minimale yeux fermés pour ne pas compter un clignement.
    private static let closedEyesDelay: CFAbsoluteTime = 0.6
    /// Cadence d'analyse : 8 images/s suffisent et restent économes.
    private static let frameInterval: CFAbsoluteTime = 1.0 / 8

    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "app.lookaway.camera")
    private var configured = false
    private var requestingAccess = false

    // État lu et modifié uniquement sur `queue`.
    private var lastFrame: CFAbsoluteTime = 0
    private var reference = (yaw: 0.0, pitch: 0.0)
    private var lastRaw: (yaw: Double, pitch: Double)?
    private var smoothed: Deviation?
    private var closedSince: CFAbsoluteTime?
    private var useEyes = false

    private(set) var isRunning = false
    private(set) var lastError: String?
    private(set) var lastFaceCount: Int?

    var onReading: ((CameraReading?) -> Void)?
    var onStatusChange: (() -> Void)?

    func setUseEyes(_ on: Bool) {
        queue.async { self.useEyes = on; self.closedSince = nil }
    }

    func start() {
        guard !isRunning, !requestingAccess else { return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            startSession()
        case .notDetermined:
            requestingAccess = true
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    self.requestingAccess = false
                    granted ? self.startSession() : self.fail(L("Camera access denied (System Settings › Privacy & Security)"))
                }
            }
        default:
            fail(L("Camera access denied (System Settings › Privacy & Security)"))
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        lastFaceCount = nil
        queue.async {
            self.session.stopRunning()
            self.smoothed = nil
            self.closedSince = nil
        }
        onReading?(nil)
        onStatusChange?()
    }

    /// Prend la position actuelle du visage comme « regarder l'écran » (utile avec une caméra décentrée).
    func recenter() {
        queue.async {
            if let raw = self.lastRaw { self.reference = raw }
            self.smoothed = nil
        }
    }

    private func fail(_ message: String) {
        lastError = message
        isRunning = false
        onReading?(nil)
        onStatusChange?()
    }

    private func startSession() {
        if !configured {
            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device),
                  session.canAddInput(input) else {
                fail(L("No camera available"))
                return
            }
            session.beginConfiguration()
            if session.canSetSessionPreset(.vga640x480) { session.sessionPreset = .vga640x480 }
            session.addInput(input)
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            if session.canAddOutput(output) { session.addOutput(output) }
            session.commitConfiguration()
            configured = true
        }
        lastError = nil
        isRunning = true
        queue.async { self.session.startRunning() }
        onStatusChange?()
    }

    // MARK: Analyse (sur `queue`)

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastFrame >= Self.frameInterval,
              let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastFrame = now
        let reading = analyze(pixels, now: now)
        DispatchQueue.main.async {
            guard self.isRunning else { return }
            let changed = self.lastFaceCount != reading.faceCount
            self.lastFaceCount = reading.faceCount
            self.onReading?(reading)
            if changed { self.onStatusChange?() }
        }
    }

    private func analyze(_ pixels: CVPixelBuffer, now: CFAbsoluteTime) -> CameraReading {
        let handler = VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .up)
        let facesRequest = VNDetectFaceRectanglesRequest()
        facesRequest.revision = VNDetectFaceRectanglesRequestRevision3 // fournit yaw/pitch/roll
        try? handler.perform([facesRequest])

        let faces = (facesRequest.results ?? []).filter { $0.boundingBox.height >= Self.minFaceHeight }
        guard let main = faces.max(by: { area($0) < area($1) }) else {
            smoothed = nil
            closedSince = nil
            return CameraReading(faceCount: 0, deviation: nil, eyesClosed: false)
        }

        let yaw = (main.yaw?.doubleValue ?? 0) * 180 / .pi * Self.yawSign
        let pitch = (main.pitch?.doubleValue ?? 0) * 180 / .pi
        lastRaw = (yaw, pitch)
        var raw = Deviation(yaw: yaw - reference.yaw, pitch: pitch - reference.pitch)

        var eyesClosed = false
        if useEyes {
            let landmarks = VNDetectFaceLandmarksRequest()
            landmarks.inputFaceObservations = [main]
            try? handler.perform([landmarks])
            if let lm = landmarks.results?.first?.landmarks {
                let eyes = eyeState(lm)
                // Regard latéral : pupille décalée dans l'œil (−0,5…0,5) → jusqu'à ~±30° de plus.
                // Image non inversée : regarder vers sa gauche décale les pupilles vers la droite de l'image.
                if let gaze = eyes.gaze { raw.yaw += gaze * 60 * Self.yawSign }
                if eyes.open == false {
                    if closedSince == nil { closedSince = now }
                    eyesClosed = now - closedSince! >= Self.closedEyesDelay
                } else {
                    closedSince = nil
                }
            }
        }

        let a = 0.4
        if let s = smoothed {
            smoothed = Deviation(yaw: s.yaw + a * (raw.yaw - s.yaw), pitch: s.pitch + a * (raw.pitch - s.pitch))
        } else {
            smoothed = raw
        }
        return CameraReading(faceCount: faces.count, deviation: smoothed, eyesClosed: eyesClosed)
    }

    private func area(_ face: VNFaceObservation) -> CGFloat {
        face.boundingBox.width * face.boundingBox.height
    }

    /// Ouverture des yeux (rapport hauteur/largeur) et position horizontale moyenne des pupilles.
    private func eyeState(_ lm: VNFaceLandmarks2D) -> (open: Bool?, gaze: Double?) {
        var ratios: [Double] = []
        var gazes: [Double] = []
        for (eye, pupil) in [(lm.leftEye, lm.leftPupil), (lm.rightEye, lm.rightPupil)] {
            guard let eye, eye.pointCount >= 4 else { continue }
            let xs = eye.normalizedPoints.map { Double($0.x) }
            let ys = eye.normalizedPoints.map { Double($0.y) }
            let minX = xs.min()!, width = xs.max()! - minX
            guard width > 0 else { continue }
            ratios.append((ys.max()! - ys.min()!) / width)
            if let p = pupil?.normalizedPoints.first {
                gazes.append((Double(p.x) - minX) / width - 0.5)
            }
        }
        let open: Bool? = ratios.isEmpty ? nil : ratios.reduce(0, +) / Double(ratios.count) > 0.12
        let gaze: Double? = gazes.isEmpty ? nil : gazes.reduce(0, +) / Double(gazes.count)
        return (open, gaze)
    }
}
