import Foundation
import os

enum Cut: Int, CaseIterable {
    case off, stab, chop
    var name: String { ["OFF", "STAB", "CHOP"][rawValue] }
}

/// One record. A hand on it drags the position; letting go hands it back to the motor.
final class Deck {
    struct View {
        var position = 0.0, speed = 0.0, held = false, playing = false, tempo = 1.0, cue = 0.0, reversals = 0
        var sound: Sound?
        var pads: [Double?] = [nil, nil, nil, nil]
        var loop: Loop?
        var slip = false, cut = Cut.off, filter = 0.0, eq = [0.0, 0.0, 0.0], muted = false, echo = false, keyLock = true
        var shut = false       // turned all the way down right now, by the fader, a cut or mute
    }
    struct Loop: Equatable { var start: Double, length: Double }

    private var lock = os_unfair_lock_s()
    // Shared, guarded by the lock.
    private var state = View()
    private var level: Float = 1, nudge = 0.0, sweep = 0.0, echoSeconds = 0.4, chopHz = 8.0
    private var pendingMove = 0.0, pendingJump: Double?, pendingStop: Double?, clearStop = false, stopped = false
    private var retired: [Sound] = []      // so the audio thread never frees a buffer
    // Audio thread only.
    private var now = View(), speed = 1.0, filterTarget = 0.0, echoDelay = 0.4, chop = 8.0
    private var position = 0.0, velocity = 0.0, target = 0.0, ghost = 0.0, stopAt: Double?, shutNow = false
    private var gain: Float = 0, gainTarget: Float = 1, clock = 0.0
    private var lastL: Float = 0, lastR: Float = 0, clickL: Float = 0, clickR: Float = 0, jumped = false
    /// True while a pad or a scratch from a kit is sounding. The other deck makes room for it.
    private(set) var talking = false
    var makeRoom = false
    private var room: Float = 1, underL: Float = 0, underR: Float = 0
    private var direction = 0, reversals = 0, eqNow = [0.0, 0.0, 0.0]
    private var low = Biquad(), mid = Biquad(), high = Biquad(), filter = SweepFilter(), echo = Echo()
    private var key = KeyLock(), locking = false, lockMix: Float = 0
    private var bufL = [Float](repeating: 0, count: 4096), bufR = [Float](repeating: 0, count: 4096)

    private func locked<T>(_ body: () -> T) -> T {
        os_unfair_lock_lock(&lock); defer { os_unfair_lock_unlock(&lock) }
        return body()
    }

    // MARK: Controls, from any thread

    var view: View { locked { state } }

    func load(_ s: Sound) {
        locked {
            if let old = state.sound { retired.append(old) }
            state.sound = s; state.tempo = 1; state.loop = nil; nudge = 0
            state.pads = (0..<4).map { $0 < s.cues.count ? s.cues[$0] : nil }
            state.cue = s.beat?.offset ?? s.cues[0]
            seek(state.cue)
        }
    }
    private func seek(_ t: Double, stop: Double? = nil) {
        pendingJump = t * sampleRate; pendingMove = 0; state.position = t
        pendingStop = stop.map { $0 * sampleRate }; clearStop = stop == nil
    }
    func hold(_ on: Bool) { locked { state.held = on } }
    func move(seconds: Double) { locked { pendingMove += seconds * sampleRate } }
    func setPlaying(_ on: Bool) { locked { state.playing = on; stopped = false } }
    func setTempo(_ v: Double) { locked { state.tempo = v } }
    func setNudge(_ v: Double) { locked { nudge = v } }
    func jump(to seconds: Double) { locked { seek(seconds) } }
    func setCue() { locked { state.cue = state.position } }
    /// Back to the cue point, stopped, ready to drop again.
    func goToCue() { locked { state.playing = false; state.loop = nil; seek(state.cue) } }

    /// Fires a pad. An empty pad remembers the current spot instead.
    func pad(_ i: Int) {
        locked {
            guard let s = state.sound else { return }
            guard let at = state.pads[i] else { state.pads[i] = state.position; return }
            state.loop = nil
            var to = at
            if let b = s.beat, state.playing {     // land on the same part of the beat, so the groove never trips
                let beat = 60 / b.bpm
                var slide = (state.position - at) / beat
                slide -= slide.rounded()
                to += slide * beat
            }
            seek(to, stop: s.end(ofHitAt: at))
            state.playing = true; stopped = false
        }
    }
    func clearPad(_ i: Int) { locked { state.pads[i] = nil } }

