//
//  CameraFeed.swift
//  Unix C Playground
//
//  Live camera capture (or an LCARS sensor-feed simulation when no camera is
//  available) plus the Core Image pipeline driven by the C camera API.
//

import AVFoundation
import Combine
import CoreImage
import Photos
import SwiftUI
import UIKit

// MARK: - Status shown in the LCARS chrome

final class CameraStatusModel: ObservableObject {
    @Published private(set) var filterName = "STANDARD"
    @Published private(set) var filterIndex = 0
    @Published private(set) var intensity = 100
    @Published private(set) var scanlines = 0
    @Published private(set) var warp = 0
    @Published private(set) var glitch = 0
    @Published private(set) var pulse = 0
    @Published private(set) var zoom = 100
    @Published private(set) var mirror = false
    @Published private(set) var asciiOn = true
    @Published private(set) var asciiGrid = "96×37"
    @Published private(set) var particleMode: ParticleMode = .off
    @Published private(set) var isLive = false
    @Published private(set) var cameraDenied = false

    static let filterNames = [
        "STANDARD", "RED ALERT", "VULCAN", "WARP", "BORG",
        "HOLOGRAM", "THERMAL", "MIRROR", "SUBSPACE",
    ]

    func apply(_ raw: CameraEffectState) {
        let index = Int(raw.filter)
        let name = (index >= 0 && index < Self.filterNames.count) ? Self.filterNames[index] : "STANDARD"
        if filterName != name { filterName = name }
        if filterIndex != index { filterIndex = index }

        let newIntensity = Int(raw.intensity)
        if intensity != newIntensity { intensity = newIntensity }

        let newScan = Int(raw.scanlines)
        if scanlines != newScan { scanlines = newScan }

        let newWarp = Int(raw.warp)
        if warp != newWarp { warp = newWarp }

        let newGlitch = Int(raw.glitch)
        if glitch != newGlitch { glitch = newGlitch }

        let newPulse = Int(raw.pulse)
        if pulse != newPulse { pulse = newPulse }

        let newZoom = Int(raw.zoom)
        if zoom != newZoom { zoom = newZoom }

        let newMirror = raw.mirror != 0
        if mirror != newMirror { mirror = newMirror }

        let newAsciiOn = raw.asciiOn != 0
        if asciiOn != newAsciiOn { asciiOn = newAsciiOn }

        let grid = "\(max(1, raw.asciiColumns))×\(max(1, raw.asciiRows))"
        if asciiGrid != grid { asciiGrid = grid }

        let newParticleMode: ParticleMode
        switch Int(raw.particles) {
        case ParticleWarp: newParticleMode = .warp
        case ParticleDust: newParticleMode = .dust
        case ParticleIon: newParticleMode = .ion
        default: newParticleMode = .off
        }
        if particleMode != newParticleMode { particleMode = newParticleMode }
    }

    fileprivate func setLive(_ live: Bool) {
        if isLive != live { isLive = live }
    }

    fileprivate func setDenied(_ denied: Bool) {
        if cameraDenied != denied { cameraDenied = denied }
    }
}

// MARK: - Camera feed

final class CameraFeed: NSObject, ObservableObject {
    let status = CameraStatusModel()

    /// The current rendered frame. SwiftUI owns the preview's lifetime, so
    /// publishing the frame avoids detached UIKit image views and keeps the
    /// last good picture visible through editor/layout transitions.
    @Published private(set) var displayedFrame: CGImage?

    private let frameLock = NSLock()
    private var storedLatestFrame: CGImage?

    var latestRenderedFrame: CGImage? {
        frameLock.lock()
        defer { frameLock.unlock() }
        return storedLatestFrame
    }

