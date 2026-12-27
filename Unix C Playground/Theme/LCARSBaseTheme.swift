//
//  LCARSBaseTheme.swift
//  LCARS Camera
//

import SwiftUI
import UIKit

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        let red = CGFloat((hex >> 16) & 0xFF) / 255
        let green = CGFloat((hex >> 8) & 0xFF) / 255
        let blue = CGFloat(hex & 0xFF) / 255
        self.init(red: red, green: green, blue: blue, alpha: alpha)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}

enum LCARS {
    static let void = Color.black
    static let amber = Color(hex: 0xFF9E2C)
    static let gold = Color(hex: 0xF6B35A)
    static let orange = Color(hex: 0xFF7A1A)
    static let lavender = Color(hex: 0xA58BD8)
    static let violet = Color(hex: 0x7659C6)
    static let ice = Color(hex: 0x9DCBEA)
    static let periwinkle = Color(hex: 0x9B9BE0)
    static let alert = Color(hex: 0xFF5A4F)
    static let green = Color(hex: 0x4FD873)
    static let dim = Color(hex: 0x7D7064)
    static let panel = Color(hex: 0x08090D)

    static let amberUI = UIColor(hex: 0xFF9E2C)
    static let lavenderUI = UIColor(hex: 0xA58BD8)
    static let iceUI = UIColor(hex: 0x9DCBEA)
    static let violetUI = UIColor(hex: 0x7659C6)
    static let alertUI = UIColor(hex: 0xFF5A4F)
    static let greenUI = UIColor(hex: 0x4FD873)
    static let voidUI = UIColor.black

    static let monoFontName = "Menlo-Bold"
    static let regularFontName = "Menlo"
}
