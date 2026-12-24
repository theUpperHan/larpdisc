import Foundation

/// Jingle Bells, 1857, long out of copyright. The arrangement is ours: minor chords, 808s and too many bells.
enum Jingle {
    static let bpm = 104.0
    // Scale steps with lengths in beats. 0 rests, 5 with a minus is the G below.
    private static let chorus: [(Int, Double)] = [
        (3, 1), (3, 1), (3, 2), (3, 1), (3, 1), (3, 2), (3, 1), (5, 1), (1, 1.5), (2, 0.5), (3, 4),
        (4, 1), (4, 1), (4, 1.5), (4, 0.5), (4, 1), (3, 1), (3, 1), (3, 0.5), (3, 0.5), (3, 1), (2, 1), (2, 1), (3, 1), (2, 2), (5, 2),
        (3, 1), (3, 1), (3, 2), (3, 1), (3, 1), (3, 2), (3, 1), (5, 1), (1, 1.5), (2, 0.5), (3, 4),
        (4, 1), (4, 1), (4, 1.5), (4, 0.5), (4, 1), (3, 1), (3, 1), (3, 0.5), (3, 0.5), (5, 1), (5, 1), (4, 1), (2, 1), (1, 4),
    ]
    private static let verse: [(Int, Double)] = [
        (-5, 1), (3, 1), (2, 1), (1, 1), (-5, 4), (-5, 1), (3, 1), (2, 1), (1, 1), (-6, 4),
        (-6, 1), (4, 1), (3, 1), (2, 1), (-7, 4), (5, 1), (5, 1), (4, 1), (2, 1), (3, 4),
        (-5, 1), (3, 1), (2, 1), (1, 1), (-5, 4), (-5, 1), (3, 1), (2, 1), (1, 1), (-6, 4),
        (-6, 1), (4, 1), (3, 1), (2, 1), (5, 1), (5, 1), (5, 1), (5, 1), (6, 1), (5, 1), (4, 1), (2, 1), (1, 2), (5, 2),
    ]
    /// Semitones from middle G, the key.
    static func semitones(_ step: Int) -> Int { [0, 2, 4, 5, 7, 9, 11][abs(step) - 1] - (step < 0 ? 12 : 0) }
    static func hz(_ semis: Double) -> Double { 391.995 * pow(2, semis / 12) }
    /// Every note as start beat, step and length: sixteen bars of chorus, sixteen of verse.
    static let melody: [(at: Double, step: Int, length: Double)] = {
        var t = 0.0
        return (chorus + verse).map { defer { t += $0.1 }; return (t, $0.0, $0.1) }
    }()
    static let beats = 128.0

    static func melodyOnly() -> [Float] { render(parts: [.bells]).0 }
    static func record() -> Sound {
        let (l, r) = render(parts: Set(Part.allCases))
        return Sound(name: "JINGLE BAP", left: l, right: r, beat: Beat(bpm: bpm, offset: 0))
    }

    enum Part: CaseIterable { case bells, drums, bass, chords }

