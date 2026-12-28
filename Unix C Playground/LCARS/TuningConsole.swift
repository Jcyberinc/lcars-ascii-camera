//
//  TuningConsole.swift
//  Unix C Playground
//
//  The collapsible LCARS tuning console: brightness, contrast, ASCII density
//  and zoom, applied live on top of the active cam_* program and remembered
//  between launches.
//

import SwiftUI

struct LCARSTuningConsole: View {
    @ObservedObject var camera: CameraFeed
    @State private var isExpanded = UserDefaults.standard.object(forKey: "lcars.tuning.expanded") as? Bool ?? false

    private var isTuned: Bool {
        camera.brightness != 0 || camera.contrast != 0 || camera.density != 1 || camera.pinchZoom != 1
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        isExpanded.toggle()
                        UserDefaults.standard.set(isExpanded, forKey: "lcars.tuning.expanded")
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 10, weight: .bold))
                        Text("TUNING")
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                            .tracking(1.0)
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 8, weight: .bold))
                    }
                    .foregroundStyle(LCARSColors.blue)
                }
                .buttonStyle(.plain)

                if isTuned {
                    LCARSHUDTag(text: "TUNED",
                                color: LCARSColors.peach)
                }

                Spacer(minLength: 4)

                Text("PINCH THE PREVIEW TO ZOOM")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(LCARSColors.dim.opacity(0.8))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                if isTuned {
                    Button {
                        camera.resetTuning()
                    } label: {
                        Text("RESET")
                            .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                            .tracking(0.6)
                            .padding(.horizontal, 7)
                            .frame(height: 20)
                            .background(Capsule().fill(LCARSColors.salmon))
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 24)

            if isExpanded {
                Rectangle()
                    .fill(LCARSColors.blue.opacity(0.25))
                    .frame(height: 1)

                VStack(spacing: 6) {
                    tuningSlider(label: "BRIGHT",
                                 color: LCARSColors.orange,
                                 value: Binding(
                                    get: { camera.brightness * 100 },
                                    set: { camera.setBrightness($0 / 100) }),
                                 range: -50...50,
                                 format: { percent($0, signed: true) })

                    tuningSlider(label: "CONTRAST",
                                 color: LCARSColors.cyan,
                                 value: Binding(
                                    get: { camera.contrast * 100 },
                                    set: { camera.setContrast($0 / 100) }),
                                 range: -50...50,
                                 format: { percent($0, signed: true) })

                    tuningSlider(label: "DENSITY",
                                 color: LCARSColors.peach,
                                 value: Binding(
                                    get: { camera.density * 100 },
                                    set: { camera.setDensity($0 / 100) }),
                                 range: 50...200,
                                 format: { percent($0, signed: false) })

                    tuningSlider(label: "ZOOM",
                                 color: LCARSColors.lavender,
                                 value: Binding(
                                    get: { camera.pinchZoom * 100 },
                                    set: { camera.setPinchZoom($0 / 100) }),
                                 range: 100...250,
                                 format: { percent($0, signed: false) })
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
            }
        }
        .background(LCARSColors.panel)
        .clipShape(LCARSPanelShape(radius: 10))
        .overlay(
            LCARSPanelShape(radius: 10).stroke(LCARSColors.blue.opacity(0.25), lineWidth: 1)
        )
    }

    private func tuningSlider(label: String,
                              color: Color,
                              value: Binding<Double>,
                              range: ClosedRange<Double>,
                              format: (Double) -> String) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(color)
                .frame(width: 58, alignment: .leading)

            Slider(value: value, in: range)
                .tint(color)

            Text(format(value.wrappedValue))
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(LCARSColors.code)
                .frame(width: 44, alignment: .trailing)
        }
    }

    private func percent(_ value: Double, signed: Bool) -> String {
        let rounded = Int(value.rounded())
        if signed && rounded > 0 {
            return "+\(rounded)%"
        }
        return "\(rounded)%"
    }
}
