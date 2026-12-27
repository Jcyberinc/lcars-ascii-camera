//
//  CameraFilter.swift
//  Unix C Playground
//

import Foundation
import SwiftUI
import UIKit

struct LCARSPalette {
    let id: String
    let bands: [UIColor]
    let accent: UIColor

    var swiftUIBands: [Color] { bands.map { Color(uiColor: $0) } }
    var swiftUIAccent: Color { Color(uiColor: accent) }
}

enum CameraFilter: String, CaseIterable, Identifiable {
    case amber
    case andorian
    case violet
    case alert
    case borg

    var id: String { rawValue }

    var code: String {
        switch self {
        case .amber: return "LC-01"
        case .andorian: return "LC-02"
        case .violet: return "LC-03"
        case .alert: return "LC-04"
        case .borg: return "LC-05"
        }
    }

    var name: String {
        switch self {
        case .amber: return "SOLAR AMBER"
        case .andorian: return "ANDORIAN ICE"
        case .violet: return "SUBSPACE VIOLET"
        case .alert: return "TACTICAL RED"
        case .borg: return "COLLECTIVE GREEN"
        }
    }

    var shortName: String {
        switch self {
        case .amber: return "AMBER"
        case .andorian: return "ICE"
        case .violet: return "VIOLET"
        case .alert: return "RED"
        case .borg: return "BORG"
        }
    }

    var tagline: String {
        switch self {
        case .amber: return "Warm ops palette"
        case .andorian: return "Cryo sensor bloom"
        case .violet: return "Data-stream inversion"
        case .alert: return "High-contrast alert"
        case .borg: return "Assimilated pixel grid"
        }
    }

    // Fallback glyph ramp when no ramp was chosen with cam_ramp().
    var glyphs: [Character] {
        switch self {
        case .amber: return Array(" .:-=+*#%@")
        case .andorian: return Array(" ░▒▓█")
        case .violet: return Array(" 01")
        case .alert: return Array(" .-:=+*xX#")
        case .borg: return Array(" :▒▓█")
        }
    }

    // Tone response applied to sampled luminance.
    var gamma: Float {
        switch self {
        case .amber: return 1.12
        case .andorian: return 0.92
        case .violet: return 1.05
        case .alert: return 1.38
        case .borg: return 1.02
        }
    }

    var gain: Float {
        switch self {
        case .amber: return 1.22
        case .andorian: return 1.18
        case .violet: return 1.16
        case .alert: return 1.28
        case .borg: return 1.30
        }
    }

    var bias: Float {
        switch self {
        case .amber: return -0.04
        case .andorian: return -0.02
        case .violet: return 0.01
        case .alert: return -0.08
        case .borg: return 0.02
        }
    }

    var invert: Bool { false }

    var accent: Color {
        switch self {
        case .amber: return LCARS.amber
        case .andorian: return LCARS.ice
        case .violet: return LCARS.lavender
        case .alert: return LCARS.alert
        case .borg: return LCARS.green
        }
    }

    var accentUI: UIColor {
        switch self {
        case .amber: return LCARS.amberUI
        case .andorian: return LCARS.iceUI
        case .violet: return LCARS.lavenderUI
        case .alert: return LCARS.alertUI
        case .borg: return LCARS.greenUI
        }
    }

    var palette: LCARSPalette {
        switch self {
        case .amber:
            return LCARSPalette(
                id: "amber",
                bands: [
                    UIColor(hex: 0x4B2A10),
                    UIColor(hex: 0xB55E12),
                    UIColor(hex: 0xFF9E2C),
                    UIColor(hex: 0xFFE4B0)
                ],
                accent: LCARS.amberUI
            )
        case .andorian:
            return LCARSPalette(
                id: "andorian",
                bands: [
                    UIColor(hex: 0x0E2B40),
                    UIColor(hex: 0x1E5F84),
                    UIColor(hex: 0x64B2DE),
                    UIColor(hex: 0xD0EEFF)
                ],
                accent: LCARS.iceUI
            )
        case .violet:
            return LCARSPalette(
                id: "violet",
                bands: [
                    UIColor(hex: 0x2B1B57),
                    UIColor(hex: 0x5D45A8),
                    UIColor(hex: 0xA58BD8),
                    UIColor(hex: 0xEDE3FF)
                ],
                accent: LCARS.lavenderUI
            )
        case .alert:
            return LCARSPalette(
                id: "alert",
                bands: [
                    UIColor(hex: 0x4A1210),
                    UIColor(hex: 0xA52A1E),
                    UIColor(hex: 0xFF5A4F),
                    UIColor(hex: 0xFFD6B8)
                ],
                accent: LCARS.alertUI
            )
        case .borg:
            return LCARSPalette(
                id: "borg",
                bands: [
                    UIColor(hex: 0x0F2E1A),
                    UIColor(hex: 0x1F6B38),
                    UIColor(hex: 0x4FD873),
                    UIColor(hex: 0xC8FFE0)
                ],
                accent: LCARS.greenUI
            )
        }
    }

    func adjust(_ value: Float) -> Float {
        let clamped = max(0, min(1, value))
        var adjusted = powf(clamped, gamma) * gain + bias
        if invert { adjusted = 1 - adjusted }
        return max(0, min(1, adjusted))
    }

    /// The LCARS palette used to colour an ASCII composition for one of the
    /// camera's FILTER_* ids (the ids behind `cam_filter()`).
    static func forCameraEffect(_ index: Int) -> CameraFilter {
        switch index {
        case 1: return .alert      // FILTER_RED_ALERT
        case 2: return .andorian   // FILTER_VULCAN
        case 3: return .amber      // FILTER_WARP
        case 4: return .borg       // FILTER_BORG
        case 5: return .andorian   // FILTER_HOLOGRAM
        case 6: return .amber      // FILTER_THERMAL
        case 7: return .amber      // FILTER_MIRROR
        case 8: return .violet     // FILTER_SUBSPACE
        default: return .amber     // FILTER_STANDARD
        }
    }
}
