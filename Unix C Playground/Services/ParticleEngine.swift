//
//  ParticleEngine.swift
//  Unix C Playground
//

import Foundation
import SwiftUI
import UIKit

enum ParticleMode: String, CaseIterable, Identifiable {
    case off = "OFF"
    case warp = "WARP"
    case dust = "DUST"
    case ion = "ION"

    var id: String { rawValue }
    var title: String { rawValue }

    var fullName: String {
        switch self {
        case .off: return "PARTICLE FIELD OFF"
        case .warp: return "WARP FIELD"
        case .dust: return "QUANTUM DUST"
        case .ion: return "ION VORTEX"
        }
    }

    var accent: Color {
        switch self {
        case .off: return LCARS.dim
        case .warp: return LCARS.ice
        case .dust: return LCARS.amber
        case .ion: return LCARS.lavender
        }
    }
}

struct ParticleGlyph {
    let position: CGPoint
    let glyph: Character
    let colorIndex: Int
    let alpha: Double
    let scale: CGFloat
}

enum ParticleEngine {
    static func particles(mode: ParticleMode, time: TimeInterval, aspect: CGFloat = 0.7) -> [ParticleGlyph] {
        let safeAspect = Double(max(0.35, min(2.2, aspect)))
        switch mode {
        case .off:
            return []
        case .warp:
            return warpParticles(time: time, aspect: safeAspect)
        case .dust:
            return dustParticles(time: time)
        case .ion:
            return ionParticles(time: time, aspect: safeAspect)
        }
    }

    static func draw(particles: [ParticleGlyph], in context: inout GraphicsContext, size: CGSize, palette: LCARSPalette) {
        guard !particles.isEmpty else { return }
        let baseSize = max(8, size.width / 31)

        for particle in particles {
            let point = CGPoint(
                x: particle.position.x * size.width,
                y: particle.position.y * size.height
            )
            let color = Color(uiColor: palette.bands[min(3, max(0, particle.colorIndex))])
                .opacity(particle.alpha)
            let font = Font.system(size: baseSize * particle.scale, weight: .bold, design: .monospaced)
            var resolved = context.resolve(Text(String(particle.glyph)).font(font))
            resolved.shading = .color(color)
            context.draw(resolved, at: point, anchor: .center)
        }
    }

