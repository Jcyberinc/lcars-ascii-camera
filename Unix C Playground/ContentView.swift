//
//  ContentView.swift
//  Unix C Playground
//
//  LCARS camera-effects playground: live sensor feed, C editor, console.
//

import SwiftUI
import UniformTypeIdentifiers
import UIKit

// MARK: - Root

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var camera = CameraFeed()
    @StateObject private var clipRecorder = ASCIIClipRecorder()

    @State private var code = CameraPrograms.welcome
    @State private var stdinText = ""
    @State private var output = ""
    @State private var isRunning = false
    @State private var statusText = "STANDBY"
    @State private var consoleMode: LCARSConsoleMode = .c
    @State private var shell = SandboxShell()
    @State private var shellCommand = ""
    @State private var shellOutput = ""
    @State private var stopRequested = false
    @State private var activeSheet: ContentSheet?
    @State private var showImporter = false
    @State private var showTransferError = false
    @State private var transferError = ""
    @State private var didLoad = false
    @State private var sourceName = "main.c"
    @State private var activeSandboxFile: String?
    @State private var isCodeHidden = UserDefaults.standard.bool(forKey: "lcars.code.hidden")
    @State private var snapshotFlash: String?

    var body: some View {
        GeometryReader { geo in
            let isWide = geo.size.width >= 720
            let contentWidth = geo.size.width - 24
            let previewHeight = min(contentWidth * 0.75, geo.size.height * 0.34)

            ZStack {
                LCARSColors.background.ignoresSafeArea()

                VStack(spacing: 8) {
                    LCARSHeaderBar(isRunning: isRunning, recorder: clipRecorder)

                    if isWide {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(spacing: 8) {
                                if isCodeHidden {
                                    cameraPreview
                                        .frame(maxHeight: .infinity)
                                } else {
                                    cameraPreview
                                        .aspectRatio(4 / 3, contentMode: .fit)
                                }

                                LCARSEffectStrip(status: camera.status)

                                LCARSTuningConsole(camera: camera)

                                LCARSConsolePanel(output: output,
                                                  statusText: statusText,
                                                  isRunning: isRunning,
                                                  mode: $consoleMode,
                                                  shellCommand: $shellCommand,
                                                  shellOutput: $shellOutput,
                                                  shellPrompt: shell.prompt,
                                                  onShellCommand: runShellCommand)
                                    .frame(height: consoleMode == .shell ? 188 : 148)
                            }
                            .frame(maxWidth: .infinity, alignment: .top)

                            if isCodeHidden {
                                LCARSCodeHiddenBar(sourceName: sourceName,
                                                   onShow: { withAnimation(.easeOut(duration: 0.15)) { isCodeHidden = false } })
                            } else {
                                LCARSCodeEditorPanel(code: $code,
                                                     sourceName: sourceName,
                                                     isRunning: isRunning,
                                                     onProgram: selectProgram,
                                                     onExample: selectExample,
                                                     onSandbox: { activeSheet = .sandbox },
                                                     onImport: { showImporter = true },
                                                     onShare: shareCurrentProgram,
                                                     onRun: run,
                                                     onStop: stop,
                                                     onHide: { withAnimation(.easeOut(duration: 0.15)) { isCodeHidden = true } })
                                    .frame(maxWidth: .infinity, alignment: .top)
                            }
                        }
                    } else {
                        VStack(spacing: 8) {
                            if isCodeHidden {
                                cameraPreview
                                    .frame(maxHeight: .infinity)
                            } else {
                                cameraPreview
                                    .frame(height: previewHeight)
                            }

                            LCARSEffectStrip(status: camera.status)

                            LCARSTuningConsole(camera: camera)

                            if isCodeHidden {
                                LCARSCodeHiddenBar(sourceName: sourceName,
                                                   onShow: { withAnimation(.easeOut(duration: 0.15)) { isCodeHidden = false } })
                            } else {
                                LCARSCodeEditorPanel(code: $code,
                                                     sourceName: sourceName,
                                                     isRunning: isRunning,
                                                     onProgram: selectProgram,
                                                     onExample: selectExample,
                                                     onSandbox: { activeSheet = .sandbox },
                                                     onImport: { showImporter = true },
                                                     onShare: shareCurrentProgram,
                                                     onRun: run,
                                                     onStop: stop,
                                                     onHide: { withAnimation(.easeOut(duration: 0.15)) { isCodeHidden = true } })
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .layoutPriority(1)
                            }

                            LCARSConsolePanel(output: output,
                                              statusText: statusText,
                                              isRunning: isRunning,
                                              mode: $consoleMode,
                                              shellCommand: $shellCommand,
                                              shellOutput: $shellOutput,
                                              shellPrompt: shell.prompt,
                                              onShellCommand: runShellCommand)
                                .frame(height: consoleMode == .shell ? 138 : 104)
                        }
                    }

                    LCARSDividerBar(height: 6)
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 4)
                // Pin the stack to the top safe edge: with the code editor
                // hidden every row is fixed-size, and an unstretched stack
                // would be centred in the full-screen backdrop, leaving a
                // large black band above and below the interface.
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            loadIfNeeded()
            camera.setActive(true)
        }
        .onDisappear {
            camera.setActive(false)
            clipRecorder.stop()
        }
        .onChange(of: scenePhase) { _, phase in
            camera.setActive(phase == .active)
            if phase != .active { clipRecorder.stop() }
        }
        .onChange(of: code) { _, newValue in
            UserDefaults.standard.set(newValue, forKey: "lcars.camera.code")
            if let activeSandboxFile {
                PlaygroundEngine.shared.writeSandboxFile(named: activeSandboxFile, contents: newValue)
            }
        }
        .onChange(of: isCodeHidden) { _, hidden in
            UserDefaults.standard.set(hidden, forKey: "lcars.code.hidden")
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .sandbox:
                LCARSSandboxSheet(onOpen: openSandboxFile,
                                  onRename: renameActiveSandboxFile,
                                  onDelete: deleteActiveSandboxFile)
            case .share(let fileURL):
                ActivityShareSheet(activityItems: [fileURL])
            }
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.cSource, .plainText],
                      allowsMultipleSelection: false) { result in
            importProgram(result)
        }
        .alert("Program file error", isPresented: $showTransferError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(transferError)
        }
    }

    // MARK: preview

    /// The sensor-feed panel, built once and framed per layout: fixed height
    /// while the code editor is open, stretching to fill the freed space when
    /// the editor is closed so the interface never bunches up or leaves a
    /// large void.
    private var cameraPreview: LCARSCameraPreviewPanel {
        LCARSCameraPreviewPanel(feed: camera,
                                status: camera.status,
                                recorder: clipRecorder,
                                snapshotFlash: snapshotFlash,
                                pinchZoom: camera.pinchZoom,
                                onFlip: { camera.switchCamera() },
                                onRecordToggle: { clipRecorder.toggle(feed: camera, status: camera.status) },
                                onSnapshot: captureSnapshot,
                                onPinch: { camera.setPinchZoom($0) })
    }

    // MARK: actions

    /// Renders the currently filtered frame at screen resolution and saves
    /// it to Photos, flashing a short LCARS confirmation over the preview.
    private func captureSnapshot() {
        camera.captureSnapshot { success in
            snapshotFlash = success ? "SAVED TO PHOTOS" : "SNAPSHOT FAILED"
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                if snapshotFlash != nil {
                    withAnimation(.easeOut(duration: 0.2)) { snapshotFlash = nil }
                }
            }
        }
    }

    private func shareCurrentProgram() {
        let baseName = URL(fileURLWithPath: sourceName)
            .deletingPathExtension()
            .lastPathComponent
        let fileName = "\(baseName.isEmpty ? "program" : baseName).c"
        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)

        do {
            try code.write(to: fileURL, atomically: true, encoding: .utf8)
            activeSheet = .share(fileURL)
        } catch {
            presentTransferError(error.localizedDescription)
        }
    }

    private func importProgram(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let fileURL = urls.first else { return }
            do {
                let imported = try PlaygroundEngine.shared.importSourceFile(from: fileURL)
                if isRunning { stop() }
                activeSandboxFile = nil
                code = imported.source
                sourceName = imported.name
                output = ""
                statusText = "IMPORTED · TAP RUN"
            } catch {
                presentTransferError(error.localizedDescription)
            }
        case .failure(let error):
            guard !(error is CancellationError) else { return }
            presentTransferError(error.localizedDescription)
        }
    }

    private func presentTransferError(_ message: String) {
        transferError = message
        showTransferError = true
    }

    private func loadIfNeeded() {
        guard !didLoad else { return }
        didLoad = true

        PlaygroundEngine.shared.prepare()
        let saved = UserDefaults.standard.string(forKey: "lcars.camera.code")
        code = saved ?? CameraPrograms.welcome
        sourceName = (saved == nil) ? CameraPrograms.all[0].name : "main.c"

        camera.start()

        /* Give the renderer a moment to come alive, then run the starter
         * program once so the sensor feed opens on an effect. */
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 550_000_000)
            run()
        }
    }

    private func selectProgram(_ program: CameraProgram) {
        if isRunning { stop() }
        activeSandboxFile = nil
        code = program.code
        sourceName = program.name
        output = ""
        statusText = "LOADED · TAP RUN"
    }

    private func selectExample(_ example: Example) {
        if isRunning { stop() }
        activeSandboxFile = nil
        code = example.code
        sourceName = "unix.c"
        output = ""
        statusText = "LOADED · TAP RUN"
    }

    private func openSandboxFile(_ file: PlaygroundEngine.SandboxFile) -> Bool {
        guard let contents = PlaygroundEngine.shared.readSandboxFile(named: file.name) else {
            presentTransferError("This file could not be opened as UTF-8 text.")
            return false
        }
        if isRunning { stop() }
        activeSandboxFile = file.name
        sourceName = file.name
        code = contents
        output = ""
        statusText = "FILE OPENED · TAP RUN"
        return true
    }

    private func renameActiveSandboxFile(from oldName: String, to newName: String) {
        guard activeSandboxFile == oldName else { return }
        activeSandboxFile = newName
        sourceName = newName
    }

    private func deleteActiveSandboxFile(_ name: String) {
        guard activeSandboxFile == name else { return }
        activeSandboxFile = nil
        sourceName = "main.c"
    }

    private func run() {
        guard !isRunning else { return }

        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                        to: nil, from: nil, for: nil)

        if let activeSandboxFile {
            PlaygroundEngine.shared.writeSandboxFile(named: activeSandboxFile, contents: code)
        }

        PlaygroundCameraPrepareRun()
        isRunning = true
        stopRequested = false
        output = ""
        statusText = "RUNNING"

        let startedAt = Date()

        PlaygroundEngine.shared.run(source: code, stdin: stdinText) { chunk in
            if output.count < 24_000 {
                output += chunk
            }
        } onDone: { result in
            isRunning = false
            let seconds = String(format: "%.2f", Date().timeIntervalSince(startedAt))

            if let error = result.setupError {
                statusText = "ENGINE ERROR"
                output += "\n[engine] \(error)\n"
            } else if stopRequested {
                statusText = "HALTED"
                output += "\n[program halted]\n"
            } else if result.timedOut {
                statusText = "TIME LIMIT"
            } else if result.exitValue != 0 {
                statusText = "EXIT \(result.exitValue) · \(seconds)s"
            } else {
                statusText = "COMPLETE · \(seconds)s"
            }
        }
    }

    private func stop() {
        guard isRunning else { return }
        stopRequested = true
        statusText = "HALTING"
        PlaygroundEngine.shared.stop()
    }

    private func runShellCommand(_ command: String) {
        guard !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            shellCommand = ""
            return
        }

        let prompt = shell.prompt
        let result = shell.execute(command)
        shellCommand = ""
        shellOutput += "\(prompt) $ \(command)\n" + result
        if shellOutput.count > 24_000 {
            shellOutput = String(shellOutput.suffix(24_000))
        }
    }
}

