//
//  AsciiFrame.swift
//  Unix C Playground
//

import Foundation

/// A completed ASCII composition. Each row carries four parallel strings, one
/// per luminance band, with spaces where a cell belongs to another band.
struct AsciiFrame: Equatable {
    let columns: Int
    let rows: Int
    let bands: [[String]]
    let timestamp: TimeInterval

    static let cellAspect: CGFloat = 0.52
    static let monoAdvance: CGFloat = 0.602

    static func renderSize(columns: Int, rows: Int) -> CGSize {
        CGSize(width: CGFloat(columns) * cellAspect, height: CGFloat(rows))
    }
}
