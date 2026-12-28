//
//  ASCIIClipRecorder.swift
//  Unix C Playground
//
//  Composes the rendered ASCII feed and particle field into a short Photos clip.
//

import AVFoundation
import Photos
import SwiftUI
import UIKit

final class ASCIIClipRecorder: ObservableObject {
    @Published private(set) var isStarting = false
    @Published private(set) var isRecording = false
    @Published private(set) var isFinalizing = false
    @Published private(set) var elapsedTime: TimeInterval = 0
    @Published private(set) var message: String?

    private let writerQueue = DispatchQueue(label: "lcars.camera.clip-writer", qos: .userInitiated)
    private let width = 640
    private let height = 480
    private let frameRate: Int32 = 30
    private let maximumDuration: TimeInterval = 30

    private weak var feed: CameraFeed?
    private weak var status: CameraStatusModel?
    private var writer: AVAssetWriter?
    private var writerInput: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var outputURL: URL?
    private var frameTimer: DispatchSourceTimer?
    private var recordingStartTime: CFTimeInterval = 0
    private var lastElapsedUpdate: TimeInterval = 0
    private var frameCount: Int64 = 0
    private var queueRecording = false

    func toggle(feed: CameraFeed, status: CameraStatusModel) {
        guard !isStarting, !isFinalizing else { return }
        if isRecording {
            stop()
        } else {
            requestPhotoAccessAndStart(feed: feed, status: status)
        }
    }

    func stop() {
        guard isRecording else { return }
        isRecording = false
        isFinalizing = true
        let duration = elapsedTime
        writerQueue.async { [weak self] in
            self?.finishRecordingOnQueue(elapsed: duration)
        }
    }

    func dismissMessage() {
        message = nil
    }