private enum ContentSheet: Identifiable {
    case sandbox
    case share(URL)

    var id: String {
        switch self {
        case .sandbox:
            return "sandbox"
        case .share(let url):
            return "share-\(url.absoluteString)"
        }
    }
}

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
        if let popover = controller.popoverPresentationController {
            popover.sourceView = controller.view
            popover.sourceRect = CGRect(x: 0, y: 0, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}

// MARK: - Header

struct LCARSHeaderBar: View {
    let isRunning: Bool
    @ObservedObject var recorder: ASCIIClipRecorder
    @State private var showingRecordingMessage = false

    private var statusText: String {
        if recorder.isRecording {
            let seconds = Int(recorder.elapsedTime)
            return String(format: "REC %02d:%02d", seconds / 60, seconds % 60)
        }
        if recorder.isStarting || recorder.isFinalizing { return "REC…" }
        return isRunning ? "RUNNING" : "ONLINE"
    }

    private var statusColor: Color {
        if recorder.isRecording || recorder.isFinalizing { return LCARSColors.tomato }
        if recorder.isStarting { return LCARSColors.orange }
        return isRunning ? LCARSColors.green : LCARSColors.lavender
    }

    var body: some View {
        HStack(spacing: 5) {
            LCARSPillText(text: "LCARS", color: LCARSColors.orange, fontSize: 11)
            LCARSPillText(text: "ASCII CAMERA // C FX", color: LCARSColors.peach, fontSize: 9.5)

            Spacer(minLength: 6)

            LCARSHUDTag(text: statusText, color: statusColor, darkText: false)
        }
        .padding(.top, 2)
        .onChange(of: recorder.message) { _, message in
            showingRecordingMessage = message != nil
        }
        .alert("ASCII Clip", isPresented: $showingRecordingMessage) {
            Button("OK", role: .cancel) { recorder.dismissMessage() }
        } message: {
            Text(recorder.message ?? "")
        }
    }
}

// MARK: - Preview panel

struct LCARSCameraPreviewPanel: View {
    let feed: CameraFeed
    @ObservedObject var status: CameraStatusModel
    @ObservedObject var recorder: ASCIIClipRecorder
    let snapshotFlash: String?
    let pinchZoom: Double
    let onFlip: () -> Void
    let onRecordToggle: () -> Void
    let onSnapshot: () -> Void
    let onPinch: (Double) -> Void

    @State private var pinchIsActive = false
    @State private var pinchBase: Double = 1

    var body: some View {
        GeometryReader { geo in
            let arm = max(8, min(14, geo.size.height * 0.055))
            // The rect the feed picture, particles and HUD live in: the
            // panel minus the LCARS elbow trim. Pinning the picture view to
            // exactly this size keeps it from ever negotiating a size of its
            // own with the layout system.
            let contentWidth = max(0, geo.size.width - arm * 2)
            let contentHeight = max(0, geo.size.height - arm * 1.6)

            ZStack(alignment: .topLeading) {
                LCARSColors.background

                ZStack {
                    CameraPreviewView(feed: feed)
                        .frame(width: contentWidth, height: contentHeight)

                    if status.particleMode != .off {
                        ParticleFieldView(mode: status.particleMode,
                                          palette: CameraFilter.forCameraEffect(status.filterIndex).palette)
                    }

                    ScanlinesOverlay(amount: min(1, Double(status.scanlines) / 100.0 * Double(status.intensity) / 100.0))

                    VStack {
                        HStack(alignment: .top) {
                            LCARSHUDTag(text: status.isLive ? "LIVE" : "SIM",
                                        color: status.isLive ? LCARSColors.green : LCARSColors.lavender)

                            Spacer(minLength: 4)

                            LCARSHUDTag(text: status.pulse > 0 ? "PULSE \(status.pulse)" : "NOMINAL",
                                        color: LCARSColors.periwinkle,
                                        darkText: false)
                        }

                        Spacer()

                        HStack(alignment: .bottom) {
                            LCARSHUDTag(text: status.filterName,
                                        color: LCARSColors.orange)

                            Spacer(minLength: 6)

                            HStack(spacing: 5) {
                                Button(action: onSnapshot) {
                                    Image(systemName: "camera.on.rectangle")
                                }
                                .buttonStyle(LCARSIconButtonStyle(color: LCARSColors.green, size: 30))
                                .accessibilityLabel("Save a snapshot to Photos")

                                Button(action: onRecordToggle) {
                                    HStack(spacing: 4) {
                                        Circle()
                                            .fill(recorder.isRecording ? Color.black : LCARSColors.tomato)
                                            .frame(width: 6, height: 6)
                                        Text(recorder.isStarting || recorder.isFinalizing
                                             ? "WAIT" : (recorder.isRecording ? "STOP" : "REC"))
                                    }
                                }
                                .buttonStyle(LCARSPillButtonStyle(
                                    color: recorder.isRecording ? LCARSColors.tomato : LCARSColors.peach,
                                    compact: true
                                ))
                                .disabled(recorder.isStarting || recorder.isFinalizing)

                                if status.isLive {
                                    Button(action: onFlip) {
                                        Image(systemName: "arrow.triangle.2.circlepath.camera")
                                    }
                                    .buttonStyle(LCARSIconButtonStyle(color: LCARSColors.peach, size: 30))
                                }
                            }
                        }
                    }
                    .padding(10)
                }
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4,
                                                  bottomLeadingRadius: 4,
                                                  bottomTrailingRadius: 16,
                                                  topTrailingRadius: 16))
                .overlay {
                    TimelineView(.animation(minimumInterval: 1.0 / 8.0)) { timeline in
                        let time = timeline.date.timeIntervalSinceReferenceDate
                        UnevenRoundedRectangle(topLeadingRadius: 4,
                                               bottomLeadingRadius: 4,
                                               bottomTrailingRadius: 16,
                                               topTrailingRadius: 16)
                            .stroke(LCARSColors.tomato, lineWidth: 3)
                            .opacity(recorder.isRecording
                                     ? 0.36 + 0.64 * (0.5 + 0.5 * sin(time * 6))
                                     : 0)
                            .allowsHitTesting(false)
                    }
                }
                .padding(.leading, arm)
                .padding(.top, arm)
                .padding(.trailing, arm)
                .padding(.bottom, arm * 0.6)
                .simultaneousGesture(
                    MagnificationGesture()
                        .onChanged { value in
                            if !pinchIsActive {
                                pinchIsActive = true
                                pinchBase = pinchZoom
                            }
                            onPinch(pinchBase * Double(value))
                        }
                        .onEnded { value in
                            onPinch(pinchBase * Double(value))
                            pinchIsActive = false
                            pinchBase = 1
                        }
                )
                .overlay {
                    if let snapshotFlash {
                        VStack {
                            Spacer()
                            LCARSHUDTag(text: snapshotFlash,
                                        color: snapshotFlash.contains("FAILED") ? LCARSColors.salmon : LCARSColors.green,
                                        darkText: false)
                                .padding(.bottom, 14)
                                .transition(.opacity)
                        }
                        .allowsHitTesting(false)
                    }
                }

                LCARSElbowPath(topFraction: 0.58, arm: arm)
                    .stroke(LCARSColors.orange,
                            style: StrokeStyle(lineWidth: arm, lineCap: .round, lineJoin: .round))

                Capsule()
                    .fill(LCARSColors.salmon)
                    .frame(width: max(0, geo.size.width * 0.30), height: arm)
                    .position(x: geo.size.width * 0.80, y: arm / 2)

                Capsule()
                    .fill(LCARSColors.lavender)
                    .frame(width: arm, height: min(geo.size.height * 0.28, 52))
                    .position(x: geo.size.width - arm / 2,
                              y: geo.size.height - arm * 0.4 - min(geo.size.height * 0.28, 52) / 2)
            }
        }
    }
}

