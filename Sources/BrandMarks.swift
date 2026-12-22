import SwiftUI

enum ModelBrand {
    case gemini
    case claude
    case codex
    case ark
}

// MARK: - Google Gemini 4-Point Concave Star

struct GeminiStarShape: Shape {
    func path(in rect: CGRect) -> Path {
        let cx = rect.midX
        let cy = rect.midY
        let r = min(rect.width, rect.height) * 0.48
        // Tight concave control point gives the authentic Gemini silhouette
        let c = r * 0.14

        var path = Path()
        path.move(to: CGPoint(x: cx, y: cy - r))
        path.addQuadCurve(to: CGPoint(x: cx + r, y: cy), control: CGPoint(x: cx + c, y: cy - c))
        path.addQuadCurve(to: CGPoint(x: cx, y: cy + r), control: CGPoint(x: cx + c, y: cy + c))
        path.addQuadCurve(to: CGPoint(x: cx - r, y: cy), control: CGPoint(x: cx - c, y: cy + c))
        path.addQuadCurve(to: CGPoint(x: cx, y: cy - r), control: CGPoint(x: cx - c, y: cy - c))
        path.closeSubpath()
        return path
    }
}

// MARK: - Anthropic Claude Sunburst Emblem

struct ClaudeSunburstShape: Shape {
    func path(in rect: CGRect) -> Path {
        let cx = rect.midX
        let cy = rect.midY
        let maxR = min(rect.width, rect.height) * 0.47
        let innerR = maxR * 0.22

        // 10 slightly asymmetric organic rays matching Anthropic Claude's iconic starburst
        let rayAnglesDeg: [Double] = [-90, -56, -22, 14, 48, 86, 122, 158, 194, 232]
        let rayLengths: [CGFloat] = [1.00, 0.88, 0.96, 0.84, 0.98, 0.90, 0.96, 0.86, 0.98, 0.88]

        var path = Path()
        // Solid central hub
        path.addEllipse(in: CGRect(x: cx - innerR, y: cy - innerR, width: innerR * 2, height: innerR * 2))

        for i in 0..<rayAnglesDeg.count {
            let rad = CGFloat(rayAnglesDeg[i] * .pi / 180.0)
            let len = maxR * rayLengths[i]
            let tipX = cx + cos(rad) * len
            let tipY = cy + sin(rad) * len

            let perp = rad + .pi / 2.0
            let baseHalfW = maxR * 0.105
            let tipHalfW = maxR * 0.055

            let b1 = CGPoint(x: cx + cos(rad) * (innerR * 0.5) + cos(perp) * baseHalfW,
                             y: cy + sin(rad) * (innerR * 0.5) + sin(perp) * baseHalfW)
            let b2 = CGPoint(x: cx + cos(rad) * (innerR * 0.5) - cos(perp) * baseHalfW,
                             y: cy + sin(rad) * (innerR * 0.5) - sin(perp) * baseHalfW)
            let t1 = CGPoint(x: tipX + cos(perp) * tipHalfW, y: tipY + sin(perp) * tipHalfW)

            path.move(to: b1)
            path.addLine(to: t1)
            path.addArc(center: CGPoint(x: tipX, y: tipY),
                        radius: tipHalfW,
                        startAngle: Angle(radians: Double(perp)),
                        endAngle: Angle(radians: Double(perp - .pi)),
                        clockwise: true)
            path.addLine(to: b2)
            path.closeSubpath()
        }
        return path
    }
}

// MARK: - OpenAI Hexagonal Blossom Emblem

struct OpenAIBlossomShape: Shape {
    func path(in rect: CGRect) -> Path {
        let cx = rect.midX
        let cy = rect.midY
        let scale = min(rect.width, rect.height) * 0.48
        let loopRadius = scale * 0.44
        let orbitRadius = scale * 0.42

        var path = Path()
        // 6 interlocking rounded loops forming OpenAI's signature hexagonal knot
        for i in 0..<6 {
            let angle = CGFloat(i) * (.pi / 3.0) - (.pi / 2.0)
            let petalCenter = CGPoint(
                x: cx + cos(angle) * orbitRadius,
                y: cy + sin(angle) * orbitRadius
            )
            // Draw outer rounded arc + tangent arm locking into center hexagon
            let startDeg = Double(angle * 180.0 / .pi) - 115.0
            let endDeg = Double(angle * 180.0 / .pi) + 75.0
            path.move(to: CGPoint(
                x: petalCenter.x + cos(CGFloat(startDeg * .pi / 180.0)) * loopRadius,
                y: petalCenter.y + sin(CGFloat(startDeg * .pi / 180.0)) * loopRadius
            ))
            path.addArc(
                center: petalCenter,
                radius: loopRadius,
                startAngle: Angle(degrees: startDeg),
                endAngle: Angle(degrees: endDeg),
                clockwise: false
            )
            // Tangent chord linking toward the central hexagon vertex
            let nextAngle = angle + (.pi / 3.0)
            let hexR = scale * 0.25
            path.addLine(to: CGPoint(
                x: cx + cos(nextAngle) * hexR,
                y: cy + sin(nextAngle) * hexR
            ))
        }
        return path
    }
}