    func publishFrame(_ image: CGImage) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.publishFrame(image)
            }
            return
        }

        frameLock.lock()
        storedLatestFrame = image
        frameLock.unlock()
        displayedFrame = image
    }

    // MARK: user tuning

    /// Live look adjustments made from the LCARS tuning console. They are
    /// applied on top of whatever a C program sets with cam_*, so the sensor
    /// feed can be tuned without touching the source and the values persist
    /// between launches.
    struct RenderTuning {
        var brightness: Double   // -0.5 ... 0.5 offset
        var contrast: Double     // -0.5 ... 0.5 offset from neutral
        var density: Double      // 0.5 ... 2.0 glyph density multiplier
        var zoom: Double         // 1.0 ... 2.5 pinch zoom multiplier
    }

    private let tuningLock = NSLock()
    private var renderTuning = RenderTuning(brightness: 0, contrast: 0, density: 1, zoom: 1)

    @Published private(set) var brightness: Double = {
        let value = UserDefaults.standard.double(forKey: "lcars.camera.brightness")
        return min(max(value, -0.5), 0.5)
    }()
    @Published private(set) var contrast: Double = {
        let value = UserDefaults.standard.double(forKey: "lcars.camera.contrast")
        return min(max(value, -0.5), 0.5)
    }()
    @Published private(set) var density: Double = {
        let value = UserDefaults.standard.double(forKey: "lcars.camera.density")
        return min(max(value, 0.5), 2.0)
    }()
    @Published private(set) var pinchZoom: Double = {
        let value = UserDefaults.standard.double(forKey: "lcars.camera.pinchZoom")
        return min(max(value, 1.0), 2.5)
    }()

    override init() {
        renderTuning = RenderTuning(
            brightness: min(max(UserDefaults.standard.double(forKey: "lcars.camera.brightness"), -0.5), 0.5),
            contrast: min(max(UserDefaults.standard.double(forKey: "lcars.camera.contrast"), -0.5), 0.5),
            density: min(max(UserDefaults.standard.double(forKey: "lcars.camera.density"), 0.5), 2.0),
            zoom: min(max(UserDefaults.standard.double(forKey: "lcars.camera.pinchZoom"), 1.0), 2.5))
        super.init()
        renderer.tuningProvider = { [weak self] in self?.currentTuning() ?? RenderTuning(brightness: 0, contrast: 0, density: 1, zoom: 1) }
    }

    private func currentTuning() -> RenderTuning {
        tuningLock.lock()
        defer { tuningLock.unlock() }
        return renderTuning
    }

    func setBrightness(_ value: Double) {
        let clamped = min(max(value, -0.5), 0.5)
        tuningLock.lock()
        renderTuning.brightness = clamped
        tuningLock.unlock()
        brightness = clamped
        UserDefaults.standard.set(clamped, forKey: "lcars.camera.brightness")
    }

    func setContrast(_ value: Double) {
        let clamped = min(max(value, -0.5), 0.5)
        tuningLock.lock()
        renderTuning.contrast = clamped
        tuningLock.unlock()
        contrast = clamped
        UserDefaults.standard.set(clamped, forKey: "lcars.camera.contrast")
    }

    func setDensity(_ value: Double) {
        let clamped = min(max(value, 0.5), 2.0)
        tuningLock.lock()
        renderTuning.density = clamped
        tuningLock.unlock()
        density = clamped
        UserDefaults.standard.set(clamped, forKey: "lcars.camera.density")
    }

    func setPinchZoom(_ value: Double) {
        let clamped = min(max(value, 1.0), 2.5)
        tuningLock.lock()
        renderTuning.zoom = clamped
        tuningLock.unlock()
        pinchZoom = clamped
        UserDefaults.standard.set(clamped, forKey: "lcars.camera.pinchZoom")
    }

    func resetTuning() {
        setBrightness(0)
        setContrast(0)
        setDensity(1)
        setPinchZoom(1)
    }

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "lcars.camera.session")
    private let videoQueue = DispatchQueue(label: "lcars.camera.video", qos: .userInitiated)
    private let simQueue = DispatchQueue(label: "lcars.camera.simulation", qos: .userInitiated)
    private let renderer = FrameRenderer()

    private var currentInput: AVCaptureDeviceInput?
    private var videoOutput: AVCaptureVideoDataOutput?
    private var position: AVCaptureDevice.Position = .back
    private var hasConfiguredCamera = false
    private let liveFrameLock = NSLock()
    private var lastLiveRender: CFTimeInterval = 0
    private var lastLiveFrameAt: CFTimeInterval = 0

    private var started = false
    private var viewActive = true
    private var simulationTimer: DispatchSourceTimer?
    private let simulationLock = NSLock()
    private var simulationOn = false
    private var statusTimer: Timer?

    private func setSimulationEnabled(_ enabled: Bool) {
        simulationLock.lock()
        simulationOn = enabled
        simulationLock.unlock()
    }

    private func isSimulationEnabled() -> Bool {
        simulationLock.lock()
        defer { simulationLock.unlock() }
        return simulationOn
    }

    // MARK: lifecycle

    func start() {
        guard !started else { return }
        started = true

        /* Make sure the shared effect state exists in this process before any
         * forked interpreter child can write into it. */
        PlaygroundCameraPrepareRun()
        refreshStatus()

        startStatusPolling()
        startSimulation()
        prepareCameraIfAvailable()
    }

    func setActive(_ active: Bool) {
        guard started else { return }
        viewActive = active

        if active {
            if status.isLive && isLiveFeedRecent() {
                sessionQueue.async { [weak self] in
                    guard let self, !self.session.isRunning else { return }
                    self.session.startRunning()
                }
            } else {
                startSimulation()
            }
            startStatusPolling()
        } else {
            sessionQueue.async { [weak self] in
                guard let self, self.session.isRunning else { return }
                self.session.stopRunning()
            }
            stopSimulation()
            stopStatusPolling()
            liveFrameLock.lock()
            lastLiveFrameAt = 0
            lastLiveRender = 0
            liveFrameLock.unlock()
        }
    }

    func switchCamera() {
        guard status.isLive else { return }
        position = (position == .back) ? .front : .back
        sessionQueue.async { [weak self] in
            self?.reconfigureInput()
        }
    }

    // MARK: snapshot

    /// Renders the currently filtered frame at screen resolution and writes
    /// it to the photo library. The completion runs on the main thread.
    func captureSnapshot(completion: @escaping (Bool) -> Void) {
        let bounds = UIScreen.main.bounds
        let scale = max(1, UIScreen.main.scale)

        // The sensor pipeline is 4:3, so take the snapshot at the screen's
        // long edge in device pixels and match the same aspect.
        let pixelWidth = max(bounds.width, bounds.height) * scale
        let pixelHeight = pixelWidth * 0.75

        renderer.snapshot(pixelWidth: pixelWidth, pixelHeight: pixelHeight) { image in
            guard let image else {
                completion(false)
                return
            }
            SnapshotSaver.save(image, completion: completion)
        }
    }

    // MARK: status polling

    private func startStatusPolling() {
        guard statusTimer == nil else { return }
        refreshStatus()
        let timer = Timer(timeInterval: 0.12, repeats: true) { [weak self] _ in
            self?.refreshStatus()
        }
        RunLoop.main.add(timer, forMode: .common)
        statusTimer = timer
    }

    private func stopStatusPolling() {
        statusTimer?.invalidate()
        statusTimer = nil
    }

    private func refreshStatus() {
        var raw = CameraEffectState()
        PlaygroundCameraReadState(&raw)
        status.apply(raw)
        checkLiveFeedLiveness()
    }

    /// Live status is sticky until the app returns to the foreground. If the
    /// capture session stops delivering frames (interruption, configuration
    /// change, camera switch), keep a rendered frame on screen by falling back
    /// to the simulated feed instead of leaving the preview black. When live
    /// frames return, `captureOutput` flips the feed back automatically.
    private func checkLiveFeedLiveness() {
        guard viewActive, status.isLive else { return }

        if isLiveFeedRecent() {
            stopSimulation()
        } else {
            startSimulation()
        }
    }

    private func isLiveFeedRecent() -> Bool {
        liveFrameLock.lock()
        defer { liveFrameLock.unlock() }
        return lastLiveFrameAt > 0 && CFAbsoluteTimeGetCurrent() - lastLiveFrameAt <= 1.0
    }

    // MARK: live camera

    private func prepareCameraIfAvailable() {
        guard AVCaptureDevice.default(for: .video) != nil else {
            /* No camera hardware (for example the Simulator): stay on the
             * simulated LCARS sensor feed. */
            return
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureLiveCamera()

        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if granted {
                        self.configureLiveCamera()
                    } else {
                        self.status.setDenied(true)
                    }
                }
            }

        default:
            status.setDenied(true)
        }
    }

    private func configureLiveCamera() {
        sessionQueue.async { [weak self] in
            guard let self, !self.hasConfiguredCamera else { return }
            self.hasConfiguredCamera = true

            self.session.beginConfiguration()
            if self.session.canSetSessionPreset(.hd1280x720) {
                self.session.sessionPreset = .hd1280x720
            }

            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
            output.setSampleBufferDelegate(self, queue: self.videoQueue)
            if self.session.canAddOutput(output) {
                self.session.addOutput(output)
                self.videoOutput = output
            }

            self.attachCurrentCameraInput()
            self.session.commitConfiguration()

            if self.videoOutput != nil && self.currentInput != nil {
                self.session.startRunning()
            } else {
                DispatchQueue.main.async { [weak self] in
                    self?.status.setDenied(true)
                }
            }
        }
    }

    private func reconfigureInput() {
        let wasRunning = session.isRunning
        if wasRunning {
            session.stopRunning()
        }
        session.beginConfiguration()
        if let existing = currentInput {
            session.removeInput(existing)
            currentInput = nil
        }
        attachCurrentCameraInput()
        session.commitConfiguration()
        if wasRunning {
            session.startRunning()
        }
    }

    /// Must be called on `sessionQueue` inside a configuration block.
    private func attachCurrentCameraInput() {
        let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
            ?? AVCaptureDevice.default(for: .video)

        guard let device else { return }

        do {
            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) {
                session.addInput(input)
                currentInput = input
            }
        } catch {
            return
        }

        if let connection = videoOutput?.connection(with: .video) {
            if connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = (position == .front)
            }
        }
    }

    // MARK: simulation feed

    private func startSimulation() {
        simulationLock.lock()
        if simulationOn {
            simulationLock.unlock()
            return
        }
        simulationOn = true
        simulationLock.unlock()

        let timer = DispatchSource.makeTimerSource(queue: simQueue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(42), leeway: .milliseconds(4))
        timer.setEventHandler { [weak self] in
            guard let self, self.isSimulationEnabled() else { return }

            let now = CFAbsoluteTimeGetCurrent()
            let image = SimulatedFeed.shared.image(at: now)
            self.renderer.process(source: image, time: now) { [weak self] cgImage in
                self?.publishFrame(cgImage)
            }
        }
        simulationTimer = timer
        timer.resume()
    }

    private func stopSimulation() {
        setSimulationEnabled(false)
        simulationTimer?.cancel()
        simulationTimer = nil
    }

    private func useLiveFeed() {
        stopSimulation()
        status.setLive(true)
        refreshStatus()
    }

    private func recordLiveFrame(at time: CFTimeInterval) {
        liveFrameLock.lock()
        lastLiveRender = time
        lastLiveFrameAt = time
        liveFrameLock.unlock()
    }
}