// MARK: - Particle overlay
//
// A Canvas that redraws the glyph particle field (driven by cam_particles)
// over the live preview at 30fps.

struct ParticleFieldView: View {
    let mode: ParticleMode
    let palette: LCARSPalette

    var body: some View {
        if mode == .off {
            Color.clear
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    let particles = ParticleEngine.particles(
                        mode: mode,
                        time: time,
                        aspect: size.width / max(1, size.height)
                    )
                    ParticleEngine.draw(particles: particles, in: &context, size: size, palette: palette)
                }
                .allowsHitTesting(false)
            }
        }
    }
}

// MARK: - Effect strip

struct LCARSEffectStrip: View {
    @ObservedObject var status: CameraStatusModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                LCARSHUDTag(text: "FILTER \(status.filterName)", color: LCARSColors.orange)

                if status.asciiOn {
                    LCARSHUDTag(text: "ASCII \(status.asciiGrid)", color: LCARSColors.peach)
                }

                LCARSHUDTag(text: "INT \(status.intensity)%", color: LCARSColors.lavender)
                LCARSHUDTag(text: "SCAN \(status.scanlines)", color: LCARSColors.blue)
                LCARSHUDTag(text: "WARP \(status.warp)", color: LCARSColors.cyan)
                LCARSHUDTag(text: "GLITCH \(status.glitch)", color: LCARSColors.salmon)

