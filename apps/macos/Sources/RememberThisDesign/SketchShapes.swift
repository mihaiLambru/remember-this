import SwiftUI

public struct SketchRectangle: Shape {
    private let seed: UInt64
    private let cornerRadius: CGFloat
    private let wobble: CGFloat

    public init(seed: UInt64 = 1, cornerRadius: CGFloat = 8, wobble: CGFloat = 1.2) {
        self.seed = seed
        self.cornerRadius = cornerRadius
        self.wobble = wobble
    }

    public func path(in rect: CGRect) -> Path {
        let points = SketchGeometry.rectangle(in: rect, seed: seed, cornerRadius: cornerRadius, wobble: wobble)
        return Path(closedAround: points)
    }
}

struct Squiggle: Shape {
    var seed: UInt64 = 1

    func path(in rect: CGRect) -> Path {
        let points = SketchGeometry.squiggle(in: rect, seed: seed)
        guard let first = points.first, let last = points.last else { return Path() }
        var path = Path()
        path.move(to: first)
        for (point, next) in zip(points, points.dropFirst()).dropFirst() {
            path.addQuadCurve(to: point.midpoint(to: next), control: point)
        }
        path.addLine(to: last)
        return path
    }
}

/// Small line drawings on a 24 × 24 grid.
struct Doodle: Shape {
    let kind: DoodleIcon.Kind

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch kind {
        case .clipboard:
            path.sketch([(7, 5.1), (4.7, 5.3), (4.4, 21.3), (19.4, 21.6), (19.7, 5), (17.2, 5.1)])
            path.sketch([(8.6, 7), (8.4, 3.9), (10, 3.6)])
            path.addCurve(to: CGPoint(x: 14, y: 3.6), control1: CGPoint(x: 10.2, y: 0.9), control2: CGPoint(x: 13.8, y: 0.8))
            path.addLines([CGPoint(x: 14, y: 3.6), CGPoint(x: 15.7, y: 3.8), CGPoint(x: 15.5, y: 7), CGPoint(x: 8.6, y: 7)])
            path.sketch([(8, 11.2), (16, 10.9)])
            path.sketch([(7.9, 14.6), (16.1, 14.7)])
            path.sketch([(8, 18), (12.9, 17.8)])
        case .gear:
            let teeth = 8
            // Offset from the middle of the tooth (in teeth) and distance from the center.
            let profile: [(CGFloat, CGFloat)] = [(-0.38, 7.4), (-0.25, 10.6), (0.25, 10.4), (0.38, 7.4)]
            var points: [CGPoint] = []
            for tooth in 0..<teeth {
                for (offset, radius) in profile {
                    let angle: CGFloat = (CGFloat(tooth) + offset) * 2 * .pi / CGFloat(teeth)
                    points.append(CGPoint(x: 12 + sin(angle) * radius, y: 12 - cos(angle) * radius))
                }
            }
            path.addPath(Path(closedAround: points))
            path.addEllipse(in: CGRect(x: 8.8, y: 9, width: 6.5, height: 6.2))
        case .document:
            path.sketch([(5.9, 3), (14, 2.8), (19, 8), (18.8, 21), (5.8, 21.3)], closed: true)
            path.sketch([(13.9, 3), (14, 8.2), (18.9, 8)])
            path.sketch([(8.8, 12.4), (15.8, 12.2)])
            path.sketch([(8.8, 16.2), (14.2, 16.3)])
        case .qrCode:
            let corners: [(CGFloat, CGFloat)] = [(3, 3.2), (14.2, 3), (3.1, 14.2)]
            for (x, y) in corners {
                path.sketch([(x, y), (x + 6.8, y - 0.2), (x + 6.9, y + 6.7), (x + 0.1, y + 6.8)], closed: true)
                path.addEllipse(in: CGRect(x: x + 2.6, y: y + 2.5, width: 1.7, height: 1.7))
            }
            path.sketch([(14.4, 14.6), (17.4, 14.5), (17.3, 17.4)])
            path.sketch([(20.8, 14.4), (20.9, 17.6)])
            path.sketch([(14.5, 18), (14.6, 21), (17.2, 20.9)])
            path.sketch([(20.2, 20.9), (21, 20.9)])
        case .arrow:
            path.sketch([(2.5, 12.5), (20.6, 11.9)])
            path.sketch([(14.8, 6.6), (20.9, 11.9), (15.2, 17.4)])
        case .cheer:
            path.addEllipse(in: CGRect(x: 9.2, y: 1.8, width: 5.4, height: 5.2))
            path.sketch([(12, 7.2), (12.2, 14.8), (8.4, 21.6)])
            path.sketch([(12.2, 14.8), (15.8, 21.4)])
            path.sketch([(5.6, 4.2), (12, 10.4), (18.5, 3.9)])
        case .trash:
            path.sketch([(3.6, 6.4), (12, 6.1), (20.5, 6)])
            path.sketch([(9, 5.8), (9.3, 3.2), (14.6, 3), (15, 5.8)])
            path.sketch([(5.6, 6.6), (6.7, 20.9), (17.2, 21.1), (18.6, 6.4)])
            path.sketch([(9.8, 10.2), (10.2, 17.2)])
            path.sketch([(14.2, 10.1), (13.9, 17.3)])
        }
        let scale = min(rect.width, rect.height) / 24
        return path.applying(
            CGAffineTransform(translationX: rect.midX - 12 * scale, y: rect.midY - 12 * scale).scaledBy(x: scale, y: scale)
        )
    }
}

public struct DoodleIcon: View {
    public enum Kind: Sendable { case clipboard, gear, document, qrCode, arrow, cheer, trash }

    private let kind: Kind
    private let size: CGFloat

    public init(kind: Kind, size: CGFloat) {
        self.kind = kind
        self.size = size
    }

    public var body: some View {
        Doodle(kind: kind)
            .stroke(style: StrokeStyle(lineWidth: min(max(1.3, size / 16), 2.5), lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

private extension Path {
    /// A smooth closed curve that uses every point as a control point.
    init(closedAround points: [CGPoint]) {
        self.init()
        guard points.count > 2, let first = points.first, let last = points.last else { return }
        move(to: last.midpoint(to: first))
        for (index, point) in points.enumerated() {
            addQuadCurve(to: point.midpoint(to: points[(index + 1) % points.count]), control: point)
        }
        closeSubpath()
    }

    mutating func sketch(_ points: [(CGFloat, CGFloat)], closed: Bool = false) {
        addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        if closed { closeSubpath() }
    }
}

private extension CGPoint {
    func midpoint(to other: CGPoint) -> CGPoint {
        CGPoint(x: (x + other.x) / 2, y: (y + other.y) / 2)
    }
}
