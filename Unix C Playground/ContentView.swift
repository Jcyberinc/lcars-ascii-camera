//
//  ContentView.swift
//  Unix C Playground
//
//  LCARS camera-effects playground: live sensor feed, C editor, console.
//

import SwiftUI

// MARK: - Root

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var camera = CameraFeed()

    @State private var code = CameraPrograms.welcome
    @State private var stdinText = ""
    @State private var output = ""
    @State private var isRunning = false
    @State private var statusText = "STANDBY"
    @State private var stopRequested = false
    @State private var showSandbox = false
    @State private var didLoad = false
    @State private var sourceName = "main.c"

    var body: some View {
        GeometryReader { geo in
            let isWide = geo.size.width >= 720
            let contentWidth = geo.size.width - 24
            let previewHeight = min(contentWidth * 0.75, geo.size.height * 0.34)

            ZStack {
                LCARSColors.background.ignoresSafeArea()

                VStack(spacing: 8) {
                    LCARSHeaderBar(isRunning: isRunning)

                    if isWide {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(spacing: 8) {
                                LCARSCameraPreviewPanel(feed: camera,
                                                        status: camera.status,
                                                        onFlip: { camera.switchCamera() })
                                    .aspectRatio(4 / 3, contentMode: .fit)

                                LCARSEffectStrip(status: camera.status)

                                LCARSConsolePanel(output: output,
                                                  statusText: statusText,
                                                  isRunning: isRunning)
                                    .frame(height: 148)
                            }
                            .frame(maxWidth: .infinity, alignment: .top)

                            LCARSCodeEditorPanel(code: $code,
                                                 sourceName: sourceName,
                                                 isRunning: isRunning,
                                                 onProgram: selectProgram,
                                                 onExample: selectExample,
                                                 onSandbox: { showSandbox = true },
                                                 onRun: run,
                                                 onStop: stop)
                                .frame(maxWidth: .infinity, alignment: .top)
                        }
                    } else {
                        VStack(spacing: 8) {
                            LCARSCameraPreviewPanel(feed: camera,
                                                    status: camera.status,
                                                    onFlip: { camera.switchCamera() })
                                .frame(height: previewHeight)

                            LCARSEffectStrip(status: camera.status)

                            LCARSCodeEditorPanel(code: $code,
                                                 sourceName: sourceName,
                                                 isRunning: isRunning,
                                                 onProgram: selectProgram,
                                                 onExample: selectExample,
                                                 onSandbox: { showSandbox = true },
                                                 onRun: run,
                                                 onStop: stop)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .layoutPriority(1)

                            LCARSConsolePanel(output: output,
                                              statusText: statusText,
                                              isRunning: isRunning)
                                .frame(height: 104)
                        }
                    }

                    LCARSDividerBar(height: 6)
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 4)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            loadIfNeeded()
            camera.setActive(true)
        }
        .onDisappear {
            camera.setActive(false)
        }
        .onChange(of: scenePhase) { _, phase in
            camera.setActive(phase == .active)
        }
        .onChange(of: code) { _, newValue in
            UserDefaults.standard.set(newValue, forKey: "lcars.camera.code")
        }
        .sheet(isPresented: $showSandbox) {
            LCARSSandboxSheet()
        }
    }

    // MARK: actions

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
        code = program.code
        sourceName = program.name
        output = ""
        statusText = "LOADED · TAP RUN"
    }

    private func selectExample(_ example: Example) {
        if isRunning { stop() }
        code = example.code
        sourceName = "unix.c"
        output = ""
        statusText = "LOADED · TAP RUN"
    }

    private func run() {
        guard !isRunning else { return }

        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                        to: nil, from: nil, for: nil)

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
}

// MARK: - Header

struct LCARSHeaderBar: View {
    let isRunning: Bool

    var body: some View {
        HStack(spacing: 5) {
            LCARSPillText(text: "LCARS", color: LCARSColors.orange, fontSize: 11)
            LCARSPillText(text: "ASCII CAMERA // C FX", color: LCARSColors.peach, fontSize: 9.5)

            Spacer(minLength: 6)

            LCARSHUDTag(text: isRunning ? "RUNNING" : "ONLINE",
                        color: isRunning ? LCARSColors.green : LCARSColors.lavender,
                        darkText: false)
        }
        .padding(.top, 2)
    }
}