    private static func render(parts: Set<Part>) -> ([Float], [Float]) {
        let spb = 60 / bpm, total = Int((beats * spb * sampleRate).rounded())
        var l = [Float](repeating: 0, count: total), r = l, seed: UInt32 = 1857
        func noise() -> Float { seed = seed &* 1_664_525 &+ 1_013_904_223; return Float(seed >> 8) / Float(1 << 23) - 1 }
        func add(_ beat: Double, _ seconds: Double, _ gain: Float, _ pan: Float = 0, _ f: (Double) -> Float) {
            let start = Int(beat * spb * sampleRate), gl = gain * (1 - max(0, pan)), gr = gain * (1 + min(0, pan))
            for i in 0..<Int(seconds * sampleRate) { let x = f(Double(i) / sampleRate), k = (start + i) % total; l[k] += x * gl; r[k] += x * gr }
        }
        func section(_ beat: Double) -> Int { Int(beat / 16) }      // 0-3 chorus, 4-7 verse

        if parts.contains(.bells) {
            // A struck bell: partials that don't quite line up, the high ones dying first.
            func bell(_ beat: Double, _ hz: Double, _ gain: Float, _ pan: Float, _ ring: Double) {
                add(beat, min(2.2, ring + 0.9), gain, pan) { t in
                    let a = sin(2 * .pi * hz * t) * exp(-t * 2.4) + 0.5 * sin(2 * .pi * hz * 2.0 * t) * exp(-t * 3.6)
                    let b = 0.32 * sin(2 * .pi * hz * 3.01 * t) * exp(-t * 6) + 0.2 * sin(2 * .pi * hz * 5.43 * t) * exp(-t * 11)
                    return Float((a + b) * min(1, t * 700) * min(1, max(0, (min(2.2, ring + 0.9) - t) * 8)))
                }
            }
            for n in melody {
                let f = hz(Double(semitones(n.step))), loud: Float = section(n.at) == 0 ? 0.42 : 0.34
                bell(n.at, f, loud, 0, n.length * spb)
                bell(n.at, f * 2, loud * 0.22, n.step % 2 == 0 ? 0.6 : -0.6, 0.2)
                // Dotted-eighth ghost, like a cheap delay pedal.
                bell(n.at + 0.75, f, loud * 0.22, 0.7, 0.2)
            }
            if parts.count > 1 {
                for bar in [7, 15, 23, 31] {        // the chop: last beat of every eighth bar stutters
                    for k in 0..<4 { bell(Double(bar) * 4 + 3 + Double(k) * 0.25, hz(Double(semitones(5) + (k == 3 ? 12 : 0))), 0.26, k % 2 == 0 ? -0.5 : 0.5, 0.05) }
                }
            }
        }

        // vi IV I V and friends: E minor, C, G, D, with an A minor on the way home.
        let e = -15.0, c = -19.0, g = -12.0, d = -17.0, a = -22.0
        let first = [e, e, c, g, c, g, a, d, e, e, c, g, c, g, d, e], second = [e, e, c, a, c, d, d, g, e, e, c, a, c, d, d, g]
        let roots = first + second
        let minor: Set<Double> = [e, a]
        func swung(_ s: Int) -> Double { Double(s) * 0.25 + (s % 2 == 1 ? 0.035 : 0) }

        for bar in 0..<32 {
            let at = Double(bar) * 4, root = roots[bar], quiet = bar < 4, half = bar >= 16 && bar < 24
            if parts.contains(.bass), !quiet {
                for (s, len, up) in half ? [(0, 1.9, 0.0), (10, 0.7, 0), (14, 0.45, 12)] : [(0, 0.8, 0.0), (3, 0.4, 0), (6, 0.8, 0), (10, 0.7, 0), (13, 0.3, 12), (14, 0.4, 0)] {
                    let f = hz(root + up - 12) , hold = len * spb
                    add(at + swung(s), hold, 0.5) { t in
                        let phase = f * t + f * 0.9 / 45 * (1 - exp(-t * 45))      // starts sharp, drops in
                        return Float(tanh(2.1 * sin(2 * .pi * phase)) * min(1, t * 500) * exp(-t * 1.3) * min(1, max(0, (hold - t) * 60)))
                    }
                }
            }
            if parts.contains(.chords), bar >= 4 {
                let third = minor.contains(root) ? 3.0 : 4.0, notes = [0, third, 7, 14].map { hz(root + 12 + $0) }
                for s in half ? [0] : [2, 5, 10] {
                    let long = half ? 3.6 * spb : 0.24
                    add(at + swung(s), long, half ? 0.055 : 0.085, s == 5 ? 0.45 : -0.45) { t in
                        var x = 0.0
                        for f in notes { for k in [0.996, 1.004] { let p = f * k * t; x += 2 * (p - p.rounded(.down)) - 1 } }
                        return Float(x * min(1, t * (half ? 6 : 400)) * exp(-t * (half ? 0.4 : 9)) * min(1, max(0, (long - t) * 40)))
                    }
                }
            }
            guard parts.contains(.drums) else { continue }
            // Sleigh bells on every beat, always. It's Christmas.
            for s in stride(from: 0, to: 16, by: 2) {
                var last: Float = 0, older: Float = 0
                add(at + swung(s), 0.16, s % 4 == 0 ? 0.13 : 0.07, 0.25) { t in
                    let n = noise(), hp = n - last - (last - older); older = last; last = n
                    let w: Double = 2 * .pi * t
                    let ring = Float(sin(w * 7_350) + sin(w * 8_610) + sin(w * 5_930)), shake: Double = exp(-t * 26) * (0.6 + 0.4 * sin(w * 31))
                    return (hp * 0.35 + ring * 0.35) * Float(shake)
                }
            }
            if quiet && bar < 3 { continue }
            if !quiet {
                for s in half ? [0, 10] : (bar % 2 == 0 ? [0, 6, 10] : [0, 3, 10, 15]) {
                    add(at + swung(s), 0.34, 0.95) { t in Float(sin(2 * .pi * (47 * t + 6.5 * (1 - exp(-t * 30)))) * exp(-t * 9)) }
                }
            }
            for s in quiet ? [12, 13, 14, 15] : [4, 12] + (bar % 8 == 7 ? [14, 15] : []) {
                var last: Float = 0
                add(at + swung(s), 0.24, quiet ? 0.18 + Float(s - 12) * 0.07 : 0.5) { t in
                    let n = noise(), hp = n - last * 0.6; last = n
                    let one: Double = 0.7 * exp(-abs(t - 0.011) * 240), two: Double = 0.5 * exp(-abs(t - 0.023) * 240)
                    let claps = Float(exp(-t * 19) + one + two), body: Double = 0.35 * sin(2 * .pi * 196 * t) * exp(-t * 30)
                    return hp * 0.5 * claps + Float(body)
                }
            }
            if !quiet {
                // Hats, with a triplet roll into every other bar.
                var hits: [Double] = stride(from: 0, to: 16, by: 2).map { swung($0) }
                let roll: [Double] = [3.1667, 3.3333, 3.6667, 3.8333]
                hits += bar % 2 == 1 ? roll : [2.75]
                for (n, b) in hits.enumerated() {
                    var last: Float = 0
                    add(at + b, 0.05, n % 2 == 0 ? 0.13 : 0.2, -0.3) { t in let x = noise(), hp = x - last; last = x; return hp * Float(exp(-t * 85)) }
                }
            }
        }
        let m = max(l.map(abs).max() ?? 1, r.map(abs).max() ?? 1)
        // A touch of squash, so the kick and the bells fit in the same room.
        let shape = { (x: Float) in tanh(x / m * 1.7) / tanh(1.7) * 0.89 }
        return (l.map(shape), r.map(shape))
    }

