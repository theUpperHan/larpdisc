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

    /// The carol, as a phone would translate it, and who on the Mac reads it.
    static let shouts: [(text: String, voice: String)] = [
        ("叮当铃铛，叮当铃铛，叮当，所有的道路。", "Tingting"),             // 0  jingle all the way
        ("哦，什么乐趣，它是去骑，在一匹马，打开雪橇里。", "Tingting"),       // 1  oh what fun it is to ride
        ("笑，所有的道路。哈。哈。哈。", "Grandpa"),                         // 2  laughing all the way
        ("圣诞老人，已读不回。", "Tingting"),                                // 3
        ("驯鹿，没有驾照。", "Grandma"),                                     // 4
        ("猛的！", "Tingting"), ("走你！", "Tingting"),                      // 5 6
        ("猛的！", "Rocko"), ("所有的道路！", "Rocko"),                      // 7 8
        ("嘿！", "Grandpa"), ("叮当！", "Grandma"), ("哈哈哈哈哈！", "Rocko"), // 9 10 11
    ]

    /// What the remix shouts with. The last line gives way to a real laughing box.
    static func voices(_ said: [Sound?]) -> [[Float]] {
        (0..<shouts.count).map { $0 == 11 && !Moxing.box.isEmpty ? Moxing.box : said[$0]?.left ?? [] }
    }

    static let rageBars = 68
    static let rageDrops = [8, 32, 52]        // bars

    /// Same tune at 160, screamed by a broken synth: rage, then jerk, then four kicks to the bar until it falls over.
    /// Counted at 80, so its claps land on two and four next to everything else.
    static func rage(voices: [[Float]]) -> Sound {
        let spb = 60.0 / 160, total = Int((Double(rageBars) * 4 * spb * sampleRate).rounded())
        let empty = [Float](repeating: 0, count: total)
        var drumL = empty, drumR = empty, bass = empty, synthL = empty, synthR = empty, softL = empty, softR = empty, voxL = empty, voxR = empty, none = empty
        var seed: UInt32 = 666
        func noise() -> Float { seed = seed &* 1_664_525 &+ 1_013_904_223; return Float(seed >> 8) / Float(1 << 23) - 1 }
        func add(_ a: inout [Float], _ b: inout [Float], _ beat: Double, _ seconds: Double, _ gl: Float, _ gr: Float, _ f: (Double) -> Float) {
            let start = Int(beat * spb * sampleRate)
            for i in 0..<Int(seconds * sampleRate) where start + i < total { let x = f(Double(i) / sampleRate); a[start + i] += x * gl; b[start + i] += x * gr }
        }
        func saw(_ p: Double) -> Double { 2 * (p - p.rounded(.down)) - 1 }
        let tune = melody.filter { $0.at < 64 }, drops = rageDrops.map { Double($0) * 4 }
        // Everything stops before each drop. One shout, then a moment of nothing at all. That hole is what makes it land.
        let holes = [(29.0, 32.0), (124, 128), (205, 208), (62, 64), (158, 160), (238, 240)]
        func silent(_ beat: Double) -> Bool { holes.contains { beat >= $0.0 - 0.01 && beat < $0.1 - 0.01 } }

        // MARK: The build. Thin, narrow, no low end, and it keeps promising.
        for (from, length, late) in [(0.0, 29.0, 0.0), (96, 28, 0), (192, 13, 16)] {
            for n in tune where n.at < length {
                let f = hz(Double(semitones(n.step))), hold = n.length * spb, rise = (n.at + late) / 32
                add(&softL, &softR, from + n.at, min(0.8, hold + 0.3), 0.30, 0.30) { t in
                    let w: Double = 2 * .pi * f * 2 * t
                    return Float((sin(w) + 0.4 * sin(w * 2.76) * exp(-t * 6)) * exp(-t * 5) * min(1, t * 700))
                }
                var low = 0.0; let open = 0.02 + 0.3 * rise * rise
                add(&softL, &softR, from + n.at, hold, 0.10, 0.10) { t in
                    let x = saw(f * t) + saw(f * 1.006 * t); low += (x - low) * open
                    return Float(low * min(1, t * 300) * min(1, max(0, (hold - t) * 100)))
                }
            }
        }
        for d in drops {
            let from = max(d - 16, d == drops[2] ? 192 : 0), end = d == drops[1] ? d - 4 : d - 3, seconds = (end - from) * spb; var lp: Float = 0, slow: Float = 0
            add(&softL, &softR, from, seconds, 0.20, 0.20) { t in
                let k = t / seconds; lp += (noise() - lp) * Float(0.05 + 0.7 * k * k); slow += (lp - slow) * 0.05
                return (lp - slow) * Float(k * k)
            }
            // Snare roll: eighths, sixteenths, thirty-seconds, climbing in pitch.
            var b = end - 8, k = 0
            while b < end - 0.01 {
                let left = end - b, step = left > 4 ? 0.5 : left > 2 ? 0.25 : 0.125, up = 1 + (8 - left) / 9; var last: Float = 0
                let g = Float(0.08 + 0.022 * (8 - left))
                add(&softL, &softR, b, 0.09, g, g) { t in let n = noise(), hp = n - last * 0.8; last = n; return hp * Float(exp(-t * 34)) + Float(0.5 * sin(2 * .pi * 210 * up * t) * exp(-t * 30)) }
                b += step; k += 1
            }
        }

        // MARK: The drops
        func section(_ bar: Int) -> Int? { (8..<24).contains(bar) ? 0 : (32..<48).contains(bar) ? 1 : bar >= 52 ? 2 : nil }
        for (which, d) in drops.enumerated() {
            for n in tune where !silent(d + n.at) {
                let f = hz(Double(semitones(n.step))), hold = n.length * spb, hot = which == 2
                // A different stack of saws in each ear. Long notes get chopped so they never just sit there.
                func scream(_ detune: [Double]) -> (Double) -> Float {
                    var low = 0.0
                    return { t in
                        var x = 0.0
                        for k in detune { x += saw(f * k * t + k * 7) }
                        x += 0.9 * saw(f * 0.5 * detune[0] * t) + 0.55 * saw(f * 1.4983 * detune[1] * t) + (hot ? 0.6 * saw(f * 2 * detune[2] * t) : 0)
                        low += (x - low) * 0.8
                        let beat = t / spb, gate = n.length >= 2 ? ((beat * 2).truncatingRemainder(dividingBy: 1) < 0.6 ? 1.0 : 0.25) : 1
                        return Float(tanh(low * 1.5) * gate * min(1, t * 500) * min(1, max(0, (hold - t) * 120)))
                    }
                }
                add(&synthL, &none, d + n.at, hold, 0.55, 0, scream([1, 1.011, 0.988, 1.021]))
                add(&synthR, &none, d + n.at, hold, 0.55, 0, scream([1.002, 0.991, 1.014, 0.979]))
            }
            // Impact: a falling boom, a wall of noise and one enormous chord.
            add(&drumL, &drumR, d, 1.3, 0.9, 0.9) { t in Float(tanh(3 * sin(2 * .pi * (38 * t + 11 * (1 - exp(-t * 9))))) * exp(-t * 2.4)) }
            var a: Float = 0, b: Float = 0
            add(&drumL, &none, d, 2.2, 0.55, 0) { t in let n = noise(), hp = n - a; a = n; return hp * Float(exp(-t * 2.2)) }
            add(&drumR, &none, d, 2.2, 0.55, 0) { t in let n = noise(), hp = n - b; b = n; return hp * Float(exp(-t * 2.2)) }
            for (k, s) in [-15.0, -8, -3, 0, 4, 9].enumerated() {
                let f = hz(s)
                add(&synthL, &synthR, d, 0.5, k % 2 == 0 ? 0.34 : 0.12, k % 2 == 0 ? 0.12 : 0.34) { t in Float((saw(f * t) + saw(f * 1.008 * t)) * exp(-t * 5) * min(1, t * 900)) }
            }
        }

        let roots: [Double] = [-15, -15, -19, -12, -19, -12, -22, -17, -15, -15, -19, -12, -19, -12, -17, -15]
        var kicks: [Double] = []
        func kick(_ at: Double, _ hard: Bool, _ root: Double) {
            guard !silent(at) else { return }
            kicks.append(at)
            let tail = hz(root - 12), length = hard ? 0.34 : 0.24
            // Click for the attack, a knock around 180 Hz that small speakers can play, then the weight.
            add(&drumL, &drumR, at, length, 1.15, 1.15) { t in
                let sweep = 7.5 * (1 - exp(-t * 42)) + (hard ? 2.2 : 1.2) * (1 - exp(-t * 160))
                let body = sin(2 * .pi * ((hard ? tail : 50) * t + sweep))
                let knock = 0.7 * sin(2 * .pi * 185 * t) * exp(-t * 45), click = Double(noise()) * 0.8 * exp(-t * 700)
                let shape: Double = exp(-max(0, t - 0.045) * (hard ? 11 : 15)) * min(1, max(0, (length - t) * 60))      // full for 45 ms, then out of the way
                return Float(tanh((body + knock) * (hard ? 7 : 3.4) + click) * shape)
            }
        }
        func clap(_ at: Double, _ g: Float) {
            guard !silent(at) else { return }
            for ear in 0...1 {
                var last: Float = 0; let shift = ear == 0 ? 0.010 : 0.014
                let f: (Double) -> Float = { t in
                    let n = noise(), hp = n - last * 0.75; last = n
                    let again: Double = 0.9 * exp(-abs(t - shift) * 260) + 0.7 * exp(-abs(t - shift * 2.1) * 260)
                    return tanh((hp * 0.8 * Float(exp(-t * 15) + again) + Float(0.6 * sin(2 * .pi * 205 * t) * exp(-t * 24))) * 1.8)
                }
                if ear == 0 { add(&drumL, &none, at, 0.28, g, 0, f) } else { add(&drumR, &none, at, 0.28, g, 0, f) }
            }
        }
        func hat(_ at: Double, _ g: Float, _ pan: Float, _ ring: Double = 90) {
            guard !silent(at) else { return }
            var last: Float = 0
            add(&drumL, &drumR, at, ring < 40 ? 0.16 : 0.045, g * (1 - pan), g * (1 + pan)) { t in let x = noise(), hp = x - last; last = x; return hp * Float(exp(-t * ring)) }
        }
        for bar in 0..<rageBars {
            guard let part = section(bar) else { continue }
            let at = Double(bar) * 4, k = bar - rageDrops[part], root = roots[k % 16]
            func low(_ b: Double, _ len: Double, _ up: Double = 0) {
                guard !silent(at + b) else { return }
                let f = hz(root + up - 12), hold = len * spb
                add(&bass, &none, at + b, hold, 1, 0) { t in
                    let phase = f * t + f * 1.4 / 40 * (1 - exp(-t * 40)), s = sin(2 * .pi * phase)
                    // Folded over on itself, so there's a growl even where there's no woofer.
                    let growl = sin(2 * .pi * phase * 2 + 2.6 * s)
                    return Float(tanh(8 * s * exp(-t * 0.8)) * 0.75 + tanh(growl * 2.5) * 0.45 * exp(-t * 2.2)) * Float(min(1, t * 600) * min(1, max(0, (hold - t) * 80)))
                }
            }
            switch part {
            case 0:
                for b in k % 2 == 0 ? [0, 1.5, 3.25] : [0, 0.75, 2.75] { kick(at + b, false, root) }
                low(0, 1.4); low(1.5, 1.2); low(2.75, 0.4, 12); low(3.25, 0.7)
                clap(at + 2, 1.15)
                if k % 8 == 7 { for (j, b) in [3.0, 3.25, 3.5, 3.75].enumerated() { clap(at + b, 0.5 + 0.15 * Float(j)) } }
            case 1:
                for b in k % 2 == 0 ? [0, 0.75, 1.5, 3.25] : [0, 0.75, 2.75, 3.25, 3.5] { kick(at + b, false, root) }
                low(0, 0.7); low(0.75, 0.5); low(1.5, 0.9); low(2.75, 0.5, 12); low(3.25, 0.7)
                clap(at + 2, 1.15); for (b, g) in [(0.5, 0.32), (1.25, 0.4), (3.0, 0.32), (3.75, 0.5)] as [(Double, Float)] { clap(at + b, g) }
            default:
                for b in 0..<4 { kick(at + Double(b), true, root); low(Double(b) + 0.5, 0.45, b == 3 ? 12 : 0); hat(at + Double(b) + 0.5, 0.5, 0.1, 26) }
                clap(at + 1, 0.8); clap(at + 3, 0.8)
                if k % 4 == 3 { for j in 0..<4 { kick(at + 3 + Double(j) * 0.25, true, root + Double(j) * 2) } }
            }
            for j in 0..<8 { hat(at + Double(j) * 0.5, j % 2 == 0 ? 0.42 : 0.3, j % 2 == 0 ? -0.35 : 0.35) }
            for b in k % 2 == 1 ? [3.125, 3.25, 3.375, 3.625, 3.75, 3.875] : [1.6667, 1.8333] { hat(at + b, 0.3, b.truncatingRemainder(dividingBy: 0.5) == 0.25 ? 0.6 : -0.6) }
        }

        // MARK: The voice
        func speak(_ n: Int, _ beat: Double, _ gain: Float, _ speed: Double = 0.84, pan: Float = 0, dirt: Float = 2.4, most: Double = 99) {
            guard n < voices.count, voices[n].count > 100 else { return }
            let v = voices[n], start = Int(beat * spb * sampleRate), top = max(0.01, v.map(abs).max() ?? 1), length = min(Int(Double(v.count - 2) / speed), Int(most * spb * sampleRate))
            for i in 0..<length where start + i < total {
                let p = Double(i) * speed, k = Int(p), f = Float(p - Double(k)), edge = Float(min(1, Double(length - i) / 200))
                let x = tanh((v[k] + (v[k + 1] - v[k]) * f) / top * dirt) * gain * edge
                voxL[start + i] += x * (1 - max(0, pan)); voxR[start + i] += x * (1 + min(0, pan))
            }
        }
        /// Everyone at once: a giant in the middle, two idiots at the sides.
        func gang(_ n: Int, _ other: Int, _ beat: Double, _ g: Float, _ speed: Double = 0.62) {
            speak(n, beat, g, speed, dirt: 5); speak(other, beat, g * 0.7, 0.9, pan: -0.7, dirt: 4); speak(n, beat + 0.03, g * 0.6, 1.3, pan: 0.7, dirt: 4)
        }
        /// 猛猛猛猛猛的
        func stutter(_ n: Int, _ beat: Double, _ count: Int, _ step: Double, _ g: Float) {
            for k in 0..<count { speak(n, beat + Double(k) * step, g, 0.8 + 0.07 * Double(k), pan: k % 2 == 0 ? -0.5 : 0.5, dirt: 4, most: step * 0.9) }
        }
        func echo(_ n: Int, _ beat: Double, _ g: Float, _ speed: Double) { for k in 0..<4 { speak(n, beat + Double(k) * 0.75, g * pow(0.5, Float(k)), speed, pan: k == 0 ? 0 : k % 2 == 0 ? 0.8 : -0.8) } }

        speak(0, 0, 0.6); speak(1, 14, 0.5, 0.9)
        gang(5, 7, 29.2, 0.95)                                                   // into the hole: 猛的!
        gang(9, 9, 34, 0.5); stutter(5, 39, 4, 0.25, 0.6); echo(6, 46, 0.6, 0.8); speak(10, 50, 0.6, 1.5, pan: -0.6); speak(10, 51, 0.6, 1.2, pan: 0.6); speak(10, 52, 0.6, 0.7)
        speak(8, 55, 0.7, 0.8); gang(6, 9, 62.05, 0.95, 0.9)                         // band stops: 走你!
        gang(9, 9, 66, 0.5); speak(11, 70, 0.6, 1.1, pan: 0.5); stutter(5, 78, 8, 0.25, 0.6); speak(8, 86, 0.7, 0.7); echo(5, 92, 0.7, 0.8)
        speak(2, 97, 0.65); speak(3, 110, 0.6)
        gang(8, 7, 124.2, 0.95, 0.78)                                                  // 所有的道路!
        for b in stride(from: 130.0, to: 156, by: 8) { gang(9, 9, b, 0.5); speak(10, b + 3, 0.55, 1.6, pan: -0.6); speak(10, b + 3.5, 0.55, 1.6, pan: 0.6) }
        speak(11, 141, 0.6, 0.85); stutter(6, 149, 4, 0.25, 0.65); gang(5, 7, 158.05, 0.95, 0.9)
        speak(11, 163, 0.6, 1.2, pan: -0.5); echo(8, 171, 0.65, 0.8); stutter(5, 182, 8, 0.25, 0.65)
        speak(4, 193, 0.65); stutter(5, 202, 6, 0.25, 0.6); gang(5, 7, 205.2, 1)  // 猛猛猛猛猛的
        for b in stride(from: 210.0, to: 236, by: 4) { gang(9, 9, b, 0.45) }
        speak(8, 220, 0.7, 0.75); speak(11, 228, 0.65, 0.8); gang(6, 9, 238.05, 0.95, 0.9)
        for b in stride(from: 242.0, to: 268, by: 4) { gang(b.truncatingRemainder(dividingBy: 8) == 2 ? 5 : 9, 9, b, 0.55) }
        speak(11, 252, 0.65, 0.7); stutter(5, 266, 8, 0.25, 0.7)

        // MARK: The mix
        var duck = [Float](repeating: 1, count: total)
        for b in kicks { let start = Int(b * spb * sampleRate), n = Int(0.13 * sampleRate); for i in 0..<n where start + i < total { duck[start + i] = min(duck[start + i], 0.12 + 0.88 * Float(i) / Float(n)) } }
        // Tape stop: the last beat before each hole grinds to a halt.
        func stopTape(_ x: inout [Float], _ beat: Double) {
            let start = Int((beat - 1) * spb * sampleRate), n = Int(spb * sampleRate), old = Array(x[start..<start + n])
            for i in 0..<n { let t = Double(i), p = t - t * t / Double(2 * n), k = Int(p); x[start + i] = (old[k] + (old[min(n - 1, k + 1)] - old[k]) * Float(p - Double(k))) * Float(min(1, Double(n - i) / 900)) }
        }
        for h in holes { stopTape(&softL, h.0); stopTape(&softR, h.0); stopTape(&synthL, h.0); stopTape(&synthR, h.0) }
        var hush = [Float](repeating: 1, count: total)
        for h in holes {       // and then nothing. Only the voice.
            let a = Int(h.0 * spb * sampleRate), b = Int(h.1 * spb * sampleRate)
            for i in a..<b { let g = max(0, 1 - Float(i - a) / 500); hush[i] = max(0, 1 - Float(i - a) / 9_000); softL[i] *= g; softR[i] *= g; synthL[i] *= g; synthR[i] *= g; bass[i] *= g; drumL[i] *= g; drumR[i] *= g }
        }
        for h in holes {
            let b = Int(h.1 * spb * sampleRate), n = Int((h.1 - h.0 > 2.5 ? 0.7 : 0.25) * spb * sampleRate)
            for i in b - n..<b { let g = max(0, 1 - Float(i - (b - n)) / 700); voxL[i] *= g; voxR[i] *= g }
        }
        let delay = Int(0.75 * spb * sampleRate)
        var l = empty, r = empty, slowL: Float = 0, slowR: Float = 0, talk: Float = 0
        for i in 0..<total {
            let j = i - delay, still = hush[i], eL = j >= 0 ? synthR[j] * still : 0, eR = j >= 0 ? synthL[j] * still : 0
            slowL += (synthL[i] - slowL) * 0.23; slowR += (synthR[i] - slowR) * 0.23
            let airL = tanh((synthL[i] - slowL) * 4) * 0.42, airR = tanh((synthR[i] - slowR) * 4) * 0.42
            let v = max(abs(voxL[i]), abs(voxR[i])); talk += (v - talk) * (v > talk ? 0.01 : 0.0004)
            let room = 1 - 0.45 * min(1, talk * 1.4)       // the music leans back while someone's yelling
            let sL = (synthL[i] + airL + 0.25 * eL) * duck[i] * 0.80, sR = (synthR[i] + airR + 0.25 * eR) * duck[i] * 0.80, low = bass[i] * 0.40 * duck[i]
            // The music gets crushed on its own and kept under a ceiling. Everything above that belongs to the drums.
            let mL = tanh((sL + low) * 1.5) * 0.60, mR = tanh((sR + low) * 1.5) * 0.60
            l[i] = (mL + drumL[i] * 0.95) * room + softL[i] * 0.42 * room + voxL[i] * 0.85
            r[i] = (mR + drumR[i] * 0.95) * room + softR[i] * 0.42 * room + voxR[i] * 0.85
            l[i] = tanh(l[i] * 1.15) * 0.97; r[i] = tanh(r[i] * 1.15) * 0.97
        }
        return Sound(name: "叮当 猛的", left: l, right: r, beat: Beat(bpm: 80, offset: 0),
                     padNames: ["叮当", "猛的", "再猛", "炸"], cues: [0, 8, 32, 52].map { $0 * 4 * spb }, loud: true)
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