                if status.particleMode != .off {
                    LCARSHUDTag(text: "FX \(status.particleMode.title)", color: LCARSColors.periwinkle,
                                darkText: false)
                }

                if status.zoom != 100 {
                    LCARSHUDTag(text: "ZOOM \(status.zoom)%", color: LCARSColors.cyan)
                }

                if status.mirror {
                    LCARSHUDTag(text: "MIRROR", color: LCARSColors.tomato)
                }
            }
            .padding(.horizontal, 2)
        }
        .frame(height: 28)
    }
}

// MARK: - Hidden code bar

/// Slim bar shown in place of the code screen while it is hidden, so the
/// preview and console get the room; tapping it brings the editor back.
struct LCARSCodeHiddenBar: View {
    let sourceName: String
    let onShow: () -> Void

    var body: some View {
        Button(action: onShow) {
            HStack(spacing: 6) {
                Image(systemName: "eye")
                    .font(.system(size: 10, weight: .bold))

                Text("SOURCE // \(sourceName)")
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .tracking(1.0)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(LCARSColors.orange)

                Spacer(minLength: 6)

                Text("SHOW CODE")
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .tracking(0.9)
                    .foregroundStyle(.black)
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(LCARSColors.panel)
            .clipShape(LCARSPanelShape(radius: 10))
            .overlay(
                LCARSPanelShape(radius: 10).stroke(LCARSColors.orange.opacity(0.28), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Show the code screen")
    }
}

// MARK: - Editor panel

struct LCARSCodeEditorPanel: View {
    @Binding var code: String
    let sourceName: String
    let isRunning: Bool
    let onProgram: (CameraProgram) -> Void
    let onExample: (Example) -> Void
    let onSandbox: () -> Void
    let onImport: () -> Void
    let onShare: () -> Void
    let onRun: () -> Void
    let onStop: () -> Void
    let onHide: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("SOURCE // \(sourceName)")
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .tracking(1.0)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(LCARSColors.orange)

                Spacer(minLength: 4)

                Button(action: onHide) {
                    Image(systemName: "eye.slash")
                }
                .buttonStyle(LCARSIconButtonStyle(color: LCARSColors.lavender, size: 26))
                .accessibilityLabel("Hide the code screen")

                Button(action: onImport) {
                    Image(systemName: "square.and.arrow.down")
                }
                .buttonStyle(LCARSIconButtonStyle(color: LCARSColors.cyan, size: 26))
                .accessibilityLabel("Import C or text file")

                Button(action: onShare) {
                    Image(systemName: "square.and.arrow.up")
                }
                .buttonStyle(LCARSIconButtonStyle(color: LCARSColors.peach, size: 26))
                .accessibilityLabel("Share program as C file")

                Menu {
                    Section("LCARS CAMERA PROGRAMS") {
                        ForEach(CameraPrograms.all) { program in
                            Button {
                                onProgram(program)
                            } label: {
                                Label(program.name, systemImage: "camera.filters")
                            }
                        }
                    }

                    Section("UNIX C EXAMPLES") {
                        ForEach(Examples.all) { example in
                            Button {
                                onExample(example)
                            } label: {
                                Text(example.name)
                            }
                        }
                    }

                    Divider()

                    Button(action: onSandbox) {
                        Label("Sandbox files", systemImage: "folder")
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "list.bullet")
                        Text("PROGRAMS")
                    }
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .tracking(0.9)
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(Capsule().fill(LCARSColors.blue))
                    .foregroundStyle(.black)
                }

                if isRunning {
                    Button(action: onStop) {
                        HStack(spacing: 4) {
                            Image(systemName: "stop.fill")
                            Text("STOP")
                        }
                    }
                    .buttonStyle(LCARSPillButtonStyle(color: LCARSColors.salmon, compact: true))
                } else {
                    Button(action: onRun) {
                        HStack(spacing: 4) {
                            Image(systemName: "play.fill")
                            Text("RUN")
                        }
                    }
                    .buttonStyle(LCARSPillButtonStyle(color: LCARSColors.orange, compact: true))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)

            Rectangle()
                .fill(LCARSColors.orange.opacity(0.35))
                .frame(height: 1)

            HStack(spacing: 0) {
                Rectangle()
                    .fill(LCARSColors.orange.opacity(0.72))
                    .frame(width: 3)

                ZStack(alignment: .topLeading) {
                    CodeEditorView(text: $code)

                    if code.isEmpty {
                        Text("// Write C here. Try cam_ascii(1); cam_density(120);")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(LCARSColors.dim.opacity(0.55))
                            .padding(.leading, 48)
                            .padding(.trailing, 10)
                            .padding(.top, 10)
                            .allowsHitTesting(false)
                    }
                }
            }
            .background(LCARSColors.consoleBackground)
        }
        .background(LCARSColors.panel)
        .clipShape(LCARSPanelShape())
        .overlay(
            LCARSPanelShape().stroke(LCARSColors.orange.opacity(0.28), lineWidth: 1)
        )
    }
}

// MARK: - Console panel

struct LCARSConsolePanel: View {
    let output: String
    let statusText: String
    let isRunning: Bool
    @Binding var mode: LCARSConsoleMode
    @Binding var shellCommand: String
    @Binding var shellOutput: String
    let shellPrompt: String
    let onShellCommand: (String) -> Void