// MARK: - Capture delegate

extension CameraFeed: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let now = CFAbsoluteTimeGetCurrent()
        liveFrameLock.lock()
        let shouldRender = now - lastLiveRender >= 1.0 / 24.0
        liveFrameLock.unlock()
        guard shouldRender else { return }
        recordLiveFrame(at: now)

        if !status.isLive {
            DispatchQueue.main.async { [weak self] in
                self?.useLiveFeed()
            }
        }

        let source = CIImage(cvPixelBuffer: pixelBuffer)
        renderer.process(source: source, time: now) { [weak self] cgImage in
            self?.publishFrame(cgImage)
        }
    }
}

// MARK: - SwiftUI preview

struct CameraPreviewView: View {
    @ObservedObject var feed: CameraFeed

    var body: some View {
        if let frame = feed.displayedFrame {
            Image(decorative: frame, scale: 1, orientation: .up)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        } else {
            Color.black
        }
    }
}

// MARK: - Effect state & Core Image pipeline

private struct EffectState {
    let filter: Int
    let intensity: Double
    let tint: CIColor?
    let scanlines: Double
    let warp: Double
    let posterize: Double
    let glitch: Double
    let pulse: Double
    let mirror: Bool
    let zoom: Double
    let asciiOn: Bool
    let asciiColumns: Int
    let asciiRows: Int
    let asciiRamp: Int
    let particles: Int

    init(_ raw: CameraEffectState) {
        filter = Int(raw.filter)
        intensity = Double(raw.intensity) / 100.0
        if raw.tintSet != 0 {
            tint = CIColor(red: CGFloat(raw.tintR) / 255.0,
                           green: CGFloat(raw.tintG) / 255.0,
                           blue: CGFloat(raw.tintB) / 255.0,
                           alpha: 1)
        } else {
            tint = nil
        }
        scanlines = Double(raw.scanlines) / 100.0
        warp = Double(raw.warp) / 100.0
        posterize = Double(raw.posterize)
        glitch = Double(raw.glitch) / 100.0
        pulse = Double(raw.pulse)
        mirror = raw.mirror != 0
        zoom = Double(raw.zoom) / 100.0
        asciiOn = raw.asciiOn != 0
        asciiColumns = max(1, Int(raw.asciiColumns))
        asciiRows = max(1, Int(raw.asciiRows))
        asciiRamp = Int(raw.asciiRamp)
        particles = Int(raw.particles)
    }
}

