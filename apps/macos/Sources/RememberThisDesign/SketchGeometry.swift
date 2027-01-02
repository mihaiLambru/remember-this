import CoreGraphics
import Foundation

/// Points for outlines that look drawn by hand. The same seed always gives the
/// same points, so a shape does not change when its view is redrawn.
public enum SketchGeometry {
    /// A closed outline just inside `rect`. Join the points with a smooth curve
    /// that uses them as control points; it then stays inside `rect` too.
    public static func rectangle(
        in rect: CGRect,
        seed: UInt64,
        cornerRadius: CGFloat = 8,
        wobble: CGFloat = 1.2
    ) -> [CGPoint] {
        guard rect.width > 0, rect.height > 0 else { return [] }
        let shortSide = min(rect.width, rect.height)
        let radius = min(cornerRadius, shortSide / 3)
        let depth = min(wobble * 2, shortSide / 4)
        var random = SplitMix64(state: seed)

        // Distances along an edge: its corner, then points up to the next corner.
        func stops(_ length: CGFloat) -> [CGFloat] {
            let segments = max(1, Int(length / 44))
            let inner = (0...segments).map { radius + (length - 2 * radius) * CGFloat($0) / CGFloat(segments) }
            return [0] + inner
        }
        func inset() -> CGFloat { CGFloat.random(in: 0...depth, using: &random) }

        var points: [CGPoint] = []
        for x in stops(rect.width) { points.append(CGPoint(x: rect.minX + x, y: rect.minY + inset())) }
        for y in stops(rect.height) { points.append(CGPoint(x: rect.maxX - inset(), y: rect.minY + y)) }
        for x in stops(rect.width) { points.append(CGPoint(x: rect.maxX - x, y: rect.maxY - inset())) }
        for y in stops(rect.height) { points.append(CGPoint(x: rect.minX + inset(), y: rect.maxY - y)) }
        return points
    }

    /// An open wavy line across `rect`, for underlining a title.
    public static func squiggle(in rect: CGRect, seed: UInt64) -> [CGPoint] {
        guard rect.width > 0, rect.height > 0 else { return [] }
        var random = SplitMix64(state: seed)
        let segments = max(2, Int(rect.width / 11))
        return (0...segments).map { index in
            let height = CGFloat.random(in: 0.6...1, using: &random) * rect.height / 2
            return CGPoint(
                x: rect.minX + rect.width * CGFloat(index) / CGFloat(segments),
                y: rect.midY + (index.isMultiple(of: 2) ? height : -height)
            )
        }
    }

    /// `hashValue` changes at every launch, so seeds come from the bytes.
    public static func seed(for id: UUID) -> UInt64 {
        withUnsafeBytes(of: id.uuid) { $0.loadUnaligned(as: UInt64.self) }
    }
}

private struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