    private var displayText: String {
        if mode == .shell {
            return shellOutput.isEmpty ? "\(shellPrompt) $ _" : shellOutput
        }
        if output.isEmpty {
            return isRunning
                ? "> running…"
                : "> standby. write C, then RUN."
        }
        return output
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(mode == .c ? "OUTPUT // STDOUT" : "UNIX SHELL // \(shellPrompt)")
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .tracking(1.0)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(mode == .c ? LCARSColors.lavender : LCARSColors.cyan)

                Spacer(minLength: 4)

                Button {
                    mode = mode == .c ? .shell : .c
                } label: {
                    Text(mode == .c ? "SHELL" : "C OUTPUT")
                        .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                        .tracking(0.6)
                        .padding(.horizontal, 7)
                        .frame(height: 22)
                        .background(Capsule().fill(LCARSColors.blue))
                        .foregroundStyle(.black)
                }
                .buttonStyle(.plain)

                if mode == .c {
                    Text(statusText)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(isRunning ? LCARSColors.orange : LCARSColors.dim)
                } else {
                    Text("READY")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(LCARSColors.green)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            Rectangle()
                .fill(LCARSColors.lavender.opacity(0.30))
                .frame(height: 1)

            ScrollViewReader { proxy in
                ScrollView {
                    Text(displayText)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle((mode == .shell ? shellOutput.isEmpty : output.isEmpty)
                                         ? LCARSColors.dim.opacity(0.70) : LCARSColors.code)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .textSelection(.enabled)
                        .id("lcars-console-bottom")
                }
                .onChange(of: output) { _, _ in scrollToBottom(proxy) }
                .onChange(of: shellOutput) { _, _ in scrollToBottom(proxy) }
            }

            if mode == .shell {
                Rectangle()
                    .fill(LCARSColors.cyan.opacity(0.24))
                    .frame(height: 1)

                HStack(spacing: 6) {
                    Text("\(shellPrompt) $")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(LCARSColors.cyan)
                        .lineLimit(1)

                    TextField("command", text: $shellCommand)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LCARSColors.code)
                        .tint(LCARSColors.cyan)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.send)
                        .onSubmit { onShellCommand(shellCommand) }
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
            }
        }
        .background(LCARSColors.consoleBackground)
        .clipShape(LCARSPanelShape(radius: 12))
        .overlay(
            LCARSPanelShape(radius: 12).stroke(LCARSColors.lavender.opacity(0.22), lineWidth: 1)
        )
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.12)) {
            proxy.scrollTo("lcars-console-bottom", anchor: .bottom)
        }
    }
}