final class FrameRenderer {
    private let context: CIContext
    private let targetSize = CGSize(width: 800, height: 600)
    var tuningProvider: (() -> CameraFeed.RenderTuning)?

    private let renderLock = NSLock()

    private let lastFrameLock = NSLock()
    private var lastSource: CIImage?
    private var lastTime: TimeInterval = 0
    private let snapshotQueue = DispatchQueue(label: "lcars.camera.snapshot", qos: .userInitiated)

    init() {
        context = CIContext(options: [.cacheIntermediates: false])
    }

    func process(source: CIImage, time: TimeInterval, completion: @escaping (CGImage) -> Void) {
        remember(source: source, time: time)

        autoreleasepool {
            if let cgImage = render(source: source, time: time, pixelSize: targetSize) {
                completion(cgImage)
            }
        }
    }

    /// Re-renders the most recent source frame through the same filter
    /// pipeline at the requested pixel size, for the snapshot control.
    /// The completion runs on the main thread with nil when no frame has
    /// been captured yet.
    func snapshot(pixelWidth: CGFloat, pixelHeight: CGFloat,
                  completion: @escaping (UIImage?) -> Void) {
        lastFrameLock.lock()
        let source = lastSource
        let time = lastTime
        lastFrameLock.unlock()

        guard let source else {
            DispatchQueue.main.async { completion(nil) }
            return
        }

        snapshotQueue.async { [weak self] in
            guard let self else { return }
            let cgImage = self.render(source: source,
                                      time: time,
                                      pixelSize: CGSize(width: pixelWidth, height: pixelHeight))
            DispatchQueue.main.async {
                completion(cgImage.map { UIImage(cgImage: $0) })
            }
        }
    }

    private func remember(source: CIImage, time: TimeInterval) {
        lastFrameLock.lock()
        lastSource = source
        lastTime = time
        lastFrameLock.unlock()
    }

    private func render(source: CIImage, time: TimeInterval, pixelSize: CGSize) -> CGImage? {
        renderLock.lock()
        defer { renderLock.unlock() }

        var raw = CameraEffectState()
        PlaygroundCameraReadState(&raw)
        let state = EffectState(raw)
        let tuning = tuningProvider?() ?? CameraFeed.RenderTuning(brightness: 0, contrast: 0, density: 1, zoom: 1)

        let targetRect = CGRect(origin: .zero, size: pixelSize)
        let normalized = normalize(source, to: pixelSize)
        var output = applyEffects(to: normalized, state: state, time: time, extent: targetRect)
            .clampedToExtent()

        // Pinch zoom from the LCARS tuning console, on top of cam_zoom().
        if tuning.zoom > 1.001 {
            output = pinchZoom(output, scale: tuning.zoom, extent: targetRect)
        }

        // Brightness / contrast tuning, after the program's own effects so
        // the console always has the last word on exposure.
        if tuning.brightness != 0 || tuning.contrast != 0 {
            output = colorControls(output,
                                   saturation: 1.0,
                                   brightness: tuning.brightness * 0.5,
                                   contrast: 1 + tuning.contrast)
        }

        output = output.cropped(to: targetRect)

        guard let cgImage = context.createCGImage(output, from: targetRect) else { return nil }

        // The ASCII compositor turns the filtered frame into an LCARS glyph
        // field driven by cam_ascii()/cam_density()/cam_ramp().
        if state.asciiOn {
            let style = CameraFilter.forCameraEffect(state.filter)
            let ramp = AsciiRamp.safe(state.asciiRamp).glyphs
            let columns = min(140, max(1, Int((Double(state.asciiColumns) * tuning.density).rounded())))
            let rows = min(110, max(1, Int((Double(state.asciiRows) * tuning.density).rounded())))
            let frame = AsciiArtEngine.makeFrame(cgImage: cgImage,
                                                 columns: columns,
                                                 rows: rows,
                                                 filter: style,
                                                 ramp: ramp)
            if let asciiImage = AsciiFrameRenderer.image(frame: frame,
                                                         palette: style.palette,
                                                         pixelSize: pixelSize) {
                return asciiImage
            }
        }

        return cgImage
    }

    // Centered scale used by the tuning console's pinch zoom.
    private func pinchZoom(_ image: CIImage, scale: Double, extent: CGRect) -> CIImage {
        let s = CGFloat(min(max(scale, 1.0), 2.5))
        let scaled = image.transformed(by: CGAffineTransform(scaleX: s, y: s))
        let tx = extent.midX * (1 - s)
        let ty = extent.midY * (1 - s)
        return scaled.transformed(by: CGAffineTransform(translationX: tx, y: ty))
    }

    // Center-crop the source to 4:3 and scale it to the working size.
    private func normalize(_ source: CIImage, to targetSize: CGSize) -> CIImage {
        let extent = source.extent
        guard extent.width > 1, extent.height > 1 else { return source }

        let targetRect = CGRect(origin: .zero, size: targetSize)
        let targetAspect = targetSize.width / targetSize.height
        let sourceAspect = extent.width / extent.height
        let crop: CGRect

        if sourceAspect > targetAspect {
            let newWidth = extent.height * targetAspect
            crop = CGRect(x: extent.midX - newWidth / 2,
                          y: extent.minY,
                          width: newWidth,
                          height: extent.height)
        } else {
            let newHeight = extent.width / targetAspect
            crop = CGRect(x: extent.minX,
                          y: extent.midY - newHeight / 2,
                          width: extent.width,
                          height: newHeight)
        }

        let cropped = source.cropped(to: crop)
        let translated = cropped.transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
        let scaled = translated.transformed(by: CGAffineTransform(scaleX: targetSize.width / crop.width,
                                                                  y: targetSize.height / crop.height))
        return scaled.cropped(to: targetRect)
    }