    static func drawUIKit(particles: [ParticleGlyph], size: CGSize, palette: LCARSPalette) {
        guard !particles.isEmpty else { return }
        let baseSize = max(8, size.width / 31)

        for particle in particles {
            let color = palette.bands[min(3, max(0, particle.colorIndex))]
                .withAlphaComponent(CGFloat(particle.alpha))
            let font = UIFont.monospacedSystemFont(ofSize: baseSize * particle.scale, weight: .bold)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: color
            ]
            let glyphString = String(particle.glyph) as NSString
            let glyphSize = glyphString.size(withAttributes: attributes)
            let point = CGPoint(
                x: particle.position.x * size.width - glyphSize.width / 2,
                y: particle.position.y * size.height - glyphSize.height / 2
            )
            glyphString.draw(at: point, withAttributes: attributes)
        }
    }

    // MARK: - Engines

    private static func warpParticles(time: TimeInterval, aspect: Double) -> [ParticleGlyph] {
        var particles: [ParticleGlyph] = []
        particles.reserveCapacity(96)

        for index in 0..<64 {
            let angle = random(index, 0) * .pi * 2
            let speed = 0.32 + random(index, 1) * 0.9
            let phase = random(index, 2)
            let cycle = 0.14 + speed * 0.32
            let rawT = time * cycle + phase
            let progress = rawT - floor(rawT)

            let baseAlpha = (0.10 + 0.88 * progress) * min(1, progress / 0.08)
            let colorIndex = speed > 0.72 ? 3 : (speed > 0.48 ? 2 : 1)
            let glyph: Character = progress < 0.22 ? "." : (progress < 0.55 ? "+" : "*")

            // Two faint trailing echoes make each streak feel like a warp trace.
            for tailStep in 0..<3 {
                let shift = Double(tailStep) * 0.028
                let trailProgress = progress - shift
                guard trailProgress > 0 else { continue }

                let distance = 0.035 + pow(trailProgress, 2.05) * 0.80
                let x = 0.5 + cos(angle) * distance
                let y = 0.5 + sin(angle) * distance * aspect
                let alpha = baseAlpha * (tailStep == 0 ? 1.0 : (tailStep == 1 ? 0.36 : 0.16))
                let scale = CGFloat(0.72 + trailProgress * 0.75)

                particles.append(ParticleGlyph(
                    position: CGPoint(x: x, y: y),
                    glyph: tailStep == 0 ? glyph : ".",
                    colorIndex: tailStep == 0 ? colorIndex : 1,
                    alpha: alpha,
                    scale: tailStep == 0 ? scale : scale * 0.8
                ))
            }
        }

        return particles
    }

    private static func dustParticles(time: TimeInterval) -> [ParticleGlyph] {
        var particles: [ParticleGlyph] = []
        particles.reserveCapacity(74)

        for index in 0..<72 {
            let baseX = random(index, 10)
            let baseY = random(index, 11)
            let speed = 0.25 + random(index, 12) * 0.95
            let phase = random(index, 13) * .pi * 2

            let vertical = baseY - time * (0.008 + speed * 0.022)
            let y = vertical - floor(vertical)
            let x = (baseX + sin(time * (0.20 + speed * 0.42) + phase) * 0.038)
            let wrappedX = x - floor(x)

            let twinkle = 0.5 + 0.5 * sin(time * (0.85 + speed * 1.9) + phase * 3.7)
            let alpha = 0.12 + 0.64 * twinkle
            let glyph: Character = twinkle > 0.73 ? "+" : (twinkle > 0.36 ? "." : ":")
            let colorIndex = speed > 0.74 ? 3 : (speed > 0.48 ? 2 : 1)
            let scale = CGFloat(0.62 + speed * 0.48 + twinkle * 0.18)

            particles.append(ParticleGlyph(
                position: CGPoint(x: wrappedX, y: y),
                glyph: glyph,
                colorIndex: colorIndex,
                alpha: alpha,
                scale: scale
            ))
        }

        return particles
    }

    private static func ionParticles(time: TimeInterval, aspect: Double) -> [ParticleGlyph] {
        var particles: [ParticleGlyph] = []
        particles.reserveCapacity(62)

        for index in 0..<60 {
            let angleSeed = random(index, 20) * .pi * 2
            let radiusSeed = random(index, 21)
            let speed = 0.38 + random(index, 22) * 0.85
            let phase = random(index, 23) * .pi * 2
            let direction = index % 6 == 0 ? -1.0 : 1.0

            let radius = 0.06 + pow(radiusSeed, 0.82) * 0.47 + 0.025 * sin(time * (0.6 + speed) + phase)
            let angle = angleSeed + time * (0.20 + speed * 0.55) * direction * (0.62 + radiusSeed * 0.52)

            let x = 0.5 + cos(angle) * radius
            let y = 0.5 + sin(angle) * radius * aspect * 0.92
            let pulse = 0.5 + 0.5 * sin(time * (1.3 + speed * 2.1) + phase * 2.8)
            let alpha = 0.20 + 0.64 * pulse

            let glyphChoices: [Character] = ["+", "*", "x", ":", ".", "o"]
            let glyph = glyphChoices[index % glyphChoices.count]
            let colorIndex = radiusSeed > 0.58 ? 3 : (index % 3 == 0 ? 1 : 2)
            let scale = CGFloat(0.66 + radiusSeed * 0.62)

            particles.append(ParticleGlyph(
                position: CGPoint(x: x, y: y),
                glyph: glyph,
                colorIndex: colorIndex,
                alpha: alpha,
                scale: scale
            ))
        }

        return particles
    }

    // MARK: - Deterministic randomness

    private static func random(_ index: Int, _ salt: UInt64) -> Double {
        var z = UInt64(bitPattern: Int64(index)) &+ salt &* 0x9E3779B97F4A7C15
        z &+= 0x9E3779B97F4A7C15
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }
}