// MARK: - Sandbox files sheet

private enum SandboxManagerSheet: Identifiable {
    case create
    case rename(PlaygroundEngine.SandboxFile)

    var id: String {
        switch self {
        case .create:
            return "create"
        case .rename(let file):
            return "rename-\(file.name)"
        }
    }
}

private enum SandboxManagerConfirmation {
    case reset
    case delete(PlaygroundEngine.SandboxFile)

    var title: String {
        switch self {
        case .reset:
            return "Reset the sandbox?"
        case .delete(let file):
            return "Delete \(file.name)?"
        }
    }
}

struct LCARSSandboxSheet: View {
    let onOpen: (PlaygroundEngine.SandboxFile) -> Bool
    let onRename: (String, String) -> Void
    let onDelete: (String) -> Void

    @State private var files: [PlaygroundEngine.SandboxFile] = []
    @State private var pendingConfirmation: SandboxManagerConfirmation?
    @State private var activeSheet: SandboxManagerSheet?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if files.isEmpty {
                        Text("No sandbox files yet.")
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(LCARSColors.dim)
                    }

                    ForEach(files) { file in
                        Button {
                            if onOpen(file) {
                                dismiss()
                            }
                        } label: {
                            HStack {
                                Image(systemName: file.name.lowercased().hasSuffix(".c")
                                      ? "chevron.left.forwardslash.chevron.right"
                                      : "doc.text")
                                    .foregroundStyle(LCARSColors.lavender)
                                Text(file.name)
                                    .font(.system(size: 13, design: .monospaced))
                                    .foregroundStyle(LCARSColors.code)
                                Spacer()
                                Text(ByteCountFormatter.string(fromByteCount: Int64(file.size), countStyle: .file))
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(LCARSColors.dim)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(LCARSColors.dim)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(LCARSColors.panelRaised)
                        .contextMenu {
                            Button {
                                activeSheet = .rename(file)
                            } label: {
                                Label("Rename", systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                pendingConfirmation = .delete(file)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button {
                                activeSheet = .rename(file)
                            } label: {
                                Label("Rename", systemImage: "pencil")
                            }
                            .tint(LCARSColors.blue)
                            Button(role: .destructive) {
                                pendingConfirmation = .delete(file)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    Text("Sandbox disk · tap a file to edit")
                } footer: {
                    Text("Create .c and .txt files here. C programs can include sibling sources with #include \"lib.c\".")
                }
            }
            .scrollContentBackground(.hidden)
            .background(LCARSColors.background)
            .navigationTitle("Sandbox files")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .destructive) {
                        pendingConfirmation = .reset
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .accessibilityLabel("Reset sandbox")
                }
                ToolbarItem(placement: .principal) {
                    Button {
                        activeSheet = .create
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(LCARSColors.orange)
                    }
                    .accessibilityLabel("Create file")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .create:
                    LCARSNewSandboxFileSheet { name in
                        let created = PlaygroundEngine.shared.createSandboxFile(named: name)
                        if created { reload() }
                        return created
                    }
                case .rename(let file):
                    LCARSRenameSandboxFileSheet(fileName: file.name) { newName in
                        let renamed = PlaygroundEngine.shared.renameSandboxFile(named: file.name, to: newName)
                        if renamed {
                            onRename(file.name, newName)
                            reload()
                        }
                        return renamed
                    }
                }
            }
            .confirmationDialog(pendingConfirmation?.title ?? "File action?",
                                isPresented: Binding(
                                    get: { pendingConfirmation != nil },
                                    set: { if !$0 { pendingConfirmation = nil } }
                                ),
                                titleVisibility: .visible) {
                if let pendingConfirmation {
                    switch pendingConfirmation {
                    case .reset:
                        Button("Reset sandbox", role: .destructive) {
                            for file in files { onDelete(file.name) }
                            PlaygroundEngine.shared.resetSandbox()
                            reload()
                        }
                    case .delete(let file):
                        Button("Delete", role: .destructive) {
                            if PlaygroundEngine.shared.deleteSandboxFile(named: file.name) {
                                onDelete(file.name)
                                reload()
                            }
                        }
                    }
                }
                Button("Cancel", role: .cancel) { pendingConfirmation = nil }
            }
            .onAppear(perform: reload)
        }
        .preferredColorScheme(.dark)
    }

    private func reload() {
        files = PlaygroundEngine.shared.sandboxFiles()
    }
}

private struct LCARSNewSandboxFileSheet: View {
    let onCreate: (String) -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var fileName = ""
    @State private var fileType = "c"
    @State private var showingError = false