// MARK: - ByteCloud Ark Geometric Prism Sail Emblem

struct ArkPrismShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let cx = rect.midX
        let top = CGPoint(x: cx, y: rect.minY + h * 0.08)
        let bottomLeft = CGPoint(x: rect.minX + w * 0.12, y: rect.maxY - h * 0.12)
        let bottomRight = CGPoint(x: rect.maxX - w * 0.12, y: rect.maxY - h * 0.12)
        let innerPeak = CGPoint(x: cx, y: rect.minY + h * 0.44)
        let innerLeft = CGPoint(x: rect.minX + w * 0.34, y: rect.maxY - h * 0.12)
        let innerRight = CGPoint(x: rect.maxX - w * 0.34, y: rect.maxY - h * 0.12)

        var path = Path()
        // Outer chevron / mountain prism silhouette
        path.move(to: top)
        path.addLine(to: bottomRight)
        path.addLine(to: innerRight)
        path.addLine(to: innerPeak)
        path.addLine(to: innerLeft)
        path.addLine(to: bottomLeft)
        path.closeSubpath()

        // Inner floating diamond core
        let coreTop = CGPoint(x: cx, y: rect.minY + h * 0.62)
        let coreRight = CGPoint(x: cx + w * 0.12, y: rect.minY + h * 0.76)
        let coreBottom = CGPoint(x: cx, y: rect.maxY - h * 0.10)
        let coreLeft = CGPoint(x: cx - w * 0.12, y: rect.minY + h * 0.76)
        path.move(to: coreTop)
        path.addLine(to: coreRight)
        path.addLine(to: coreBottom)
        path.addLine(to: coreLeft)
        path.closeSubpath()

        return path
    }
}

// MARK: - Unified Brand Mark View

struct BrandMarkView: View {
    @Environment(\.colorScheme) private var colorScheme
    let brand: ModelBrand
    var size: CGFloat = 18
    var forceLightOnDark: Bool = false

    private var useDarkPalette: Bool {
        forceLightOnDark || colorScheme == .dark
    }

    var body: some View {
        switch brand {
        case .gemini:
            GeminiStarShape()
                .fill(
                    LinearGradient(
                        colors: useDarkPalette
                            ? [Color.white, Color(red: 0.72, green: 0.90, blue: 1.0)]
                            : [Color(red: 0.12, green: 0.52, blue: 0.96), Color(red: 0.38, green: 0.28, blue: 0.88)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .shadow(
                    color: useDarkPalette ? Color(red: 0.35, green: 0.78, blue: 1.0).opacity(0.45) : .clear,
                    radius: 2
                )

        case .claude:
            ClaudeSunburstShape()
                .fill(
                    LinearGradient(
                        colors: useDarkPalette
                            ? [Color(red: 1.0, green: 0.92, blue: 0.80), Color(red: 1.0, green: 0.72, blue: 0.44)]
                            : [Color(red: 0.88, green: 0.48, blue: 0.08), Color(red: 0.78, green: 0.26, blue: 0.14)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: size, height: size)
                .shadow(
                    color: useDarkPalette ? Color(red: 1.0, green: 0.65, blue: 0.28).opacity(0.40) : .clear,
                    radius: 2
                )

        case .codex:
            OpenAIBlossomShape()
                .stroke(
                    LinearGradient(
                        colors: useDarkPalette
                            ? [Color.white, Color(red: 0.72, green: 0.98, blue: 0.86)]
                            : [Color(red: 0.04, green: 0.62, blue: 0.42), Color(red: 0.04, green: 0.48, blue: 0.52)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: max(1.4, size * 0.115), lineCap: .round, lineJoin: .round)
                )
                .frame(width: size, height: size)
                .shadow(
                    color: useDarkPalette ? Color(red: 0.22, green: 0.92, blue: 0.56).opacity(0.40) : .clear,
                    radius: 2
                )

        case .ark:
            ArkPrismShape()
                .fill(
                    LinearGradient(
                        colors: useDarkPalette
                            ? [Color(red: 1.0, green: 0.86, blue: 0.94), Color(red: 0.98, green: 0.54, blue: 0.82)]
                            : [Color(red: 0.88, green: 0.16, blue: 0.48), Color(red: 0.60, green: 0.20, blue: 0.82)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: size, height: size)
                .shadow(
                    color: useDarkPalette ? Color(red: 0.96, green: 0.36, blue: 0.68).opacity(0.42) : .clear,
                    radius: 2
                )
        }
    }
}
