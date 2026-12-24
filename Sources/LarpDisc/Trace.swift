import Foundation

/// What a hand just did to a record: the last seconds of its motion, for drawing. Main thread only.
final class Trace {
    struct Dot { let n: Int, time: Double, y: Double, stroke: Int, shut: Bool }      // y in seconds of record, up is forward
    static let memory = 4.0
    private(set) var dots: [Dot] = []
    /// Where the hand is now, against where it landed.
    private(set) var y = 0.0
    /// 1 when nobody is touching the record, 0 with a hand on it. In between while the picture changes over.
    private(set) var calm = 1.0
    private var count = 0, stroke = 0, held = false, last = 0.0, left = -100.0, position = 0.0

    func sample(_ v: Deck.View, at now: Double) {
        let dt = min(0.1, max(0, now - last)); last = now
        if v.held {
            if !held { stroke += 1; y = 0 } else {
                let moved = v.position - position
                if abs(moved) < 0.5 {                // more than that is a jump to a cue, not a hand
                    y = (y + moved) * exp(-dt * 0.7)  // drifts back to the middle, so a long push stays in the picture
                }
            }
            count += 1; dots.append(Dot(n: count, time: now, y: y, stroke: stroke, shut: v.shut)); left = now
        } else {
            y *= exp(-dt * 9);
        }
        held = v.held; position = v.position
        dots.removeAll { now - $0.time > Trace.memory }
        calm = min(1, max(0, calm + (held || now - left < 1.1 ? -dt / 0.10 : dt / 0.25)))
    }
}
