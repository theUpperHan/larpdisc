import Foundation
import os

let sampleRate = 48_000.0

final class Sound {
    let name: String
    let left: [Float], right: [Float]
    let peaks: [Float]
    let beat: Beat?
    var seconds: Double { Double(left.count) / sampleRate }
    init(name: String, left: [Float], right: [Float]? = nil, beat: Beat? = nil) {
        self.beat = beat ?? BeatFinder.find(left)
        self.name = name; self.left = left; self.right = right ?? left
        let bins = 240, n = left.count
        peaks = (0..<bins).map { b in
            let from = b * n / bins, to = max(from + 1, (b + 1) * n / bins)
            var m: Float = 0
            for i in stride(from: from, to: min(to, n), by: max(1, (to - from) / 200)) { m = max(m, abs(left[i])) }
            return m
        }
    }
}

/// One record. A hand on it drags the position; letting go hands it back to the motor.
final class Deck {
    struct View { var position = 0.0, speed = 0.0, held = false, playing = false, tempo = 1.0, cue = 0.0, reversals = 0; var sound: Sound? }

    private var lock = os_unfair_lock_s()
    // Shared, guarded by the lock.
    private var held = false, motor = false, muted = false, level: Float = 1
    private var pendingMove = 0.0, pendingJump: Double?
    private var tempo = 1.0, nudge = 0.0, cue = 0.0
    private var sound: Sound?
    private var retired: [Sound] = []      // so the audio thread never frees a buffer
    private var published = View()
    // Audio thread only.
    private var aHeld = false, aMotor = false, aSpeed = 1.0, aSound: Sound?
    private var position = 0.0, velocity = 0.0, target = 0.0
    private var gain: Float = 0, gainTarget: Float = 1
    private var direction = 0, reversals = 0

    private func locked<T>(_ body: () -> T) -> T {
        os_unfair_lock_lock(&lock); defer { os_unfair_lock_unlock(&lock) }
        return body()
    }

    func load(_ s: Sound) { locked { if let old = sound { retired.append(old) }; sound = s; cue = 0; tempo = 1; nudge = 0; seek(0) } }
    private func seek(_ seconds: Double) { pendingJump = seconds * sampleRate; pendingMove = 0; published.position = seconds }
    func hold(_ on: Bool) { locked { held = on } }
    func move(seconds: Double) { locked { pendingMove += seconds * sampleRate } }
    func setPlaying(_ on: Bool) { locked { motor = on } }
    func setTempo(_ v: Double) { locked { tempo = v } }
    func setNudge(_ v: Double) { locked { nudge = v } }
    func jump(to seconds: Double) { locked { seek(seconds) } }
    func setCue() { locked { cue = published.position } }
    /// Back to the cue point, stopped, ready to drop again.
    func goToCue() { locked { motor = false; seek(cue) } }
    func setMuted(_ on: Bool) { locked { muted = on } }
    func setLevel(_ v: Float) { locked { level = v } }
    var view: View { locked { var v = published; v.held = held; v.playing = motor; v.tempo = tempo; v.cue = cue; v.sound = sound; return v } }

    /// Adds this deck into the output buffers.
    func render(_ frames: Int, _ outL: UnsafeMutablePointer<Float>, _ outR: UnsafeMutablePointer<Float>) {
        if os_unfair_lock_trylock(&lock) {
            if let to = pendingJump { position = to; target = to; velocity = motor ? velocity : 0; gain = 0; pendingJump = nil }
            if held && !aHeld { target = position }
            aHeld = held; aMotor = motor; aSpeed = tempo * (1 + nudge); aSound = sound
            target += pendingMove; pendingMove = 0
            gainTarget = muted ? 0 : level
            published.position = position / sampleRate
            published.speed = velocity / sampleRate
            published.reversals = reversals
            os_unfair_lock_unlock(&lock)
        }
        guard let s = aSound, s.left.count > 4 else { return }
        let n = s.left.count, dt = 1 / sampleRate
        let stiffness = 180.0
        let motorSpeed = aMotor ? sampleRate * aSpeed : 0
        let settle = 1 - exp(-dt / (aMotor ? 0.09 : 0.22))
        s.left.withUnsafeBufferPointer { l in
            s.right.withUnsafeBufferPointer { r in
                for i in 0..<frames {
                    if aHeld {   // critically damped spring: smooths the ~100 Hz touch frames
                        velocity += (stiffness * stiffness * (target - position) - 2 * stiffness * velocity) * dt
                    } else {
                        velocity += (motorSpeed - velocity) * settle
                    }
                    position += velocity * dt
                    let speed = abs(velocity) / sampleRate
                    // A needle on a still record is silent.
                    let wanted = gainTarget * Float(min(1, speed / 0.12))
                    gain += (wanted - gain) * 0.012
                    let base = position.rounded(.down)
                    let f = Float(position - base)
                    var k = Int(base) % n; if k < 0 { k += n }
                    let a = k == 0 ? n - 1 : k - 1, c = k + 1 == n ? 0 : k + 1, d = c + 1 == n ? 0 : c + 1
                    outL[i] += gain * cubic(l[a], l[k], l[c], l[d], f)
                    outR[i] += gain * cubic(r[a], r[k], r[c], r[d], f)
                }
            }
        }
        if aHeld, abs(velocity) > sampleRate * 0.25 {
            let now = velocity > 0 ? 1 : -1
            if direction != 0 && now != direction { reversals += 1 }
            direction = now
        }
    }
}

@inline(__always) private func cubic(_ a: Float, _ b: Float, _ c: Float, _ d: Float, _ t: Float) -> Float {
    let m = 0.5 * (c - a), p = a - 2.5 * b + 2 * c - 0.5 * d, q = 0.5 * (d - a) + 1.5 * (b - c)
    return ((q * t + p) * t + m) * t + b
}