    private func applyEffects(to input: CIImage, state: EffectState, time: TimeInterval, extent: CGRect) -> CIImage {
        var image = input.clampedToExtent()
        let intensity = min(max(state.intensity, 0), 1)

        // Pulsing reduces the effective intensity in a wave.
        var pulseFactor = 1.0
        if state.pulse > 0.5 {
            let phase = time * state.pulse * 0.11
            pulseFactor = 0.62 + 0.38 * (0.5 + 0.5 * sin(phase))
        }
        let eff = intensity * pulseFactor

        if state.mirror {
            image = flipHorizontal(image, extent: extent).clampedToExtent()
        }

        if state.zoom > 1.001 {
            image = zoom(image, scale: 1 + (state.zoom - 1) * eff, extent: extent).clampedToExtent()
        }

        if state.warp > 0.001 {
            image = warp(image, amount: state.warp * eff, extent: extent).clampedToExtent()
        }

        switch state.filter {
        case 1: // Red Alert
            image = monochrome(image,
                               color: state.tint ?? CIColor(red: 1.0, green: 0.16, blue: 0.08),
                               intensity: 0.94 * eff)
            image = colorControls(image, saturation: 0.85, brightness: 0.02 * eff, contrast: 1 + 0.32 * eff)

        case 2: // Vulcan scan
            image = monochrome(image,
                               color: state.tint ?? CIColor(red: 0.32, green: 0.72, blue: 1.0),
                               intensity: 0.82 * eff)
            image = colorControls(image, saturation: 0.9, brightness: 0.0, contrast: 1 + 0.24 * eff)

        case 3: // Warp drive
            image = colorControls(image, saturation: 1.0 + 0.2 * eff, brightness: 0.02 * eff, contrast: 1 + 0.16 * eff)

        case 4: // Borg collective
            image = monochrome(image,
                               color: state.tint ?? CIColor(red: 0.22, green: 0.95, blue: 0.35),
                               intensity: 0.92 * eff)
            image = colorControls(image, saturation: 0.8, brightness: 0.0, contrast: 1 + 0.30 * eff)
            image = pixellate(image, scale: 2 + state.glitch * 15 * eff, extent: extent)

        case 5: // Hologram
            image = monochrome(image,
                               color: state.tint ?? CIColor(red: 0.30, green: 0.88, blue: 1.0),
                               intensity: 0.84 * eff)
            image = bloom(image, intensity: 0.6 * eff, radius: 6)
            image = colorControls(image, saturation: 0.9, brightness: 0.02 * eff, contrast: 1 + 0.18 * eff)

        case 6: // Thermal
            image = falseColor(image,
                               dark: CIColor(red: 0.02, green: 0.02, blue: 0.14),
                               hot: CIColor(red: 1.0, green: 0.86, blue: 0.24))
            image = colorControls(image, saturation: 1.0, brightness: 0.0, contrast: 1 + 0.26 * eff)

        case 7: // Mirror universe
            image = monochrome(image,
                               color: state.tint ?? CIColor(red: 1.0, green: 0.68, blue: 0.28),
                               intensity: 0.76 * eff)
            image = colorControls(image, saturation: 0.95, brightness: 0.01, contrast: 1 + 0.24 * eff)

        case 8: // Subspace
            image = monochrome(image,
                               color: state.tint ?? CIColor(red: 0.85, green: 0.30, blue: 1.0),
                               intensity: 0.58 * eff)
            image = colorControls(image, saturation: 1.0, brightness: 0.0, contrast: 1 + 0.22 * eff)

        default: // Standard: optional tint wash
            if let tint = state.tint {
                image = colorCast(image, tint: tint, amount: 0.55 * eff)
            }
            if intensity < 0.999 {
                image = colorControls(image,
                                      saturation: 1.0,
                                      brightness: (intensity - 1) * 0.15,
                                      contrast: 1.0)
            }
        }

        if state.posterize >= 2 {
            image = posterize(image, levels: max(2, state.posterize))
        }

        if state.glitch > 0.001 {
            image = glitch(image, amount: state.glitch * eff, time: time, extent: extent)
        }

        if state.filter != 0 || state.warp > 0.001 || state.glitch > 0.001 {
            image = vignette(image, intensity: 0.5 * eff)
        }

        return image.cropped(to: extent)
    }

    // MARK: helpers

    private func flipHorizontal(_ image: CIImage, extent: CGRect) -> CIImage {
        image.transformed(by: CGAffineTransform(scaleX: -1, y: 1))
            .transformed(by: CGAffineTransform(translationX: extent.width, y: 0))
    }

    private func zoom(_ image: CIImage, scale: Double, extent: CGRect) -> CIImage {
        let s = CGFloat(scale)
        let scaled = image.transformed(by: CGAffineTransform(scaleX: s, y: s))
        let tx = extent.midX * (1 - s)
        let ty = extent.midY * (1 - s)
        return scaled.transformed(by: CGAffineTransform(translationX: tx, y: ty))
    }