    /// Loops the given number of beats, starting on the beat just played.
    func setLoop(beats: Double?) {
        locked {
            guard let beats, let s = state.sound else { state.loop = nil; return }
            let beat = 60 / (s.beat?.bpm ?? 120), origin = s.beat?.offset ?? 0
            let grid = min(1, beats) * beat
            let start = state.loop?.start ?? origin + ((state.position - origin) / grid + 0.05).rounded(.down) * grid
            state.loop = Loop(start: start, length: beats * beat)
        }
    }
    func setSlip(_ on: Bool) { locked { state.slip = on } }
    func setKeyLock(_ on: Bool) { locked { state.keyLock = on } }
    func setCut(_ c: Cut) { locked { state.cut = c } }
    func setMuted(_ on: Bool) { locked { state.muted = on } }
    func setLevel(_ v: Float) { locked { level = v } }
    func setFilter(_ v: Double) { locked { state.filter = v } }
    /// A finger on the pad: added to the knob, gone when it lifts.
    func setSweep(_ v: Double) { locked { sweep = v } }
    func setEQ(_ band: Int, _ dB: Double) { locked { state.eq[band] = dB } }
    func setEcho(_ on: Bool) { locked { state.echo = on } }
    func setClock(echoSeconds e: Double, chopHz c: Double) { locked { echoSeconds = e; chopHz = c } }

    // MARK: Audio thread

    /// Adds this deck into the output buffers.
    func render(_ frames: Int, _ outL: UnsafeMutablePointer<Float>, _ outR: UnsafeMutablePointer<Float>) {
        if os_unfair_lock_trylock(&lock) {
            if stopped { state.playing = false; stopped = false }
            if let to = pendingJump {
                position = to; target = to; ghost = to; jumped = true
                if !state.playing { velocity = 0 } else if !state.held { velocity = sampleRate * state.tempo }
                stopAt = pendingStop; pendingJump = nil; pendingStop = nil
            }
            if clearStop { stopAt = nil; clearStop = false }
            let wasHeld = now.held
            now = state
            if now.held && !wasHeld { target = position; ghost = position; stopAt = nil; clock = 0 }
            if !now.held && wasHeld && now.slip && now.playing { position = ghost; velocity = sampleRate * now.tempo; jumped = true }
            target += pendingMove; pendingMove = 0
            speed = now.tempo * (1 + nudge)
            filterTarget = max(-1, min(1, now.filter + sweep)); echoDelay = echoSeconds; chop = chopHz
            gainTarget = now.muted ? 0 : level
            state.position = position / sampleRate; state.speed = velocity / sampleRate; state.reversals = reversals; state.shut = shutNow
            os_unfair_lock_unlock(&lock)
        }
        guard let s = now.sound, s.left.count > 4, frames <= bufL.count else { return }
        for (i, dB) in now.eq.enumerated() where dB != eqNow[i] {
            eqNow[i] = dB
            switch i {
            case 0: low.set(.lowShelf, hz: 220, dB: dB)
            case 1: mid.set(.peak, hz: 1_000, dB: dB)
            default: high.set(.highShelf, hz: 3_800, dB: dB)
            }
        }
        bufL.withUnsafeMutableBufferPointer { bl in
            bufR.withUnsafeMutableBufferPointer { br in
                s.left.withUnsafeBufferPointer { l in
                    s.right.withUnsafeBufferPointer { r in turn(frames, s, l, r, bl.baseAddress!, br.baseAddress!) }
                }
                let flat = eqNow == [0, 0, 0]
                for i in 0..<frames {
                    if i & 15 == 0 { filter.follow(filterTarget) }
                    if !flat { low.run(&bl[i], &br[i]); mid.run(&bl[i], &br[i]); high.run(&bl[i], &br[i]) }
                    filter.run(&bl[i], &br[i])
                }
                echo.run(bl.baseAddress!, br.baseAddress!, frames, on: now.echo, seconds: echoDelay)
                for i in 0..<frames { outL[i] += bl[i]; outR[i] += br[i] }
            }
        }
        talking = s.oneShot && gainTarget > 0.3 && abs(velocity) > sampleRate * 0.2
        if now.held, abs(velocity) > sampleRate * 0.25 {
            let d = velocity > 0 ? 1 : -1
            if direction != 0 && d != direction { reversals += 1 }
            direction = d
        }
    }