    private func requestPhotoAccessAndStart(feed: CameraFeed, status: CameraStatusModel) {
        isStarting = true
        message = nil

        let authorization = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        switch authorization {
        case .authorized, .limited:
            beginRecording(feed: feed, status: status)
        case .notDetermined:
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] newAuthorization in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if newAuthorization == .authorized || newAuthorization == .limited {
                        self.beginRecording(feed: feed, status: status)
                    } else {
                        self.isStarting = false
                        self.message = "Photo access is needed to save the clip."
                    }
                }
            }
        default:
            isStarting = false
            message = "Allow Photos access in Settings to save a clip."
        }
    }

    private func beginRecording(feed: CameraFeed, status: CameraStatusModel) {
        do {
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("LCARS-\(UUID().uuidString).mov")
            let newWriter = try AVAssetWriter(outputURL: url, fileType: .mov)
            newWriter.shouldOptimizeForNetworkUse = true

            let settings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height
            ]
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
            input.expectsMediaDataInRealTime = true
            guard newWriter.canAdd(input) else {
                throw NSError(domain: "ASCIIClipRecorder", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: "The video encoder is unavailable."])
            }
            newWriter.add(input)

            let attributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
                kCVPixelBufferCGImageCompatibilityKey as String: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
            ]
            let newAdaptor = AVAssetWriterInputPixelBufferAdaptor(
                assetWriterInput: input,
                sourcePixelBufferAttributes: attributes
            )

            guard newWriter.startWriting() else {
                throw newWriter.error ?? NSError(domain: "ASCIIClipRecorder", code: 2,
                                                 userInfo: [NSLocalizedDescriptionKey: "Could not start video recording."])
            }
            newWriter.startSession(atSourceTime: .zero)

            self.feed = feed
            self.status = status
            writer = newWriter
            writerInput = input
            adaptor = newAdaptor
            outputURL = url
            recordingStartTime = CACurrentMediaTime()
            lastElapsedUpdate = 0
            frameCount = 0
            queueRecording = true
            elapsedTime = 0
            isStarting = false
            isRecording = true

            let timer = DispatchSource.makeTimerSource(queue: writerQueue)
            timer.schedule(deadline: .now(), repeating: .nanoseconds(33_333_333), leeway: .milliseconds(3))
            timer.setEventHandler { [weak self] in
                self?.appendFrameOnQueue()
            }
            frameTimer = timer
            timer.resume()
        } catch {
            isStarting = false
            message = "Could not start recording: \(error.localizedDescription)"
        }
    }

    private func appendFrameOnQueue() {
        guard queueRecording,
              let writer,
              let input = writerInput,
              let adaptor else { return }

        let elapsed = CACurrentMediaTime() - recordingStartTime
        guard writer.status == .writing else {
            DispatchQueue.main.async { [weak self] in
                self?.isRecording = false
                self?.isFinalizing = true
            }
            finishRecordingOnQueue(elapsed: elapsed)
            return
        }

        if elapsed >= maximumDuration {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.elapsedTime = self.maximumDuration
                self.isRecording = false
                self.isFinalizing = true
            }
            finishRecordingOnQueue(elapsed: maximumDuration)
            return
        }

        let snapshot: (CGImage?, ParticleMode, LCARSPalette, Double) = DispatchQueue.main.sync { [weak self] in
            guard let self, let feed = self.feed, let status = self.status else {
                return (nil, .off, CameraFilter.forCameraEffect(0).palette, 0)
            }
            let scanlineAmount = min(1, Double(status.scanlines) / 100.0 * Double(status.intensity) / 100.0)
            return (feed.latestRenderedFrame,
                    status.particleMode,
                    CameraFilter.forCameraEffect(status.filterIndex).palette,
                    scanlineAmount)
        }
        guard let image = snapshot.0, input.isReadyForMoreMediaData,
              let pixelBuffer = makePixelBuffer(image: image,
                                                particleMode: snapshot.1,
                                                palette: snapshot.2,
                                                scanlineAmount: snapshot.3,
                                                elapsed: elapsed,
                                                adaptor: adaptor) else { return }

        let presentationTime = CMTime(value: frameCount, timescale: frameRate)
        if adaptor.append(pixelBuffer, withPresentationTime: presentationTime) {
            frameCount += 1
        } else if writer.status == .failed {
            DispatchQueue.main.async { [weak self] in
                self?.isRecording = false
                self?.isFinalizing = true
            }
            finishRecordingOnQueue(elapsed: elapsed)
            return
        }

        if elapsed - lastElapsedUpdate >= 0.1 {
            lastElapsedUpdate = elapsed
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isRecording else { return }
                self.elapsedTime = elapsed
            }
        }
    }

    private func makePixelBuffer(image: CGImage,
                                 particleMode: ParticleMode,
                                 palette: LCARSPalette,
                                 scanlineAmount: Double,
                                 elapsed: TimeInterval,
                                 adaptor: AVAssetWriterInputPixelBufferAdaptor) -> CVPixelBuffer? {
        guard let pool = adaptor.pixelBufferPool else { return nil }
        var optionalBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &optionalBuffer) == kCVReturnSuccess,
              let pixelBuffer = optionalBuffer else { return nil }

        let outputSize = CGSize(width: width, height: height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: outputSize, format: format)
        let composed = renderer.image { renderContext in
            UIColor.black.setFill()
            renderContext.fill(CGRect(origin: .zero, size: outputSize))

            let imageSize = CGSize(width: image.width, height: image.height)
            let scale = max(outputSize.width / imageSize.width, outputSize.height / imageSize.height)
            let drawnSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
            let imageRect = CGRect(x: (outputSize.width - drawnSize.width) / 2,
                                   y: (outputSize.height - drawnSize.height) / 2,
                                   width: drawnSize.width,
                                   height: drawnSize.height)
            UIImage(cgImage: image).draw(in: imageRect)

            if particleMode != .off {
                let particles = ParticleEngine.particles(mode: particleMode,
                                                         time: elapsed,
                                                         aspect: outputSize.width / outputSize.height)
                ParticleEngine.drawUIKit(particles: particles, size: outputSize, palette: palette)
            }

            if scanlineAmount > 0.01 {
                let alpha = min(max(scanlineAmount, 0), 1)
                var y: CGFloat = 0
                while y < outputSize.height {
                    UIColor.black.withAlphaComponent(0.55 * alpha).setFill()
                    renderContext.fill(CGRect(x: 0, y: y, width: outputSize.width, height: 1.1))
                    y += 3
                }
                let bandY = CGFloat((elapsed * 80).truncatingRemainder(dividingBy: Double(outputSize.height)))
                UIColor.white.withAlphaComponent(0.10 * alpha).setFill()
                renderContext.fill(CGRect(x: 0, y: bandY, width: outputSize.width, height: 2))
            }
        }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer),
              let context = CGContext(data: baseAddress,
                                      width: width,
                                      height: height,
                                      bitsPerComponent: 8,
                                      bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGBitmapInfo.byteOrder32Little
                                          .union(CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)).rawValue),
              let cgImage = composed.cgImage else { return nil }

        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        context.draw(cgImage, in: CGRect(origin: .zero, size: outputSize))
        return pixelBuffer
    }

    private func finishRecordingOnQueue(elapsed: TimeInterval) {
        guard queueRecording else { return }
        queueRecording = false
        frameTimer?.cancel()
        frameTimer = nil

        guard let writer, let input = writerInput, let url = outputURL else {
            completeRecording(message: "The clip could not be created.", url: outputURL)
            return
        }

        input.markAsFinished()
        let capturedFrameCount = frameCount
        writer.finishWriting { [weak self] in
            guard let self else { return }
            guard writer.status == .completed, capturedFrameCount > 0 else {
                self.completeRecording(message: "The clip could not be created.", url: url)
                return
            }

            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            } completionHandler: { success, error in
                let result = success
                    ? "Clip saved to Photos."
                    : "Could not save the clip: \(error?.localizedDescription ?? "Photos was unavailable.")"
                self.completeRecording(message: result, url: url)
            }
        }
    }

    private func completeRecording(message: String, url: URL?) {
        writerQueue.async { [weak self] in
            guard let self else { return }
            if let url { try? FileManager.default.removeItem(at: url) }
            DispatchQueue.main.async {
                self.writer = nil
                self.writerInput = nil
                self.adaptor = nil
                self.outputURL = nil
                self.feed = nil
                self.status = nil
                self.isRecording = false
                self.isStarting = false
                self.isFinalizing = false
                self.message = message
            }
        }
    }
}
