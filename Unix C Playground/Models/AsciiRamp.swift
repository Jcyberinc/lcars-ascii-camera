//
//  AsciiRamp.swift
//  Unix C Playground
//
//  Glyph ramps selectable from C with cam_ramp(RAMP_*). The raw values match
//  the AsciiRamp* ids in CameraHost.h.
//

import Foundation

enum AsciiRamp: Int, CaseIterable {
    case standard = 0
    case blocks = 1
    case binary = 2
    case tactical = 3

    var glyphs: [Character] {
        switch self {
        case .standard: return Array(" .:-=+*#%@")
        case .blocks: return Array(" ░▒▓█")
        case .binary: return Array(" ·01")
        case .tactical: return Array(" .·:+=xX#@")
        }
    }

    var name: String {
        switch self {
        case .standard: return "STANDARD"
        case .blocks: return "BLOCKS"
        case .binary: return "BINARY"
        case .tactical: return "TACTICAL"
        }
    }

    static func safe(_ rawValue: Int) -> AsciiRamp {
        AsciiRamp(rawValue: rawValue) ?? .standard
    }
}
