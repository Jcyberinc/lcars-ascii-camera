//
//  AsciiArtEngine.swift
//  Unix C Playground
//

import CoreImage
import CoreVideo
import Foundation
import UIKit

enum AsciiArtEngine {
    private static let ciContext = CIContext()

    static func uprightCGImage(from image: UIImage) -> CGImage? {
        guard let ciImage = CIImage(image: image, options: [.applyOrientationProperty: true]) else {
            return nil
        }
        return ciContext.createCGImage(ciImage, from: ciImage.extent)
    }

    static func cgImage(from pixelBuffer: CVPixelBuffer) -> CGImage? {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        return ciContext.createCGImage(ciImage, from: ciImage.extent)
    }

    static func makeFrame(cgImage: CGImage, columns: Int, rows: Int, filter: CameraFilter, ramp: [Character]? = nil) -> AsciiFrame {
        let luminance = sampleLuminance(from: cgImage, columns: columns, rows: rows)
        return makeFrame(luminance: luminance, columns: columns, rows: rows, filter: filter, ramp: ramp)
    }

    static func makeFrame(luminance: [Float], columns: Int, rows: Int, filter: CameraFilter, ramp: [Character]? = nil) -> AsciiFrame {
        let safeColumns = max(1, columns)
        let safeRows = max(1, rows)
        let sourceLuminance = luminance.isEmpty
            ? [Float](repeating: 0, count: safeColumns * safeRows)
            : luminance
        let glyphs = ramp ?? filter.glyphs
        let lastGlyph = glyphs.count - 1

        var renderedBands: [[String]] = []
        renderedBands.reserveCapacity(safeRows)

        for row in 0..<safeRows {
            var bandChars: [[Character]] = [
                [Character](repeating: " ", count: safeColumns),
                [Character](repeating: " ", count: safeColumns),
                [Character](repeating: " ", count: safeColumns),
                [Character](repeating: " ", count: safeColumns)
            ]

            let rowOffset = row * safeColumns
            for column in 0..<safeColumns {
                let index = min(rowOffset + column, sourceLuminance.count - 1)
                let value = filter.adjust(sourceLuminance[index])
                let glyphIndex = min(lastGlyph, max(0, Int((value * Float(lastGlyph)).rounded())))
                let glyph = glyphs[glyphIndex]
                if glyph == " " { continue }
                let band = min(3, max(0, Int(value * 4)))
                bandChars[band][column] = glyph
            }

            renderedBands.append(bandChars.map { String($0) })
        }

        return AsciiFrame(
            columns: safeColumns,
            rows: safeRows,
            bands: renderedBands,
            timestamp: Date().timeIntervalSinceReferenceDate
        )
    }

    private static func sampleLuminance(from cgImage: CGImage, columns: Int, rows: Int) -> [Float] {
        let width = max(1, columns)
        let height = max(1, rows)
        var pixels = [UInt8](repeating: 0, count: width * height)
        let colorSpace = CGColorSpaceCreateDeviceGray()

        pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return }

            context.interpolationQuality = .high
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))

            let sourceWidth = CGFloat(cgImage.width)
            let sourceHeight = CGFloat(cgImage.height)
            let sourceAspect = sourceWidth / max(1, sourceHeight)
            let targetAspect = CGFloat(width) / CGFloat(height)
            let sourceBounds = CGRect(x: 0, y: 0, width: sourceWidth, height: sourceHeight)

            var cropRect = sourceBounds
            if sourceAspect > targetAspect {
                let cropWidth = sourceHeight * targetAspect
                cropRect = CGRect(x: (sourceWidth - cropWidth) / 2, y: 0, width: cropWidth, height: sourceHeight)
            } else {
                let cropHeight = sourceWidth / targetAspect
                cropRect = CGRect(x: 0, y: (sourceHeight - cropHeight) / 2, width: sourceWidth, height: cropHeight)
            }

            let integralCrop = cropRect.integral.intersection(sourceBounds)
            let drawImage = integralCrop.isNull ? cgImage : (cgImage.cropping(to: integralCrop) ?? cgImage)
            context.draw(drawImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        }

        return pixels.map { Float($0) / 255 }
    }
}