    private func warp(_ image: CIImage, amount: Double, extent: CGRect) -> CIImage {
        var output = image
        let center = CIVector(x: extent.midX, y: extent.midY)
        let radius = min(extent.width, extent.height) * 0.56

        if let twirl = CIFilter(name: "CITwirlDistortion", parameters: [
            kCIInputImageKey: output,
            kCIInputCenterKey: center,
            kCIInputRadiusKey: radius,
            kCIInputAngleKey: 0.15 + amount * 3.0,
        ]), let result = twirl.outputImage {
            output = result
        }

        if let zoomBlur = CIFilter(name: "CIZoomBlur", parameters: [
            kCIInputImageKey: output,
            kCIInputCenterKey: center,
            "inputAmount": 2 + amount * 46,
        ]), let result = zoomBlur.outputImage {
            output = result
        }

        return output.clampedToExtent()
    }

    private func monochrome(_ image: CIImage, color: CIColor, intensity: Double) -> CIImage {
        let filter = CIFilter(name: "CIColorMonochrome", parameters: [
            kCIInputImageKey: image,
            kCIInputColorKey: color,
            kCIInputIntensityKey: min(max(intensity, 0), 1),
        ])
        return filter?.outputImage ?? image
    }

    private func colorControls(_ image: CIImage, saturation: Double, brightness: Double, contrast: Double) -> CIImage {
        let filter = CIFilter(name: "CIColorControls", parameters: [
            kCIInputImageKey: image,
            kCIInputSaturationKey: saturation,
            kCIInputBrightnessKey: brightness,
            kCIInputContrastKey: contrast,
        ])
        return filter?.outputImage ?? image
    }

    private func colorCast(_ image: CIImage, tint: CIColor, amount: Double) -> CIImage {
        let mix = CGFloat(min(max(amount, 0), 1))
        let r = tint.red
        let g = tint.green
        let b = tint.blue

        let filter = CIFilter(name: "CIColorMatrix", parameters: [
            kCIInputImageKey: image,
            "inputRVector": CIVector(x: (1 - mix) + mix * r, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: (1 - mix) + mix * g, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: (1 - mix) + mix * b, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0),
        ])
        return filter?.outputImage ?? image
    }

    private func posterize(_ image: CIImage, levels: Double) -> CIImage {
        let filter = CIFilter(name: "CIColorPosterize", parameters: [
            kCIInputImageKey: image,
            "inputLevels": max(2, levels),
        ])
        return filter?.outputImage ?? image
    }

    private func pixellate(_ image: CIImage, scale: Double, extent: CGRect) -> CIImage {
        guard scale > 1.5 else { return image }
        let filter = CIFilter(name: "CIPixellate", parameters: [
            kCIInputImageKey: image,
            kCIInputCenterKey: CIVector(x: extent.midX, y: extent.midY),
            kCIInputScaleKey: min(scale, 28),
        ])
        return filter?.outputImage ?? image
    }

    private func bloom(_ image: CIImage, intensity: Double, radius: Double) -> CIImage {
        let filter = CIFilter(name: "CIBloom", parameters: [
            kCIInputImageKey: image,
            kCIInputIntensityKey: intensity,
            kCIInputRadiusKey: radius,
        ])
        return filter?.outputImage ?? image
    }

    private func falseColor(_ image: CIImage, dark: CIColor, hot: CIColor) -> CIImage {
        let filter = CIFilter(name: "CIFalseColor", parameters: [
            kCIInputImageKey: image,
            "inputColor0": dark,
            "inputColor1": hot,
        ])
        return filter?.outputImage ?? image
    }

    private func vignette(_ image: CIImage, intensity: Double) -> CIImage {
        let filter = CIFilter(name: "CIVignette", parameters: [
            kCIInputImageKey: image,
            kCIInputIntensityKey: intensity,
            kCIInputRadiusKey: 1.4,
        ])
        return filter?.outputImage ?? image
    }

    private func channel(_ image: CIImage, red: CGFloat, green: CGFloat, blue: CGFloat) -> CIImage {
        let filter = CIFilter(name: "CIColorMatrix", parameters: [
            kCIInputImageKey: image,
            "inputRVector": CIVector(x: red, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: green, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: blue, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0),
        ])
        return filter?.outputImage ?? image
    }

    private func glitch(_ image: CIImage, amount: Double, time: TimeInterval, extent: CGRect) -> CIImage {
        let dx = CGFloat(amount * 24)
        guard dx > 0.2 else { return image }

        let jitter = CGFloat(sin(time * 37.0)) * dx * 0.35
        let shifted = image
            .transformed(by: CGAffineTransform(translationX: jitter, y: 0))
            .clampedToExtent()

        let redCopy = channel(shifted, red: 1, green: 0, blue: 0)
            .transformed(by: CGAffineTransform(translationX: dx * 0.55, y: 0))
            .clampedToExtent()

        let cyanCopy = channel(shifted, red: 0, green: 1, blue: 1)
            .transformed(by: CGAffineTransform(translationX: -dx * 0.55, y: 0))
            .clampedToExtent()

        var output = CIFilter(name: "CIAdditionCompositing", parameters: [
            kCIInputImageKey: redCopy,
            kCIInputBackgroundImageKey: cyanCopy,
        ])?.outputImage ?? shifted

        // A drifting horizontal tear band strengthens the interference look.
        let bandHeight = max(2, extent.height * CGFloat(0.018 + 0.032 * amount))
        let sweep = (sin(time * 11.3) + 1) * 0.5
        let bandY = extent.minY + CGFloat(sweep) * (extent.height - bandHeight)
        let bandRect = CGRect(x: extent.minX, y: bandY, width: extent.width, height: bandHeight)
        let bandOffset = dx * (sin(time * 8.7) >= 0 ? 1 : -1)
        let band = shifted
            .cropped(to: bandRect)
            .transformed(by: CGAffineTransform(translationX: bandOffset, y: 0))

        if let composite = CIFilter(name: "CISourceOverCompositing", parameters: [
            kCIInputImageKey: band,
            kCIInputBackgroundImageKey: output,
        ])?.outputImage {
            output = composite
        }

        return output.clampedToExtent()
    }
}