    // MARK: The other one

    /// The lines, as a phone would translate them. The Mac reads them.
    static let shouts = ["叮当铃铛，叮当铃铛，叮当，所有的道路。", "一匹马，敞开的雪橇，没有安全带。", "圣诞老人，已读不回。", "走你！", "猛的！"]

    /// Same tune at 160, screamed by a broken synth. Rage first, jerk drums second.
    /// Counted at 80, so its claps land on two and four next to everything else.
    static func rage(voices: [[Float]]) -> Sound {
        let spb = 60.0 / 160, bars = 48, total = Int((Double(bars) * 4 * spb * sampleRate).rounded())
        var l = [Float](repeating: 0, count: total), r = l, bassBus = l, synthL = l, synthR = l, seed: UInt32 = 666
        func noise() -> Float { seed = seed &* 1_664_525 &+ 1_013_904_223; return Float(seed >> 8) / Float(1 << 23) - 1 }
        func add(_ a: inout [Float], _ b: inout [Float], _ beat: Double, _ seconds: Double, _ gl: Float, _ gr: Float, _ f: (Double) -> Float) {
            let start = Int(beat * spb * sampleRate)
            for i in 0..<Int(seconds * sampleRate) { let x = f(Double(i) / sampleRate), k = (start + i) % total; a[k] += x * gl; b[k] += x * gr }
        }
        func saw(_ p: Double) -> Double { 2 * (p - p.rounded(.down)) - 1 }
        // Bars: 0-7 build, 8-23 rage, 24-31 break, 32-47 jerk.
        func heavy(_ bar: Int) -> Bool { (8..<24).contains(bar) || bar >= 32 }
        let tune = melody.filter { $0.at < 64 }

        // The scream: detuned saws and a fifth, playing the actual melody.
        for (from, length) in [(0, 32.0), (32, 64.0), (96, 32.0), (128, 64.0)] {
            let loud = from == 32 || from == 128
            for n in tune where n.at < length {
                let f = hz(Double(semitones(n.step))), hold = n.length * spb, rise = (n.at / 32), gain: Float = loud ? 0.30 : 0.13
                var low = 0.0, lowR = 0.0
                let open = loud ? 0.75 : 0.03 + 0.25 * rise * rise       // the filter opens through the build
                let from = Double(from)
                add(&synthL, &synthR, from + n.at, hold, gain, gain) { t in
                    let wob = 1 + 0.004 * sin(2 * .pi * 6 * t)
                    var x = saw(f * wob * t) + saw(f * 1.009 * t) + saw(f * 0.991 * t)
                    x += 0.8 * saw(f * 0.5017 * t) + 0.5 * saw(f * 1.4983 * t)
                    low += (x - low) * open; lowR += (low - lowR) * open
                    let edge: Double = min(1, t * 400) * min(1, max(0, (hold - t) * 120))
                    return Float(tanh(lowR * 1.8) * edge)
                }
            }
        }
        // Bells, so nobody forgets what this is.
        for (from, length) in [(0.0, 32.0), (96, 32), (128, 64)] {
            for n in tune where n.at < length {
                let f = hz(Double(semitones(n.step)) + 12)
                add(&l, &r, from + n.at, 0.7, 0.22, 0.22) { t in
                    let w: Double = 2 * .pi * f * t
                    return Float((sin(w) + 0.4 * sin(w * 2.76) * exp(-t * 6)) * exp(-t * 5) * min(1, t * 700))
                }
            }
        }
        let roots: [Double] = [-15, -15, -19, -12, -19, -12, -22, -17, -15, -15, -19, -12, -19, -12, -17, -15]
        var kicks: [Double] = []
        for bar in 0..<bars where heavy(bar) {
            let at = Double(bar) * 4, jerk = bar >= 32, root = roots[(bar - 8) % 16 < 0 ? 0 : (jerk ? bar - 32 : bar - 8) % 16]
            // 808 straight into the red
            let line: [(Double, Double, Double)] = jerk ? [(0, 0.7, 0), (0.75, 0.5, 0), (1.5, 0.9, 0), (2.75, 0.5, 12), (3.25, 0.7, 0)] : [(0, 1.4, 0), (1.5, 1.2, 0), (2.75, 0.4, 12), (3.25, 0.7, 0)]
            for (b, len, up) in line {
                let f = hz(root + up - 12), hold = len * spb
                add(&bassBus, &synthL, at + b, hold, 1, 0) { t in
                    let phase = f * t + f * 1.2 / 40 * (1 - exp(-t * 40))
                    return Float(tanh(7 * sin(2 * .pi * phase) * exp(-t * 0.9)) * min(1, t * 600) * min(1, max(0, (hold - t) * 80)))
                }
            }
            let kick: [Double] = jerk ? (bar % 2 == 0 ? [0, 0.75, 1.5, 3.25] : [0, 0.75, 2.75, 3.25, 3.5]) : (bar % 2 == 0 ? [0, 1.5, 3.25] : [0, 0.75, 2.75])
            for b in kick {
                kicks.append(at + b)
                add(&l, &r, at + b, 0.26, 1.0, 1.0) { t in Float(tanh(2.5 * sin(2 * .pi * (50 * t + 7 * (1 - exp(-t * 38)))) * exp(-t * 11))) }
            }
            // One big clap on three. Jerk adds the stumbling ones.
            let claps: [(Double, Float)] = jerk ? [(2, 1.1), (0.5, 0.28), (1.25, 0.34), (3.0, 0.28), (3.75, 0.45)] : [(2, 1.1)] + (bar % 8 == 7 ? [(3, 0.4), (3.25, 0.45), (3.5, 0.5), (3.75, 0.6)] : [])
            for (b, g) in claps {
                var last: Float = 0
                add(&l, &r, at + b, 0.2, g, g) { t in
                    let n = noise(), hp = n - last * 0.7; last = n
                    let two: Double = 0.8 * exp(-abs(t - 0.012) * 260), env = Float(exp(-t * 20) + two)
                    return hp * 0.62 * env + Float(0.3 * sin(2 * .pi * 210 * t) * exp(-t * 28))
                }
            }
            var hats: [Double] = stride(from: 0.0, to: 4, by: 0.5).map { $0 }
            if bar % 2 == 1 { hats += [3.125, 3.25, 3.375, 3.625, 3.75, 3.875] } else { hats += [1.6667, 1.8333] }
            for (k, b) in hats.enumerated() {
                var last: Float = 0
                let g: Float = k % 2 == 0 ? 0.42 : 0.27
                add(&l, &r, at + b, 0.045, g, g * 0.8) { t in let x = noise(), hp = x - last; last = x; return hp * Float(exp(-t * 90)) }
            }
        }
        // Risers into both drops, and a crash on top of each.
        for (end, length) in [(32.0, 16.0), (128, 16)] {
            let seconds = length * spb; var lp: Float = 0
            add(&l, &r, end - length, seconds, 0.22, 0.22) { t in
                let k = t / seconds; lp += (noise() - lp) * Float(0.02 + 0.6 * k * k)
                return lp * Float(k * k)
            }
            for k in 0..<16 {       // snare roll, twice as fast at the end
                let b = k < 8 ? Double(k) * 0.5 : 4 + Double(k - 8) * 0.25; var last: Float = 0
                let g = 0.12 + Float(k) * 0.02
                add(&l, &r, end - 6 + b, 0.1, g, g) { t in let n = noise(), hp = n - last * 0.6; last = n; return hp * Float(exp(-t * 30)) }
            }
            var last: Float = 0
            add(&l, &r, end, 1.8, 0.3, 0.3) { t in let n = noise(), hp = n - last; last = n; return hp * Float(exp(-t * 2.6)) }
        }
        // The kick shoves the synths out of the way.
        var duck = [Float](repeating: 1, count: total)
        for b in kicks {
            let start = Int(b * spb * sampleRate)
            for i in 0..<Int(0.16 * sampleRate) { let k = (start + i) % total; duck[k] = min(duck[k], 0.15 + 0.85 * Float(i) / Float(0.16 * sampleRate)) }
        }
        // Air: what the synth has above about 2 kHz, turned up and bent.
        var slowL: Float = 0, slowR: Float = 0
        for i in 0..<total {
            slowL += (synthL[i] - slowL) * 0.23; slowR += (synthR[i] - slowR) * 0.23
            synthL[i] += tanh((synthL[i] - slowL) * 5) * 0.34; synthR[i] += tanh((synthR[i] - slowR) * 5) * 0.34
        }
        let delay = Int(0.75 * spb * sampleRate)
        for i in 0..<total {
            let j = i >= delay ? i - delay : i + total - delay
            l[i] += (synthL[i] + 0.28 * synthR[j]) * duck[i] + bassBus[i] * 0.5
            r[i] += (synthR[i] + 0.16 * synthL[j]) * duck[i] + bassBus[i] * 0.5
        }
        // The voice: slowed down, and left in peace while it talks.
        func speak(_ n: Int, _ beat: Double, _ gain: Float, _ speed: Double = 0.84) {
            guard n < voices.count, voices[n].count > 100 else { return }
            let v = voices[n], start = Int(beat * spb * sampleRate), top = v.map(abs).max() ?? 1
            for i in 0..<Int(Double(v.count - 2) / speed) {
                let p = Double(i) * speed, k = Int(p), f = Float(p - Double(k)), x = tanh((v[k] + (v[k + 1] - v[k]) * f) / max(0.01, top) * 2.2) * gain, o = (start + i) % total
                l[o] = l[o] * 0.55 + x; r[o] = r[o] * 0.55 + x
            }
        }
        speak(0, 0, 0.55); speak(4, 30.5, 0.9); speak(3, 47, 0.7); speak(4, 63, 0.7); speak(3, 79, 0.7)
        speak(1, 97, 0.6); speak(2, 110, 0.65); speak(4, 126.5, 0.9); speak(4, 143, 0.7); speak(3, 159, 0.7); speak(4, 175, 0.7)

        let m = max(l.map(abs).max() ?? 1, r.map(abs).max() ?? 1)
        let shape = { (x: Float) in tanh(x / m * 3.2) * 0.9 }
        return Sound(name: "叮当 猛的", left: l.map(shape), right: r.map(shape), beat: Beat(bpm: 80, offset: 0),
                     padNames: ["叮当", "猛的", "缓缓", "再来"], cues: [0, 8, 24, 32].map { $0 * 4 * spb })
    }

