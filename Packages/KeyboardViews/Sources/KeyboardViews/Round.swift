import Foundation

/// The circle a finger is drawing, wherever that is: few draw it around the middle of a knob without looking.
struct Round {
    private(set) var points: [CGPoint] = []
    /// Enough for once around a large circle. What is older is forgotten, as a finger wanders.
    private static let (many, apart) = (96, 3.0)

    init(from point: CGPoint) { points = [point] }

    mutating func add(_ point: CGPoint) {
        guard let last = points.last, hypot(point.x - last.x, point.y - last.y) >= Self.apart else { return }
        points.append(point)
        if points.count > Self.many { points.removeFirst() }
    }

    /// How far it went around a point, in radians: clockwise is more than 0.
    func angle(around middle: CGPoint) -> Double { angles(around: middle).last ?? 0 }

    private func angles(around middle: CGPoint) -> [Double] {
        var total = 0.0
        return zip(points, points.dropFirst()).map { old, new in
            total += Self.angle(from: old, to: new, around: middle)
            return total
        }
    }

    static func angle(from old: CGPoint, to new: CGPoint, around middle: CGPoint) -> Double {
        let (one, two) = (CGVector(dx: old.x - middle.x, dy: old.y - middle.y), CGVector(dx: new.x - middle.x, dy: new.y - middle.y))
        return atan2(one.dx * two.dy - one.dy * two.dx, one.dx * two.dx + one.dy * two.dy)
    }

    /// Whether they are a piece of a circle around this point, and not a line that passes it: a line stays between its ends.
    func bends(around middle: CGPoint) -> Bool {
        guard let first = points.first, let last = points.last else { return false }
        let (far, now) = (hypot(first.x - middle.x, first.y - middle.y), hypot(last.x - middle.x, last.y - middle.y))
        let angle = abs(angle(around: middle)), long = hypot(last.x - first.x, last.y - first.y)
        // Close to the middle every line is a large angle.
        guard min(far, now) > 16, angle > 0.7, long > 1 else { return false }
        let (dx, dy) = ((last.x - first.x) / long, (last.y - first.y) / long)
        // How far a point is from the line between both ends, to its left.
        func off(_ point: CGPoint) -> Double { (point.x - first.x) * dy - (point.y - first.y) * dx }
        let side = off(middle) > 0 ? -1.0 : 1
        let out = points.reduce(0) { max($0, off($1) * side) }
        let round = (far + now) / 2 * (1 - cos(min(angle, .pi) / 2))
        return out > max(3, 0.5 * round)
    }

    /// The circle nearest to these points. nil while they could still be anything else.
    var circle: (middle: CGPoint, radius: Double)? {
        guard points.count >= 8 else { return nil }
        // Of all circles x² + y² + a·x + b·y + c = 0 the one with the smallest squares, seen from the points' middle.
        let count = Double(points.count)
        let (x, y) = (points.reduce(0) { $0 + $1.x } / count, points.reduce(0) { $0 + $1.y } / count)
        var (xx, yy, xy, xz, yz, z) = (0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
        for point in points {
            let (u, v) = (point.x - x, point.y - y)
            let square = u * u + v * v
            (xx, yy, xy, xz, yz, z) = (xx + u * u, yy + v * v, xy + u * v, xz + u * square, yz + v * square, z + square)
        }
        let whole = xx * yy - xy * xy
        guard whole > 1e-3 * (xx + yy) * (xx + yy) else { return nil }
        let (u, v) = ((xz * yy - yz * xy) / whole / 2, (yz * xx - xz * xy) / whole / 2)
        let (middle, radius) = (CGPoint(x: x + u, y: y + v), (u * u + v * v + z / count).squareRoot())
        guard radius > 9, radius < 160 else { return nil }
        let off = points.reduce(0) { $0 + pow(hypot($1.x - middle.x, $1.y - middle.y) - radius, 2) } / count
        guard off.squareRoot() < 0.3 * radius else { return nil }
        // A piece of one says little about where its middle is.
        let angles = angles(around: middle)
        guard let low = angles.min(), let high = angles.max(), max(high, 0) - min(low, 0) > 1.8 else { return nil }
        return (middle, radius)
    }
}
