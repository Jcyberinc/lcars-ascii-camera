//
//  AsciiFrameRenderer.swift
//  Unix C Playground
//
//  Draws a completed AsciiFrame with its LCARS palette, on screen or into a
//  bitmap for the live sensor pipeline.
//

import SwiftUI
import UIKit

enum AsciiFrameRenderer {
    static func draw(frame: AsciiFrame, palette: LCARSPalette, in rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let columns = max(1, frame.columns)
        let rows = max(1, frame.rows)
        let cellWidth = rect.width / CGFloat(columns)
        let cellHeight = rect.height / CGFloat(rows)
        let fontSize = max(4, cellWidth / AsciiFrame.monoAdvance)

        let font = UIFont(name: LCARS.monoFontName, size: fontSize)
            ?? UIFont.monospacedSystemFont(ofSize: fontSize, weight: .bold)
        let yOrigin = rect.minY - fontSize * 0.12

        for band in 0..<min(4, palette.bands.count) {
            let color = palette.bands[band]

            if band == 3 {
                context.setShadow(
                    offset: .zero,
                    blur: fontSize * 0.30,
                    color: color.withAlphaComponent(0.36).cgColor
                )
            } else {
                context.setShadow(offset: .zero, blur: 0, color: nil)
            }

            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: color
            ]

            for row in 0..<min(rows, frame.bands.count) {
                let line = frame.bands[row][band]
                if line.isEmpty { continue }
                let point = CGPoint(x: rect.minX, y: yOrigin + CGFloat(row) * cellHeight)
                (line as NSString).draw(at: point, withAttributes: attributes)
            }
        }

        context.setShadow(offset: .zero, blur: 0, color: nil)
    }

    /// Renders a completed ASCII composition into a bitmap, at roughly one
    /// 13pt glyph per cell. Used by the live sensor pipeline so the ASCII
    /// preview behaves like any other rendered frame.
    static func image(frame: AsciiFrame, palette: LCARSPalette) -> CGImage? {
        let size = AsciiFrame.renderSize(columns: frame.columns, rows: frame.rows)
        let scale: CGFloat = 15
        let pixelSize = CGSize(width: max(16, size.width * scale), height: max(16, size.height * scale))
        return image(frame: frame, palette: palette, pixelSize: pixelSize)
    }

    /// Renders a completed ASCII composition into a bitmap of an exact pixel
    /// size, stretching the glyph cells to fill it. Used for sensor snapshots,
    /// which are written to the photo library at screen resolution.
    static func image(frame: AsciiFrame, palette: LCARSPalette, pixelSize: CGSize) -> CGImage? {
        let size = CGSize(width: max(16, pixelSize.width), height: max(16, pixelSize.height))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            draw(frame: frame, palette: palette, in: CGRect(origin: .zero, size: size))
        }
        return image.cgImage
    }
}

