//
//  LCARSTheme.swift
//  Unix C Playground
//
//  Flat LCARS palette, pill buttons, elbow bars and panel trim.
//

import SwiftUI

enum LCARSColors {
    static let background = Color.black
    static let panel = Color(red: 0.035, green: 0.038, blue: 0.048)
    static let panelRaised = Color(red: 0.058, green: 0.060, blue: 0.075)
    static let consoleBackground = Color(red: 0.015, green: 0.016, blue: 0.022)

    static let orange = Color(red: 1.00, green: 0.61, blue: 0.00)
    static let peach = Color(red: 1.00, green: 0.78, blue: 0.55)
    static let salmon = Color(red: 0.80, green: 0.40, blue: 0.40)
    static let tomato = Color(red: 0.88, green: 0.29, blue: 0.25)
    static let lavender = Color(red: 0.60, green: 0.60, blue: 0.80)
    static let periwinkle = Color(red: 0.80, green: 0.80, blue: 1.00)
    static let blue = Color(red: 0.58, green: 0.77, blue: 0.98)
    static let cyan = Color(red: 0.45, green: 0.86, blue: 0.92)
    static let green = Color(red: 0.45, green: 0.86, blue: 0.55)

    static let text = Color(red: 1.00, green: 0.82, blue: 0.60)
    static let code = Color(red: 0.95, green: 0.88, blue: 0.76)
    static let dim = Color(red: 0.60, green: 0.49, blue: 0.38)
}

// MARK: - Pill text

struct LCARSPillText: View {
    let text: String
    let color: Color
    var darkText: Bool = true
    var fontSize: CGFloat = 10.5

    var body: some View {
        Text(text)
            .font(.system(size: fontSize, weight: .heavy, design: .rounded))
            .tracking(1.0)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .padding(.horizontal, 10)
            .frame(minHeight: 26)
            .background(Capsule().fill(color))
            .foregroundStyle(darkText ? Color.black : Color.white)
    }
}

struct LCARSHUDTag: View {
    let text: String
    let color: Color
    var darkText: Bool = true

    var body: some View {
        Text(text)
            .font(.system(size: 8.5, weight: .heavy, design: .rounded))
            .tracking(0.9)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Capsule().fill(darkText ? color.opacity(0.94) : Color.black.opacity(0.62)))
            .foregroundStyle(darkText ? Color.black : color)
    }
}

// MARK: - Buttons

struct LCARSPillButtonStyle: ButtonStyle {
    var color: Color
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 10.5 : 12.5, weight: .heavy, design: .rounded))
            .tracking(1.0)
            .padding(.horizontal, compact ? 10 : 15)
            .frame(minHeight: compact ? 26 : 34)
            .background(Capsule().fill(color))
            .foregroundStyle(.black)
            .opacity(configuration.isPressed ? 0.65 : 1)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct LCARSIconButtonStyle: ButtonStyle {
    var color: Color
    var size: CGFloat = 30

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size * 0.44, weight: .bold))
            .frame(width: size, height: size)
            .background(Circle().fill(color.opacity(configuration.isPressed ? 0.65 : 0.94)))
            .foregroundStyle(.black)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Shapes

/// The center line of an LCARS elbow bar: a top arm that curves down into a
/// left arm. Stroke it with a round cap/join at the same `arm` thickness.
struct LCARSElbowPath: Shape {
    var topFraction: CGFloat = 1.0
    var arm: CGFloat = 12
    var elbowRadius: CGFloat = 34

    func path(in rect: CGRect) -> Path {
        let centerX = rect.minX + arm / 2
        let centerY = rect.minY + arm / 2
        let xEnd = rect.minX + rect.width * topFraction
        let radius = min(elbowRadius, max(arm, rect.width * 0.22), rect.height * 0.35)
        let topLineEnd = max(centerX + radius, xEnd - arm / 2)

        var path = Path()
        path.move(to: CGPoint(x: topLineEnd, y: centerY))
        path.addLine(to: CGPoint(x: centerX + radius, y: centerY))
        path.addQuadCurve(to: CGPoint(x: centerX, y: centerY + radius),
                          control: CGPoint(x: centerX, y: centerY))
        path.addLine(to: CGPoint(x: centerX, y: rect.maxY - arm / 2))
        return path
    }
}

struct LCARSPanelShape: Shape {
    var radius: CGFloat = 14

    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(topLeadingRadius: radius,
                               bottomLeadingRadius: 3,
                               bottomTrailingRadius: radius,
                               topTrailingRadius: 3).path(in: rect)
    }
}

// MARK: - Bars

struct LCARSDividerBar: View {
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            let gap: CGFloat = 4
            let usable = max(0, geo.size.width - gap * 3)

            HStack(spacing: gap) {
                Capsule().fill(LCARSColors.orange).frame(width: usable * 0.34)
                Capsule().fill(LCARSColors.peach).frame(width: usable * 0.17)
                Capsule().fill(LCARSColors.salmon).frame(width: usable * 0.15)
                Capsule().fill(LCARSColors.lavender).frame(maxWidth: .infinity)
            }
        }
        .frame(height: height)
    }
}

// MARK: - Scanlines overlay

struct ScanlinesOverlay: View {
    let amount: Double

    var body: some View {
        if amount > 0.01 {
            TimelineView(.animation(minimumInterval: 1.0 / 12.0)) { timeline in
                Canvas { context, size in
                    let alpha = min(max(amount, 0), 1)
                    var y: CGFloat = 0
                    let spacing: CGFloat = 3

                    while y < size.height {
                        context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1.1)),
                                     with: .color(.black.opacity(0.55 * alpha)))
                        y += spacing
                    }

                    let time = timeline.date.timeIntervalSinceReferenceDate
                    let bandY = CGFloat((time * 80).truncatingRemainder(dividingBy: Double(max(size.height, 1))))
                    context.fill(Path(CGRect(x: 0, y: bandY, width: size.width, height: 2)),
                                 with: .color(.white.opacity(0.10 * alpha)))
                }
            }
            .allowsHitTesting(false)
        }
    }
}