// MARK: - Simulated LCARS sensor feed

private final class SimulatedFeed {
    static let shared = SimulatedFeed()

    private let size = CGSize(width: 800, height: 600)
    private var baseImage: CGImage?
    private var stars: [Star] = []

    private struct Star {
        let x: CGFloat
        let y: CGFloat
        let radius: CGFloat
        let brightness: CGFloat
        let speed: Double
        let phase: Double
        let warm: Bool
    }

    private init() {
        var seed: UInt64 = 0x4C43415253 /* "LCARS" */
        func random() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) & 0xFFFF) / CGFloat(0xFFFF)
        }

        for _ in 0..<84 {
            stars.append(Star(x: 18 + random() * (size.width - 36),
                              y: 26 + random() * (size.height - 120),
                              radius: 0.7 + random() * 1.4,
                              brightness: 0.35 + random() * 0.55,
                              speed: 0.6 + Double(random()) * 2.4,
                              phase: Double(random()) * .pi * 2,
                              warm: random() > 0.68))
        }
    }

    func image(at time: TimeInterval) -> CIImage {
        if baseImage == nil {
            baseImage = drawBase()
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { context in
            let cg = context.cgContext

            if let baseImage {
                cg.draw(baseImage, in: CGRect(origin: .zero, size: size))
            }

            drawDynamic(cg: cg, time: time)
        }

        return CIImage(cgImage: image.cgImage!)
    }

    private func drawBase() -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { _ in
            let background = UIColor(red: 0.008, green: 0.014, blue: 0.032, alpha: 1)
            background.setFill()
            UIBezierPath(rect: CGRect(origin: .zero, size: size)).fill()

            // Telemetry grid
            for x in stride(from: 0.0, through: Double(size.width), by: 40.0) {
                let major = Int(x) % 120 == 0
                let color = UIColor(red: 0.30, green: 0.48, blue: 0.72, alpha: major ? 0.28 : 0.12)
                color.setStroke()
                let line = UIBezierPath()
                line.move(to: CGPoint(x: x, y: 0))
                line.addLine(to: CGPoint(x: x, y: size.height))
                line.lineWidth = major ? 1.2 : 0.7
                line.stroke()
            }
            for y in stride(from: 0.0, through: Double(size.height), by: 40.0) {
                let major = Int(y) % 120 == 0
                let color = UIColor(red: 0.30, green: 0.48, blue: 0.72, alpha: major ? 0.28 : 0.12)
                color.setStroke()
                let line = UIBezierPath()
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: size.width, y: y))
                line.lineWidth = major ? 1.2 : 0.7
                line.stroke()
            }

            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.46)

            // Crosshairs
            let cross = UIBezierPath()
            cross.move(to: CGPoint(x: 28, y: center.y))
            cross.addLine(to: CGPoint(x: size.width - 28, y: center.y))
            cross.move(to: CGPoint(x: center.x, y: 26))
            cross.addLine(to: CGPoint(x: center.x, y: size.height - 78))
            cross.lineWidth = 1
            UIColor(red: 0.45, green: 0.86, blue: 0.92, alpha: 0.20).setStroke()
            cross.stroke()

            // Concentric sensor rings
            let ringSpecs: [(CGFloat, CGFloat, UIColor)] = [
                (214, 2.4, UIColor(red: 1.0, green: 0.61, blue: 0.0, alpha: 0.55)),
                (178, 1.4, UIColor(red: 0.58, green: 0.77, blue: 0.98, alpha: 0.42)),
                (122, 1.1, UIColor(red: 0.60, green: 0.60, blue: 0.80, alpha: 0.32)),
                (64, 1.0, UIColor(red: 1.0, green: 0.78, blue: 0.55, alpha: 0.24)),
            ]
            for (radius, width, color) in ringSpecs {
                let ring = UIBezierPath(ovalIn: CGRect(x: center.x - radius,
                                                       y: center.y - radius,
                                                       width: radius * 2,
                                                       height: radius * 2))
                color.setStroke()
                ring.lineWidth = width
                ring.stroke()
            }

            // Radial ticks around the outer ring
            for index in 0..<36 {
                let angle = CGFloat(index) * (.pi * 2 / 36)
                let inner = 194.0
                let outer = index % 3 == 0 ? 212.0 : 204.0
                let tick = UIBezierPath()
                tick.move(to: CGPoint(x: center.x + cos(angle) * inner,
                                      y: center.y + sin(angle) * inner))
                tick.addLine(to: CGPoint(x: center.x + cos(angle) * outer,
                                         y: center.y + sin(angle) * outer))
                tick.lineWidth = index % 3 == 0 ? 2.2 : 1.2
                UIColor(red: 1.0, green: 0.61, blue: 0.0, alpha: 0.52).setStroke()
                tick.stroke()
            }

            // Thick LCARS-style arc caps on the outer ring
            let arcSpecs: [(CGFloat, CGFloat, UIColor)] = [
                (-1.20, -0.55, UIColor(red: 1.0, green: 0.61, blue: 0.0, alpha: 0.85)),
                (0.42, 1.05, UIColor(red: 0.80, green: 0.40, blue: 0.40, alpha: 0.80)),
                (1.75, 2.20, UIColor(red: 0.58, green: 0.77, blue: 0.98, alpha: 0.75)),
            ]
            for (start, end, color) in arcSpecs {
                let arc = UIBezierPath(arcCenter: center,
                                       radius: 236,
                                       startAngle: start,
                                       endAngle: end,
                                       clockwise: true)
                arc.lineWidth = 8
                arc.lineCapStyle = .round
                color.setStroke()
                arc.stroke()
            }

            // LCARS footer blocks inside the sensor image
            let blocks: [(CGFloat, CGFloat, UIColor)] = [
                (28, 190, UIColor(red: 1.0, green: 0.61, blue: 0.0, alpha: 0.92)),
                (228, 82, UIColor(red: 1.0, green: 0.78, blue: 0.55, alpha: 0.88)),
                (320, 92, UIColor(red: 0.60, green: 0.60, blue: 0.80, alpha: 0.88)),
                (422, 94, UIColor(red: 0.80, green: 0.40, blue: 0.40, alpha: 0.86)),
                (526, 150, UIColor(red: 0.58, green: 0.77, blue: 0.98, alpha: 0.84)),
            ]
            for (x, width, color) in blocks {
                let block = UIBezierPath(roundedRect: CGRect(x: x, y: 556, width: width, height: 16),
                                         cornerRadius: 8)
                color.setFill()
                block.fill()
            }
        }
        return image.cgImage
    }

    private func drawDynamic(cg: CGContext, time: TimeInterval) {
        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.46)

        // Twinkling stars
        for star in stars {
            let twinkle = 0.30 + 0.60 * (0.5 + 0.5 * sin(time * star.speed + star.phase))
            let color = star.warm
                ? UIColor(red: 1.0, green: 0.80, blue: 0.55, alpha: CGFloat(twinkle * star.brightness))
                : UIColor(red: 0.80, green: 0.88, blue: 1.0, alpha: CGFloat(twinkle * star.brightness))
            color.setFill()
            cg.fillEllipse(in: CGRect(x: star.x - star.radius,
                                      y: star.y - star.radius,
                                      width: star.radius * 2,
                                      height: star.radius * 2))
        }

        // Radar sweep wedge
        let sweepAngle = CGFloat(time * 1.55) - .pi / 2
        let wedge = UIBezierPath()
        wedge.move(to: center)
        wedge.addArc(withCenter: center,
                     radius: 214,
                     startAngle: sweepAngle - 0.36,
                     endAngle: sweepAngle,
                     clockwise: true)
        wedge.close()
        UIColor(red: 1.0, green: 0.61, blue: 0.0, alpha: 0.13).setFill()
        wedge.fill()

        let edge = UIBezierPath()
        edge.move(to: center)
        edge.addLine(to: CGPoint(x: center.x + cos(sweepAngle) * 214,
                                 y: center.y + sin(sweepAngle) * 214))
        edge.lineWidth = 2
        UIColor(red: 1.0, green: 0.61, blue: 0.0, alpha: 0.70).setStroke()
        edge.stroke()

        // Orbiting contact blips
        let blipSpecs: [(CGFloat, Double, Double, UIColor)] = [
            (148, 0.9, 0.4, UIColor(red: 1.0, green: 0.61, blue: 0.0, alpha: 0.92)),
            (102, -1.4, 1.8, UIColor(red: 1.0, green: 0.78, blue: 0.55, alpha: 0.90)),
            (56, 2.1, 3.3, UIColor(red: 0.45, green: 0.86, blue: 0.92, alpha: 0.92)),
            (176, -0.6, 5.0, UIColor(red: 0.80, green: 0.40, blue: 0.40, alpha: 0.85)),
        ]
        for (radius, speed, phase, color) in blipSpecs {
            let angle = CGFloat(time * speed + phase)
            let point = CGPoint(x: center.x + cos(angle) * radius,
                                y: center.y + sin(angle) * radius)
            color.setFill()
            cg.fillEllipse(in: CGRect(x: point.x - 3.4, y: point.y - 3.4, width: 6.8, height: 6.8))

            color.withAlphaComponent(0.32).setStroke()
            let halo = UIBezierPath(ovalIn: CGRect(x: point.x - 8, y: point.y - 8, width: 16, height: 16))
            halo.lineWidth = 1.2
            halo.stroke()
        }

        // Rolling scan line
        let lineY = CGFloat(time * 74).truncatingRemainder(dividingBy: Double(size.height - 96)) + 28
        UIColor(red: 0.45, green: 0.86, blue: 0.92, alpha: 0.075).setFill()
        cg.fill(CGRect(x: 20, y: lineY - 9, width: size.width - 40, height: 9))
        UIColor(red: 0.45, green: 0.86, blue: 0.92, alpha: 0.34).setFill()
        cg.fill(CGRect(x: 20, y: lineY, width: size.width - 40, height: 2))

        // Telemetry waveform
        let wave = UIBezierPath()
        let baseY: CGFloat = 524
        var x: CGFloat = 28
        var first = true
        while x <= size.width - 28 {
            let y = baseY
                + CGFloat(sin(Double(x) * 0.046 + time * 4.4)) * 11
                + CGFloat(sin(Double(x) * 0.011 - time * 1.6)) * 6
            if first {
                wave.move(to: CGPoint(x: x, y: y))
                first = false
            } else {
                wave.addLine(to: CGPoint(x: x, y: y))
            }
            x += 4
        }
        wave.lineWidth = 1.6
        UIColor(red: 0.45, green: 0.86, blue: 0.92, alpha: 0.62).setStroke()
        wave.stroke()
    }
}

// MARK: - Photo library writer

enum SnapshotSaver {
    static func save(_ image: UIImage, completion: @escaping (Bool) -> Void) {
        switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
        case .authorized, .limited:
            write(image, completion: completion)

        case .notDetermined:
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { newStatus in
                if newStatus == .authorized || newStatus == .limited {
                    write(image, completion: completion)
                } else {
                    DispatchQueue.main.async { completion(false) }
                }
            }

        default:
            DispatchQueue.main.async { completion(false) }
        }
    }

    private static func write(_ image: UIImage, completion: @escaping (Bool) -> Void) {
        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.creationRequestForAsset(from: image)
        }, completionHandler: { success, _ in
            DispatchQueue.main.async { completion(success) }
        })
    }
}