    static func sleighBells() -> Sound {
        var seed: UInt32 = 24, last: Float = 0
        let out: [Float] = (0..<Int(0.9 * sampleRate)).map { i in
            let t = Double(i) / sampleRate, shake = t.truncatingRemainder(dividingBy: 0.15)
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let n = Float(seed >> 8) / Float(1 << 23) - 1, hp = n - last; last = n
            let ring: Double = [4_870.0, 5_930, 7_350, 8_610].reduce(0.0) { $0 + sin(2 * .pi * $1 * t) }
            let shape: Double = exp(-shake * 16) * min(1, (0.9 - t) * 8) * min(1, t * 500)
            return (hp * 0.5 + Float(ring) * 0.3) * Float(shape)
        }
        return Sound(name: "JINGLE", left: out)
    }
    static func chime() -> Sound {
        let out: [Float] = (0..<Int(1.1 * sampleRate)).map { i in
            let t = Double(i) / sampleRate
            var x = 0.0
            for (k, s) in [0.0, 4, 7, 12].enumerated() {
                let u = t - Double(k) * 0.07; if u < 0 { continue }
                let w: Double = 2 * .pi * hz(s + 12) * u, over: Double = 0.4 * sin(w * 2.76) * exp(-u * 5)
                x += (sin(w) + over) * exp(-u * 4) * min(1, u * 800)
            }
            return Float(x * min(1, (1.1 - t) * 10))
        }
        return Sound(name: "BELLS", left: out)
    }
}
