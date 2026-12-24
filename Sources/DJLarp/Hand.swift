import Foundation

/// Turns raw fingers on one deck into DJ moves.
/// One-finger tap: play or pause. Two fingers: scratch. Three-finger tap: cue. Four or more: ignored.
struct Hand {
    enum Move: Equatable { case hold(Bool), drag(Double), tap(Int) }   // drag in millimetres
    private(set) var last: [Int32: Finger] = [:]
    private var began = 0.0, most = 0, travel = 0.0, holding = false, blocked = false

    mutating func update(_ fingers: [Finger], width: Float, height: Float, at time: Double) -> [Move] {
        var moves: [Move] = []
        defer { last = Dictionary(fingers.map { ($0.id, $0) }, uniquingKeysWith: { $1 }) }
        if fingers.isEmpty {
            guard !last.isEmpty else { return [] }
            if holding { moves.append(.hold(false)) }
            if !blocked, most != 2, time - began < 0.25, travel < 4 { moves.append(.tap(most)) }
            holding = false
            return moves
        }
        if last.isEmpty { began = time; most = 0; travel = 0; blocked = false }
        most = max(most, fingers.count)
        if fingers.count > 3 {
            if holding { moves.append(.hold(false)); holding = false }
            blocked = true
        }
        if !blocked, !holding, fingers.count >= 2 { holding = true; moves.append(.hold(true)) }
        var dx = 0.0, dy = 0.0, matched = 0.0
        for f in fingers {
            guard let o = last[f.id] else { continue }
            dx += Double((f.x - o.x) * width); dy += Double((f.y - o.y) * height); matched += 1
        }
        if matched > 0 {
            travel += (dx * dx + dy * dy).squareRoot() / matched
            // Right and away from you both push the record forward. Once held, one finger is enough to stay on.
            if holding { moves.append(.drag((dx + dy) / matched)) }
        }
        return moves
    }
}
