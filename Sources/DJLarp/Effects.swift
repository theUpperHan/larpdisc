import Foundation

/// Standard second-order filter, stereo.
struct Biquad {
    private var b0: Float = 1, b1: Float = 0, b2: Float = 0, a1: Float = 0, a2: Float = 0
    private var l1: Float = 0, l2: Float = 0, r1: Float = 0, r2: Float = 0

    enum Shape { case lowShelf, peak, highShelf }

    /// Gain in dB. Formulas from the RBJ audio EQ cookbook.
    mutating func set(_ shape: Shape, hz: Double, dB: Double) {
        let A = pow(10, dB / 40), w = 2 * Double.pi * hz / sampleRate, c = cos(w), s = sin(w)
        var b = (0.0, 0.0, 0.0), a = (1.0, 0.0, 0.0)
        switch shape {
        case .peak:
            let al = s / (2 * 0.6)
            b = (1 + al * A, -2 * c, 1 - al * A); a = (1 + al / A, -2 * c, 1 - al / A)
        case .lowShelf, .highShelf:
            let k = shape == .lowShelf ? 1.0 : -1.0, q = 2 * A.squareRoot() * s / 2 * 2.0.squareRoot()
            b = (A * ((A + 1) - k * (A - 1) * c + q), k * 2 * A * ((A - 1) - k * (A + 1) * c), A * ((A + 1) - k * (A - 1) * c - q))
            a = ((A + 1) + k * (A - 1) * c + q, -k * 2 * ((A - 1) + k * (A + 1) * c), (A + 1) + k * (A - 1) * c - q)
        }
        b0 = Float(b.0 / a.0); b1 = Float(b.1 / a.0); b2 = Float(b.2 / a.0)
        a1 = Float(a.1 / a.0); a2 = Float(a.2 / a.0)
    }

    @inline(__always) mutating func run(_ l: inout Float, _ r: inout Float) {
        let x = b0 * l + l1; l1 = b1 * l - a1 * x + l2; l2 = b2 * l - a2 * x; l = x
        let y = b0 * r + r1; r1 = b1 * r - a1 * y + r2; r2 = b2 * r - a2 * y; r = y
    }
}

/// One-knob DJ filter: left of centre closes a low-pass, right of centre opens a high-pass.
struct SweepFilter {
    private var amount = 0.0, g: Float = 0, a1: Float = 0, a2: Float = 0, a3: Float = 0
    private let k: Float = 0.9
    private var s = (Float(0), Float(0), Float(0), Float(0))
    private var wet: Float = 0

    /// Call every few samples: follows the knob smoothly.
    mutating func follow(_ knob: Double) {
        amount += (knob - amount) * 0.04
        let hz = amount < 0 ? 18_000 * pow(140.0 / 18_000, min(1, -amount)) : 25 * pow(7_000.0 / 25, min(1, amount))
        g = Float(tan(.pi * hz / sampleRate))
        a1 = 1 / (1 + g * (g + k)); a2 = g * a1; a3 = g * a2
        wet += ((abs(amount) > 0.015 ? 1 : 0) - wet) * 0.1
    }

    @inline(__always) mutating func run(_ l: inout Float, _ r: inout Float) {
        func step(_ x: Float, _ i1: inout Float, _ i2: inout Float) -> Float {
            let v3 = x - i2, v1 = a1 * i1 + a2 * v3, v2 = i2 + a2 * i1 + a3 * v3
            i1 = 2 * v1 - i1; i2 = 2 * v2 - i2
            return amount < 0 ? v2 : x - k * v1 - v2
        }
        let fl = step(l, &s.0, &s.1), fr = step(r, &s.2, &s.3)
        l += (fl - l) * wet; r += (fr - r) * wet
    }
}

/// Echo throw: only hears the deck while the key is down, then rings out by itself.
struct Echo {
    private var left = [Float](repeating: 0, count: 96_000), right = [Float](repeating: 0, count: 96_000)
    private var at = 0, send: Float = 0, dullL: Float = 0, dullR: Float = 0

    mutating func run(_ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>, _ n: Int, on: Bool, seconds: Double) {
        let size = left.count, delay = min(size - 1, max(200, Int(seconds * sampleRate)))
        left.withUnsafeMutableBufferPointer { a in
            right.withUnsafeMutableBufferPointer { b in
                for i in 0..<n {
                    send += ((on ? 1 : 0) - send) * 0.004
                    var from = at - delay; if from < 0 { from += size }
                    let x = a[from], y = b[from]
                    dullL += (x - dullL) * 0.4; dullR += (y - dullR) * 0.4   // each repeat gets darker
                    a[at] = l[i] * send + dullR * 0.62                       // and swaps sides
                    b[at] = r[i] * send + dullL * 0.62
                    l[i] += x * 0.8; r[i] += y * 0.8
                    at += 1; if at == size { at = 0 }
                }
            }
        }
    }
}

/// Sums the decks and keeps the result under full scale without colouring quiet parts.
final class Master {
    private var gain: Float = 1
    func render(_ decks: [Deck], _ n: Int, _ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>) {
        l.update(repeating: 0, count: n); r.update(repeating: 0, count: n)
        for d in decks { d.render(n, l, r) }
        for i in 0..<n {
            let peak = max(abs(l[i]), abs(r[i]))
            gain = min(gain + (1 - gain) * 0.0001, peak > 0.95 ? 0.95 / peak : 1)
            l[i] *= gain; r[i] *= gain
        }
    }
}