    var body: some View {
        NavigationStack {
            Form {
                Section("New file") {
                    TextField("File name", text: $fileName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))

                    Picker("Type", selection: $fileType) {
                        Text("C source (.c)").tag("c")
                        Text("Text (.txt)").tag("txt")
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    Text("The selected extension is added if you leave it off.")
                        .font(.system(size: 12))
                        .foregroundStyle(LCARSColors.dim)
                }
            }
            .scrollContentBackground(.hidden)
            .background(LCARSColors.background)
            .navigationTitle("Create file")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        let trimmed = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else {
                            showingError = true
                            return
                        }
                        let hasExtension = !URL(fileURLWithPath: trimmed).pathExtension.isEmpty
                        let name = hasExtension ? trimmed : "\(trimmed).\(fileType)"
                        if onCreate(name) {
                            dismiss()
                        } else {
                            showingError = true
                        }
                    }
                    .disabled(fileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert("Could not create file", isPresented: $showingError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("Use a unique file name ending in .c or .txt.")
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct LCARSRenameSandboxFileSheet: View {
    let fileName: String
    let onRename: (String) -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var newName: String
    @State private var showingError = false

    init(fileName: String, onRename: @escaping (String) -> Bool) {
        self.fileName = fileName
        self.onRename = onRename
        _newName = State(initialValue: fileName)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Rename file") {
                    TextField("File name", text: $newName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))
                }
            }
            .scrollContentBackground(.hidden)
            .background(LCARSColors.background)
            .navigationTitle("Rename file")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let existingExtension = URL(fileURLWithPath: fileName).pathExtension
                        let name = URL(fileURLWithPath: trimmed).pathExtension.isEmpty && !existingExtension.isEmpty
                            ? "\(trimmed).\(existingExtension)"
                            : trimmed
                        guard !trimmed.isEmpty else {
                            showingError = true
                            return
                        }
                        if name == fileName {
                            dismiss()
                            return
                        }
                        guard onRename(name) else {
                            showingError = true
                            return
                        }
                        dismiss()
                    }
                }
            }
            .alert("Could not rename file", isPresented: $showingError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("Choose a different, valid file name.")
            }
        }
        .preferredColorScheme(.dark)
    }
}

#Preview {
    ContentView()
}