    private func turn(_ frames: Int, _ s: Sound, _ l: UnsafeBufferPointer<Float>, _ r: UnsafeBufferPointer<Float>,
                      _ outL: UnsafeMutablePointer<Float>, _ outR: UnsafeMutablePointer<Float>) {
        let n = l.count, dt = 1 / sampleRate, stiffness = 180.0
        var motor = now.playing ? sampleRate * speed : 0
        var settle = 1 - exp(-dt / (now.playing ? 0.09 : 0.22))
        let loop = now.loop.map { (end: ($0.start + $0.length) * sampleRate, length: $0.length * sampleRate) }
        for i in 0..<frames {
            if now.held {   // critically damped spring: smooths the ~100 Hz touch frames
                velocity += (stiffness * stiffness * (target - position) - 2 * stiffness * velocity) * dt
                ghost += motor * dt
                if let loop, ghost >= loop.end { ghost -= loop.length }
            } else {
                velocity += (motor - velocity) * settle
                if let loop, now.playing, position >= loop.end, position < loop.end + loop.length {
                    position -= loop.length; jumped = true
                }
                if s.oneShot, now.playing, loop == nil {
                    let end = stopAt ?? ((position / Double(n)).rounded(.down) + 1) * Double(n)
                    stopAt = end
                    if position + motor * dt * 2 >= end {
                        velocity = 0; motor = 0; settle = 1; now.playing = false; stopped = true; stopAt = nil
                    }
                }
            }
            position += velocity * dt
            clock += dt
            let pace = abs(velocity) / sampleRate
            // A needle on a still record is silent.
            var wanted = gainTarget * s.trim * Float(min(1, pace / 0.12))
            if now.held {
                switch now.cut {
                case .off: break
                case .stab: if velocity < 0 { wanted = 0 }
                case .chop: if (clock * chop).truncatingRemainder(dividingBy: 1) > 0.55 { wanted = 0 }
                }
            }
            if i == 0 { shutNow = gainTarget < 0.02 || (now.held && ((now.cut == .stab && velocity < 0) || (now.cut == .chop && (clock * chop).truncatingRemainder(dividingBy: 1) > 0.55))) }
            gain += (wanted - gain) * 0.012
            let base = position.rounded(.down)
            let f = Float(position - base)
            var k = Int(base) % n; if k < 0 { k += n }
            let a = k == 0 ? n - 1 : k - 1, c = k + 1 == n ? 0 : k + 1, d = c + 1 == n ? 0 : c + 1
            var x = cubic(l[a], l[k], l[c], l[d], f), y = cubic(r[a], r[k], r[c], r[d], f)
            // Key lock takes over once the record is up to speed. A hand or a stop is pure vinyl again.
            if locking {
                if now.held || !now.playing || !now.keyLock { locking = false }
            } else if now.keyLock, now.playing, !now.held, abs(velocity - motor) < motor * 0.015 {
                locking = true; if lockMix < 0.01 { key.start(at: position) }
            }
            if jumped { key.start(at: position) }
            lockMix += ((locking ? 1 : 0) - lockMix) * 0.008
            if lockMix > 0.0005 {
                let (kx, ky) = key.next(position, l, r)
                x += (kx - x) * lockMix; y += (ky - y) * lockMix
            }
            x *= gain; y *= gain
            // Making room for a voice means the middle steps back. The kick and the bass stay where they are, or the drop goes soft.
            room += ((makeRoom ? 0.5 : 1) - room) * 0.004
            underL += (x - underL) * 0.024; underR += (y - underR) * 0.024
            if room < 0.999 { x = underL + (x - underL) * room; y = underR + (y - underR) * room }
            if jumped { clickL = lastL - x; clickR = lastR - y; jumped = false }   // glide over the seam
            lastL = x + clickL; lastR = y + clickR
            clickL *= 0.985; clickR *= 0.985
            outL[i] = lastL; outR[i] = lastR
        }
    }
}

@inline(__always) private func cubic(_ a: Float, _ b: Float, _ c: Float, _ d: Float, _ t: Float) -> Float {
    let m = 0.5 * (c - a), p = a - 2.5 * b + 2 * c - 0.5 * d, q = 0.5 * (d - a) + 1.5 * (b - c)
    return ((q * t + p) * t + m) * t + b
}