// MARK: - Preview panel

struct LCARSCameraPreviewPanel: View {
    let feed: CameraFeed
    @ObservedObject var status: CameraStatusModel
    let onFlip: () -> Void

    var body: some View {
        GeometryReader { geo in
            let arm = max(8, min(14, geo.size.height * 0.055))

            ZStack(alignment: .topLeading) {
                LCARSColors.background

                ZStack {
                    CameraPreviewView(feed: feed)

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

                            if status.isLive {
                                Button(action: onFlip) {
                                    Image(systemName: "arrow.triangle.2.circlepath.camera")
                                }
                                .buttonStyle(LCARSIconButtonStyle(color: LCARSColors.peach, size: 30))
                            }
                        }
                    }
                    .padding(10)
                }
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4,
                                                  bottomLeadingRadius: 4,
                                                  bottomTrailingRadius: 16,
                                                  topTrailingRadius: 16))
                .padding(.leading, arm)
                .padding(.top, arm)
                .padding(.trailing, arm)
                .padding(.bottom, arm * 0.6)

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

// MARK: - Editor panel

struct LCARSCodeEditorPanel: View {
    @Binding var code: String
    let sourceName: String
    let isRunning: Bool
    let onProgram: (CameraProgram) -> Void
    let onExample: (Example) -> Void
    let onSandbox: () -> Void
    let onRun: () -> Void
    let onStop: () -> Void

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
                            .padding(.horizontal, 10)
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

    private var displayText: String {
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
                Text("OUTPUT // STDOUT")
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .tracking(1.0)
                    .foregroundStyle(LCARSColors.lavender)

                Spacer(minLength: 4)

                Text(statusText)
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(isRunning ? LCARSColors.orange : LCARSColors.dim)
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
                        .foregroundStyle(output.isEmpty ? LCARSColors.dim.opacity(0.70) : LCARSColors.code)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .textSelection(.enabled)
                        .id("lcars-console-bottom")
                }
                .onChange(of: output) { _, _ in
                    withAnimation(.easeOut(duration: 0.12)) {
                        proxy.scrollTo("lcars-console-bottom", anchor: .bottom)
                    }
                }
            }
        }
        .background(LCARSColors.consoleBackground)
        .clipShape(LCARSPanelShape(radius: 12))
        .overlay(
            LCARSPanelShape(radius: 12).stroke(LCARSColors.lavender.opacity(0.22), lineWidth: 1)
        )
    }
}

// MARK: - Sandbox files sheet

struct LCARSSandboxSheet: View {
    @State private var files: [PlaygroundEngine.SandboxFile] = []
    @State private var confirmingReset = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(files, id: \.name) { file in
                        HStack {
                            Image(systemName: "doc.text")
                                .foregroundStyle(LCARSColors.lavender)
                            Text(file.name)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(LCARSColors.code)
                            Spacer()
                            Text(ByteCountFormatter.string(fromByteCount: Int64(file.size), countStyle: .file))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(LCARSColors.dim)
                        }
                        .listRowBackground(LCARSColors.panelRaised)
                    }
                } header: {
                    Text("Sandbox disk")
                } footer: {
                    Text("Programs create, read and delete files here with fopen(), open(), remove() and friends.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(LCARSColors.background)
            .navigationTitle("Sandbox files")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .destructive) {
                        confirmingReset = true
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Reset the sandbox?", isPresented: $confirmingReset, titleVisibility: .visible) {
                Button("Reset sandbox", role: .destructive) {
                    PlaygroundEngine.shared.resetSandbox()
                    reload()
                }
            }
            .onAppear(perform: reload)
        }
        .preferredColorScheme(.dark)
    }

    private func reload() {
        files = PlaygroundEngine.shared.sandboxFiles()
    }
}

#Preview {
    ContentView()
}
