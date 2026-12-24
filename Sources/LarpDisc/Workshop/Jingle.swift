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
        var (l, r) = render(parts: Set(Part.allCases))
        let tag = Moxing.tag(tail: 4.5)
        for i in 0..<min(l.count, tag.l.count) { l[i] = tanh(l[i] * 0.6 + tag.l[i] * 0.75); r[i] = tanh(r[i] * 0.6 + tag.r[i] * 0.75) }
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
        ("叮当铃铛，叮当铃铛，叮当，我的微信是。", "Tingting"),             // 0  jingle all the way
        ("哦，什么乐趣，它是去骑，在一匹马，打开雪橇里。", "Tingting"),       // 1  oh what fun it is to ride
        ("笑，我的微信是。哈。哈。哈。", "Grandpa"),                         // 2  laughing all the way
        ("圣诞节，让我们疯狂鹿。", "Tingting"),                                 // 3
        ("我的微信是。", "Grandma"),                                     // 4
        ("猛的！", "Tingting"), ("走你！", "Tingting"),                      // 5 6
        ("猛的！", "Rocko"), ("噜噜噜！", "Rocko"),                      // 7 8
        ("嘿！", "Grandpa"), ("叮当！", "Grandma"), ("哈哈哈哈哈！", "Rocko"), // 9 10 11
        ("叮。", "Tingting"), ("当。", "Tingting"),                          // 12 13  these two sing
        ("大低音！", "Rocko"), ("疯狂鹿！", "Rocko@0.6"), ("快的！", "Tingting"),  // 14-16
    ]

    /// What the remix shouts with. One laugh gives way to a real laughing box, and the deer gets his yell.
    static func voices(_ said: [Sound?]) -> [[Float]] {
        (0..<shouts.count).map { n in
            if n == 11, !Moxing.box.isEmpty { return Moxing.box }
            if n == 15 { let d = Moxing.deer(said[n]?.left); if !d.isEmpty { return d } }
            if n == 8 { let l = Moxing.lulu(); if !l.isEmpty { return l } }
            return said[n]?.left ?? []
        }
    }

    static let rageBars = 128
    static let rageDrops = [8, 32, 56, 76, 100]        // bars, as you hear them
    private static let written = [8, 32, 52, 76, 100]  // and as they're written: the second and third trade places at the end

    /// Three minutes at 160, and no two drops alike: rage, four to the floor, a wall of bass, Jersey club, then drum and bass.
    /// Counted at 80, so its claps land on two and four next to everything else.
    static func rage(voices given: [[Float]]) -> Sound {
        let voices = given + (given.count == shouts.count ? [Moxing.tagShout(), Moxing.tagChop(), Array(given[0].dropFirst(Int(1.07 * sampleRate)))] : []), tag = shouts.count
        let spb = 60.0 / 160, total = Int((Double(rageBars) * 4 * spb * sampleRate).rounded())
        let empty = [Float](repeating: 0, count: total)
        var drumL = empty, drumR = empty, bass = empty, sub = empty, synthL = empty, synthR = empty, softL = empty, softR = empty, chordL = empty, chordR = empty, voxL = empty, voxR = empty, none = empty
        var seed: UInt32 = 666
        func noise() -> Float { seed = seed &* 1_664_525 &+ 1_013_904_223; return Float(seed >> 8) / Float(1 << 23) - 1 }
        func add(_ a: inout [Float], _ b: inout [Float], _ beat: Double, _ seconds: Double, _ gl: Float, _ gr: Float, _ f: (Double) -> Float) {
            let start = Int(beat * spb * sampleRate)
            for i in 0..<Int(seconds * sampleRate) where start + i < total { let x = f(Double(i) / sampleRate); a[start + i] += x * gl; b[start + i] += x * gr }
        }
        func saw(_ p: Double) -> Double { 2 * (p - p.rounded(.down)) - 1 }
        func edge(_ t: Double, _ hold: Double, _ attack: Double = 500, _ release: Double = 120) -> Double { min(1, t * attack) * min(1, max(0, (hold - t) * release)) }
        let tune = melody.filter { $0.at < 64 }, verse = melody.filter { $0.at >= 64 }.map { (at: $0.at - 64, step: $0.step, length: $0.length) }
        let drops = written.map { Double($0) * 4 }
        // Everything stops before each drop. One shout, then a moment of nothing at all. That hole is what makes it land.
        let holes = drops.enumerated().map { ($0 == 1 ? $1 - 2 : $1 - 3, $1) } + [(62.0, 64.0), (158, 160), (238, 240), (334, 336), (430, 432)]
        func silent(_ beat: Double) -> Bool { holes.contains { beat >= $0.0 - 0.01 && beat < $0.1 - 0.01 } }

        // MARK: The builds. Thin, narrow, no low end, and they keep promising.
        func bell(_ beat: Double, _ f: Double, _ hold: Double, _ g: Float) {
            add(&softL, &softR, beat, min(0.8, hold + 0.3), g, g) { t in
                // Struck metal: many partials that don't line up, and the high ones die first. One pure tone that rings on is a whistle.
                let w: Double = 2 * .pi * f * t
                let low: Double = 0.62 * sin(w) * exp(-t * 7) + 0.20 * sin(w * 2.003) * exp(-t * 16)
                let high: Double = 0.42 * sin(w * 3.01) * exp(-t * 11) + 0.34 * sin(w * 4.17) * exp(-t * 14) + 0.30 * sin(w * 5.43) * exp(-t * 17)
                let strike: Double = 0.22 * (sin(w * 8.9) + sin(w * 11.3)) * exp(-t * 38)
                return Float((low + high + strike) * min(1, t * 1_500))
            }
        }
        for (from, length, late) in [(0.0, 29.0, 0.0), (96, 30, 0), (192, 13, 16)] {
            for n in tune where n.at < length {
                let f = hz(Double(semitones(n.step))), hold = n.length * spb, rise = (n.at + late) / 32
                bell(from + n.at, f, hold, 0.30)
                var low = 0.0; let open = 0.09 + 0.25 * rise * rise
                add(&softL, &softR, from + n.at, hold, 0.10, 0.10) { t in
                    let x = saw(f * t) + saw(f * 1.012 * t) + saw(f * 0.5 * t); low += (x - low) * open
                    return Float(low * edge(t, hold, 300, 100))
                }
            }
        }
        // Bars 68 to 76: the same tune on a games console from 1985. Two square waves, a triangle and some hiss.
        for n in tune where n.at < 29 {
            let f = hz(Double(semitones(n.step)) + 12), hold = n.length * spb
            add(&softL, &softR, 272 + n.at, hold, 0.17, 0.12) { t in
                let duty = 0.25 + 0.25 * (t * 8).truncatingRemainder(dividingBy: 1).rounded(), p = (f * t).truncatingRemainder(dividingBy: 1)
                return ((p < duty ? 1 : -1) as Float) * Float(edge(t, hold, 900, 300) * (0.55 + 0.45 * exp(-t * 9)))
            }
        }
        for k in 0..<116 {      // chords, one note at a time and far too fast
            let bar = k / 16, root: Double = [-15, -15, -19, -12, -19, -12, -22, -17][bar % 8], third: Double = [-15, -22].contains(root) ? 3 : 4
            let f = hz(root + 12 + [0, third, 7, 12][k % 4]), at = 272 + Double(k) * 0.25
            add(&softR, &softL, at, 0.085, 0.13, 0.05) { t in ((f * t).truncatingRemainder(dividingBy: 1) < 0.5 ? 1 : -1) * Float(edge(t, 0.085, 900, 200)) }
            if k % 4 == 0 { add(&softL, &softR, at, 0.17, 0.22, 0.22) { t in let p = (f / 4 * t).truncatingRemainder(dividingBy: 1); return Float((abs(p * 4 - 2) - 1) * edge(t, 0.17, 900, 200)) } }
            if k % 4 == 2 { add(&softL, &softR, at, 0.05, 0.10, 0.10) { t in (noise() > 0 ? 1 : -1) * Float(exp(-t * 60)) } }
        }
        for (n, d) in drops.enumerated() {
            let from = d - [32, 32, 16, 16, 32][n], end = n == 1 ? d - 2 : d - 3, seconds = (end - from) * spb; var lp: Float = 0, slow: Float = 0
            add(&softL, &softR, from, seconds, 0.20, 0.20) { t in
                let k = t / seconds; lp += (noise() - lp) * Float(0.05 + 0.7 * k * k); slow += (lp - slow) * 0.05
                return (lp - slow) * Float(k * k)
            }
            // Snare roll: eighths, sixteenths, thirty-seconds, climbing in pitch.
            var b = end - 8
            while b < end - 0.01 {
                let left = end - b, step = left > 4 ? 0.5 : left > 2 ? 0.25 : 0.125, up = 1 + (8 - left) / 9; var last: Float = 0
                let g = Float(0.08 + 0.022 * (8 - left))
                add(&softL, &softR, b, 0.09, g, g) { t in let n = noise(), hp = n - last * 0.8; last = n; return hp * Float(exp(-t * 34)) + Float(0.5 * sin(2 * .pi * 210 * up * t) * exp(-t * 30)) }
                b += step
            }
        }

        // MARK: Singing. "叮" and "当" are both level tones, so one syllable is one note.
        func note(of x: [Float]) -> Double {
            guard x.count > 9_000 else { return 0 }
            let from = x.count / 4, size = 2_400; var best = (0, Float(-1))
            for lag in 90...420 where from + size + lag < x.count {
                var dot: Float = 0, a: Float = 1e-9, b: Float = 1e-9
                for i in stride(from: from, to: from + size, by: 2) { dot += x[i] * x[i + lag]; a += x[i] * x[i]; b += x[i + lag] * x[i + lag] }
                let r = dot / (a * b).squareRoot(); if r > best.1 + 0.015 { best = (lag, r) }
            }
            return best.0 > 0 && best.1 > 0.4 ? sampleRate / Double(best.0) : 0
        }
        let syllables = [12, 13].compactMap { n -> (x: [Float], hz: Double)? in
            guard n < voices.count else { return nil }
            let f = note(of: voices[n]); return f > 0 ? (voices[n], f) : nil
        }
        var sung = 0
        func sing(_ beat: Double, _ semis: Double, _ length: Double, _ g: Float, wide: Bool) {
            guard !syllables.isEmpty, !silent(beat) else { return }
            let s = syllables[sung % syllables.count]; sung += 1
            let top = max(0.01, s.x.map(abs).max() ?? 1), base = hz(semis)
            for (octave, gl, gr) in wide ? [(0.5, 1.0, 1.0), (1.0, 0.75, 0.15), (1.007, 0.15, 0.75)] : [(0.5, 1.0, 1.0)] as [(Double, Float, Float)] {
                let speed = base * octave / s.hz, hold = min(length * spb, Double(s.x.count - 2) / speed / sampleRate)
                add(&voxL, &voxR, beat, hold, g * gl, g * gr) { t in
                    let p = t * sampleRate * speed, k = Int(p); guard k + 1 < s.x.count else { return 0 }
                    return tanh((s.x[k] + (s.x[k + 1] - s.x[k]) * Float(p - Double(k))) / top * 2) * Float(edge(t, hold, 400, 60))
                }
            }
        }

        // MARK: The drops
        /// Rage 0, bass 1, hard 2, Jersey 3, drum and bass 4, everything 5.
        func section(_ bar: Int) -> (part: Int, from: Int)? {
            for (p, a, b) in [(0, 8, 24), (1, 32, 48), (2, 52, 68), (3, 76, 92), (4, 100, 116), (5, 116, 124)] where (a..<b).contains(bar) { return (p, a) }
            return nil
        }
        // A different stack of saws in each ear. Long notes get chopped so they never just sit there.
        func scream(_ beat: Double, _ n: (at: Double, step: Int, length: Double), _ g: Float, hot: Bool, chop: Double = 2) {
            guard !silent(beat) else { return }
            let f = hz(Double(semitones(n.step))), hold = n.length * spb
            func voice(_ detune: [Double]) -> (Double) -> Float {
                var low = 0.0
                return { t in
                    var x = 0.0
                    for k in detune { x += saw(f * k * t + k * 7) }
                    x += 0.9 * saw(f * 0.5 * detune[0] * t) + 0.55 * saw(f * 1.4983 * detune[1] * t)
                    if hot { x += 0.6 * saw(f * 2 * detune[2] * t) }
                    low += (x - low) * 0.8
                    let gate = n.length >= 2 ? ((t / spb * chop).truncatingRemainder(dividingBy: 1) < 0.6 ? 1.0 : 0.25) : 1
                    return Float(tanh(low * 1.5) * gate * edge(t, hold))
                }
            }
            // Never closer than this. Saws that nearly agree cancel out until one high harmonic is left, and that's a whistle.
            add(&synthL, &none, beat, hold, g, 0, voice([1, 1.011, 0.988, 1.021]))
            add(&synthR, &none, beat, hold, g, 0, voice([1.002, 0.991, 1.014, 0.979]))
        }
        for n in tune {
            scream(32 + n.at, n, 0.62, hot: n.at >= 32)
            scream(128 + n.at, n, n.at >= 32 ? 0.62 : 0.52, hot: n.at >= 32)
            scream(208 + n.at, n, 0.55, hot: true)
            scream(400 + n.at, n, 0.50, hot: n.at >= 32, chop: 4)
            if n.at >= 32 { scream(464 + n.at - 32, n, 0.58, hot: true, chop: 3) }
            // Jersey club: the words carry the tune, the synth only pokes at it.
            for k in 0..<max(1, Int(n.length)) { sing(304 + n.at + Double(k), Double(semitones(n.step)), 1, 0.55, wide: true) }
            scream(304 + n.at, (n.at, n.step, min(0.5, n.length)), 0.30, hot: false)
            if n.at >= 32 { for k in 0..<max(1, Int(n.length)) { sing(464 + n.at - 32 + Double(k), Double(semitones(n.step)), 1, 0.4, wide: true) } }
        }
        // Bars 92 to 100: nobody else in the room. The verse, sung with two words.
        for n in verse where n.at < 28.5 { for k in 0..<max(1, Int(n.length / 2)) { sing(368 + n.at + Double(k) * 2, Double(semitones(n.step)), min(2, n.length), 0.5, wide: n.at >= 16) } }
        for n in tune where n.at >= 48 { bell(496 + (n.at - 48), hz(Double(semitones(n.step))), n.length * spb, 0.34) }

        func impact(_ d: Double, _ g: Float) {
            // A falling boom, a wall of noise and one enormous chord.
            add(&drumL, &drumR, d, 1.3, 0.9 * g, 0.9 * g) { t in Float(tanh(3 * sin(2 * .pi * (38 * t + 11 * (1 - exp(-t * 9))))) * exp(-t * 2.4)) }
            for ear in 0...1 {
                var a: Float = 0
                let f: (Double) -> Float = { t in let n = noise(), hp = n - a; a = n; return hp * Float(exp(-t * 2.2)) }
                if ear == 0 { add(&drumL, &none, d, 2.2, 0.55 * g, 0, f) } else { add(&drumR, &none, d, 2.2, 0.55 * g, 0, f) }
            }
            for (k, s) in [-15.0, -8, -3, 0, 4, 9].enumerated() {
                let f = hz(s)
                add(&synthL, &synthR, d, 0.5, k % 2 == 0 ? 0.34 : 0.12, k % 2 == 0 ? 0.12 : 0.34) { t in Float((saw(f * t) + saw(f * 1.008 * t)) * exp(-t * 5) * min(1, t * 900)) }
            }
        }
        for d in drops { impact(d, 1) }
        /// A crash in one ear, then the other.
        func crash(_ at: Double, left: Bool, _ g: Float) {
            var a: Float = 0, b: Float = 0
            add(&drumL, &drumR, at, 2.4, g * (left ? 1 : 0.3), g * (left ? 0.3 : 1)) { t in
                let n = noise(), hp = n - a; a = n; b += (hp - b) * 0.75
                let ring = Float(sin(2 * .pi * 5_210 * t) + sin(2 * .pi * 7_330 * t) + sin(2 * .pi * 9_170 * t)) * 0.12
                return (b + ring) * Float(exp(-t * 2.4) * min(1, t * 900))
            }
        }
        for k in 0..<8 { crash(drops[0] + Double(k) * 8, left: k % 2 == 0, 0.42); if k == 0 || k == 4 { crash(drops[0] + Double(k) * 8 + 0.01, left: k % 2 == 1, 0.4) } }
        impact(464, 0.8); impact(160, 0.7)

        let roots: [Double] = [-15, -15, -19, -12, -19, -12, -22, -17, -15, -15, -19, -12, -19, -12, -17, -15]
        var kicks: [Double] = []
        func kick(_ at: Double, _ hard: Bool, _ root: Double, _ g: Float = 1, sung: Bool = false) {      // `sung`: only the front of the drum. The low end belongs to the 808, and two of them on one note cancel out.
            guard !silent(at) else { return }
            kicks.append(at)
            let tail = hz(root - 12), weight = 50.0, length = hard ? 0.34 : sung ? 0.10 : 0.24
            // Click for the attack, a knock around 180 Hz that small speakers can play, then the weight.
            add(&drumL, &drumR, at, length, 1.15 * g, 1.15 * g) { t in
                let sweep = 7.5 * (1 - exp(-t * 42)) + (hard ? 2.2 : 1.2) * (1 - exp(-t * 160))
                let body = sin(2 * .pi * ((hard ? tail : weight) * t + sweep)) * (sung ? exp(-t * 55) : 1)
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
        /// Bass you feel lives between about 41 and 78 Hz. Any note gets moved to the octave that lands there.
        func deepest(_ semis: Double) -> Double { var f = hz(semis); while f > 78 { f /= 2 }; while f < 41 { f *= 2 }; return f }
        /// An 808 that sings: it lands on the root of the chord within a few milliseconds and stays there.
        func tuned(_ at: Double, _ semis: Double, _ beats: Double, _ g: Float) {
            guard !silent(at) else { return }
            let f = deepest(semis), hold = beats * spb
            add(&sub, &none, at, hold, g, 0) { t in
                let turn: Double = 2 * .pi * (f * t + 1.1 * (1 - exp(-t * 70)))
                let body: Double = tanh(2.0 * sin(turn)) + 0.34 * sin(turn * 2) + 0.20 * sin(turn * 3) + 0.10 * sin(turn * 4)
                return Float(body * exp(-t * 0.9) * edge(t, hold, 140, 28)) * 0.8
            }
        }
        /// The chord of the bar, wide and clean: root, third, fifth and seventh, all from the key.
        func chord(_ at: Double, _ root: Double, _ beats: Double, _ g: Float) {
            guard !silent(at) else { return }
            let minor = root == -15 || root == -22, tones = [0, minor ? 3 : 4, 7, root == -17 || minor ? 10 : 11, 12].map { hz(root + 12 + $0) }, hold = beats * spb
            for ear in 0...1 {
                var low = 0.0, lower = 0.0; let side = ear == 0 ? 1.0035 : 0.9965
                let f: (Double) -> Float = { t in
                    var x = 0.0
                    for (k, h) in tones.enumerated() { x += saw(h * side * t + Double(k) * 0.37) + saw(h / side * t + Double(k) * 0.71) }
                    low += (x - low) * 0.22; lower += (low - lower) * 0.22
                    return Float(lower * 0.16 * edge(t, hold, 60, 14))
                }
                if ear == 0 { add(&chordL, &none, at, hold, g, 0, f) } else { add(&chordR, &none, at, hold, g, 0, f) }
            }
        }
        /// 嘣. One hit: a hard front, a note that drops into place, and then it gets out of the way so the next one can land.
        func boom(_ at: Double, _ semis: Double, _ beats: Double, _ g: Float = 1, chest: Bool = false) {
            guard !silent(at) else { return }
            let f = deepest(semis), hold = beats * spb
            kicks.append(at)
            add(&sub, &none, at, hold, g, 0) { t in
                // `chest`: a slower, longer fall and strong second and third harmonics, 90 to 250 Hz, the part a laptop can play.
                let fall = chest ? 8.5 * (1 - exp(-t * 15)) : 3.4 * (1 - exp(-t * 38))
                let turn: Double = 2 * .pi * (f * t + fall), two = chest ? 0.70 : 0.28, three = chest ? 0.36 : 0.20
                let s = sin(turn), body = tanh(3.6 * s) * (chest ? 1.25 : 1) + two * sin(turn * 2) + three * tanh(5 * sin(turn * 3))
                let shape: Double = exp(-max(0, t - 0.09) * (chest ? 3.0 : 4.2)) * edge(t, hold, chest ? 75 : 700, 55)     // under a kick it swells in just behind the click
                return Float(body * shape)
            }
            add(&drumL, &drumR, at, 0.09, 0.9 * g, 0.9 * g) { t in      // the knuckle
                let knock: Double = sin(2 * .pi * (120 * t + 2.2 * (1 - exp(-t * 90)))) * exp(-t * 42), click = Double(noise()) * exp(-t * 520)
                return Float(tanh(knock * 3 + click * 0.9) * edge(t, 0.09, 2_000, 90))
            }
        }
        /// The snarling voice: its mouth opens and closes at a speed of its own. `under` puts a sliding sub beneath it.
        func monster(_ at: Double, _ beats: Double, _ from: Double, _ to: Double, mouth: Double, _ g: Float, under: Bool = true) {
            guard !silent(at) else { return }
            let hold = beats * spb, a = deepest(from), b = deepest(to)
            var turn = 0.0
            if under {
                add(&sub, &none, at, hold, g, 0) { t in
                    let slide = min(1, max(0, (t / hold - 0.55) / 0.35)), f = a * pow(b / a, slide) * (1 + 0.9 * exp(-t * 34))
                    turn += f / sampleRate
                    return Float(tanh(2.2 * sin(2 * .pi * turn)) * edge(t, hold, 300, 40))
                }
            }
            for ear in 0...1 {
                var p = 0.0, low = 0.0, band = 0.0; let off = ear == 0 ? 1.004 : 0.996
                let f: (Double) -> Float = { t in
                    let slide = min(1, max(0, (t / hold - 0.55) / 0.35)), f = a * 2 * pow(b / a, slide) * off
                    p += f / sampleRate
                    let x = saw(p) + 0.8 * saw(p * 1.5) + 0.7 * sin(2 * .pi * p * 2 + 3 * sin(2 * .pi * p))
                    let wave = 0.5 - 0.5 * cos(2 * .pi * mouth * t / spb), cut = 260 + 4_200 * wave * wave
                    let w = 2 * sin(.pi * min(cut, 7_000) / sampleRate)
                    low += w * band; let high = x - low - 0.28 * band; band += w * high         // resonant, so it says "wow"
                    return Float(tanh((low * 0.6 + band * 1.3) * 3.2) * (0.45 + 0.55 * wave) * edge(t, hold, 300, 60))
                }
                if ear == 0 { add(&synthL, &none, at, hold, 0.95 * g, 0, f) } else { add(&synthR, &none, at, hold, 0.95 * g, 0, f) }
            }
        }
        for bar in 0..<rageBars {
            guard let (part, first) = section(bar) else { continue }
            let at = Double(bar) * 4, k = bar - first, root = roots[(part == 5 ? k + 8 : k) % 16]
            func low(_ b: Double, _ len: Double, _ up: Double = 0, g: Float = 1) {
                guard !silent(at + b) else { return }
                let f = hz(root + up - 12), hold = len * spb
                add(&bass, &none, at + b, hold, g, 0) { t in
                    let phase = f * t + f * 1.4 / 40 * (1 - exp(-t * 40)), s = sin(2 * .pi * phase)
                    // Folded over on itself, so there's a growl even where there's no woofer.
                    let growl = sin(2 * .pi * phase * 2 + 2.6 * s)
                    return Float(tanh(8 * s * exp(-t * 0.8)) * 0.75 + tanh(growl * 2.5) * 0.45 * exp(-t * 2.2)) * Float(edge(t, hold, 600, 80))
                }
            }
            var eighths = true
            switch part {
            case 0:
                // The tune leads. The 808 holds the root of the chord, the drums stay out of the way.
                chord(at, root, 3.9, 1)
                // Short notes with nothing after them: the gap is what makes the next one hit.
                tuned(at, root, 0.8, 1.3); if k % 2 == 1 { tuned(at + 1.5, root, 0.5, 1.05) }; tuned(at + 2.75, root, 0.6, 1.25)
                for b in k % 2 == 0 ? [0, 2.75] : [0, 1.5, 2.75] { kick(at + b, false, root, sung: true) }
                clap(at + 2, 1.15)
                if k % 8 == 7 { for (j, b) in [3.0, 3.25, 3.5, 3.75].enumerated() { clap(at + b, 0.5 + 0.15 * Float(j)) } }
            case 1:
                // Half the drums, twice the bass, and it still plays the song: long roots, one step into the next chord.
                let next = roots[(k + 1) % 16]
                chord(at, root, 3.9, 1.15)
                tuned(at, root, 1.15, 1.85); tuned(at + 2.5, root, 0.75, 1.75); if k % 2 == 1 { tuned(at + 3.5, next, 0.35, 1.25) }
                kick(at, false, root, 1.1, sung: true); kick(at + 2.5, false, root, 0.9, sung: true); clap(at + 2, 1.3)
                if k >= 8 { kick(at + 1.5, false, root, 0.8, sung: true) } else { eighths = false; for j in 0..<4 { hat(at + Double(j) + 0.5, 0.3, j % 2 == 0 ? -0.4 : 0.4) } }
            case 2:
                for b in 0..<4 { kick(at + Double(b), true, root); low(Double(b) + 0.5, 0.45, b == 3 ? 12 : 0); hat(at + Double(b) + 0.5, 0.5, 0.1, 26) }
                clap(at + 1, 0.8); clap(at + 3, 0.8)
                if k % 4 == 3 { for j in 0..<4 { kick(at + 3 + Double(j) * 0.25, true, root + Double(j) * 2) } }
            case 3:
                // Jersey: five kicks that trip over themselves. No squeaky bed: over this much music it's just somebody whistling.
                for b in [0, 1, 2, 2.75, 3.5] { kick(at + b, false, root); low(b, b == 2 ? 0.7 : 0.6) }
                clap(at + 1, 0.55); clap(at + 2, 1.0); clap(at + 3.5, 0.6)
            case 4:
                // Drum and bass: the kick ducks and weaves, the bass holds long notes underneath.
                for b in k % 2 == 0 ? [0, 2.5] : [0, 0.5, 2.75] { kick(at + b, false, root, 1.05) }
                clap(at + 1, 1.1); clap(at + 3, 1.1)
                for (b, g) in [(1.75, 0.28), (2.25, 0.34), (3.75, 0.3)] as [(Double, Float)] { clap(at + b, g) }
                monster(at, 3.8, root, roots[(k + 1) % 16], mouth: k % 4 == 3 ? 4 : 0.5, 0.75)
                for j in 0..<16 { hat(at + Double(j) * 0.25, j % 4 == 2 ? 0.36 : 0.18, j % 2 == 0 ? -0.4 : 0.4) }; eighths = false
            default:
                for b in 0..<4 { kick(at + Double(b), true, root); hat(at + Double(b) + 0.5, 0.5, 0.1, 26) }
                monster(at + 0.5, 1.4, root, root, mouth: 2, 0.7); monster(at + 2.5, 1.4, root, roots[(k + 9) % 16], mouth: 3, 0.7)
                clap(at + 1, 1.0); clap(at + 3, 1.0)
            }
            if eighths {
                for j in 0..<8 { hat(at + Double(j) * 0.5, j % 2 == 0 ? 0.42 : 0.3, j % 2 == 0 ? -0.35 : 0.35) }
                for b in k % 2 == 1 ? [3.125, 3.25, 3.375, 3.625, 3.75, 3.875] : [1.6667, 1.8333] { hat(at + b, 0.3, b.truncatingRemainder(dividingBy: 0.5) == 0.25 ? 0.6 : -0.6) }
            }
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
        /// 猛的, going down. The voice starts at its own pitch and sinks for as long as it's given, and a bass drops through the floor with it.
        func sink(_ n: Int, _ beat: Double, _ beats: Double, _ g: Float) {
            guard n < voices.count, voices[n].count > 1_000 else { return }
            let v = voices[n], top = max(0.01, v.map(abs).max() ?? 1), hold = beats * spb, start = Int(beat * spb * sampleRate)
            func lasts(_ c: Double) -> Double { var p = 0.0, n = 0.0; while p < Double(v.count), n < 400_000 { let a = p / Double(v.count); p += 0.9 * pow(0.5, a * a * c) * 32; n += 32 }; return n / sampleRate }
            var depth = 0.6; while depth < 3.4, lasts(depth) < hold * 0.94 { depth += 0.05 }
            for (from, pan, share) in [(0.90, 0.0, 1.0), (0.88, -0.6, 0.45), (0.92, 0.6, 0.45)] as [(Double, Float, Float)] {
                var p = 0.0
                for i in 0..<Int(hold * sampleRate) where start + i < total {
                    let k = Int(p); guard k + 1 < v.count else { break }
                    let along = p / Double(v.count), x = tanh((v[k] + (v[k + 1] - v[k]) * Float(p - Double(k))) / top * 2.6) * g * share * Float(min(1, (1 - along) * 12))
                    voxL[start + i] += x * (1 - max(0, pan)); voxR[start + i] += x * (1 + min(0, pan))
                    p += from * pow(0.5, along * along * depth)          // holds the first syllable, then goes
                }
            }
            var turn = 0.0
            add(&voxL, &voxR, beat, hold, 0.95 * g, 0.95 * g) { t in
                turn += (36 + 104 * pow(1 - t / hold, 2.2)) / sampleRate
                let s = sin(2 * .pi * turn)
                return Float((tanh(2.8 * s) + 0.25 * sin(4 * .pi * turn)) * edge(t, hold, 60, 14)) * 0.8
            }
        }
        func echo(_ n: Int, _ beat: Double, _ g: Float, _ speed: Double) { for k in 0..<4 { speak(n, beat + Double(k) * 0.75, g * pow(0.5, Float(k)), speed, pan: k == 0 ? 0 : k % 2 == 0 ? 0.8 : -0.8) } }

        if given.count == shouts.count { let mark = Moxing.tag(); for i in 0..<min(total, mark.l.count) { voxL[i] += mark.l[i] * 0.9; voxR[i] += mark.r[i] * 0.9 } }
        // The tag melts. Its last word is chopped into the build, further away each time, and what's left of the vowel sings the chords.
        if voices.count > tag + 1, !voices[tag + 1].isEmpty {
            let chop = voices[tag + 1]
            for k in 0..<11 {
                let far = Float(k) / 12, start = Int((18.25 + Double(k)) * spb * sampleRate), dark = 0.30 * pow(0.09, far), n = Int(0.42 * spb * sampleRate); var low: Float = 0, thin: Float = 0
                let side: Float = k % 2 == 0 ? -0.6 : 0.6
                for i in 0..<min(n, chop.count) {
                    low += (chop[i] - low) * dark; thin += (low - thin) * 0.03
                    let v = (low - thin) * 0.30 * (1 - 0.45 * far) * min(1, Float(i) / 1_200) * min(1, Float(n - i) / 3_000)
                    softL[start + i] += v * (1 - max(0, side)); softR[start + i] += v * (1 + min(0, side))
                }
            }
            for (from, length, notes) in [(17.6, 2.4, [-12.0, -7, -3]), (20, 4, [-12, -8, -5]), (24, 5, [-10, -5, -1])] {
                for (n, semis) in notes.enumerated() {
                    let x = Moxing.sung(hz(semis), length * spb + 0.12), start = Int(from * spb * sampleRate), side = Float(n - 1) * 0.5
                    for (i, v) in x.enumerated() where start + i < total {
                        let beat = from + Double(i) / sampleRate / spb, grow = Float(0.07 + 0.17 * min(1, max(0, (beat - 17.6) / 9)))
                        let g = grow * Float(min(1, Double(i) / 5_000) * min(1, Double(x.count - i) / 5_760))
                        softL[start + i] += v * g * (1 - max(0, side)); softR[start + i] += v * g * (1 + min(0, side))
                    }
                }
            }
        }
        speak(tag + 2, 19.5, 0.6, 0.87)            // the tag takes a while, so she skips her first 叮当铃铛
        sink(5, 29.0, 2.0, 1)                                                   // into the hole: 猛的!
        stutter(5, 39, 4, 0.25, 0.5); echo(6, 47, 0.5, 0.8)
        speak(8, 55, 0.7, 1, dirt: 1.2); gang(6, 9, 62.05, 0.95, 0.9)                     // band stops: 走你!
        gang(9, 9, 66, 0.4); stutter(5, 78, 4, 0.25, 0.5); speak(8, 87, 0.65, 1, dirt: 1.2)
        speak(2, 97, 0.75, 1); speak(3, 110, 0.6)
        // Nobody announces the bass. It just arrives.
        echo(9, 143, 0.45, 0.7); gang(5, 7, 158.05, 0.95, 0.9)
        speak(8, 175, 0.65, 1, dirt: 1.2)
        speak(4, 193, 0.75, 1); stutter(5, 202, 6, 0.25, 0.55); sink(5, 205.0, 2.0, 1)       // 猛猛猛猛猛的
        for b in stride(from: 210.0, to: 236, by: 4) { gang(9, 9, b, 0.45) }
        speak(8, 220, 0.75, 1, dirt: 1.2); speak(11, 228, 0.6, 0.8); gang(16, 9, 238.05, 0.95, 0.95)
        for b in stride(from: 242.0, to: 268, by: 4) { gang(b.truncatingRemainder(dividingBy: 8) == 2 ? 5 : 9, 9, b, 0.55) }
        speak(11, 252, 0.6, 0.7)
        speak(3, 274, 0.55); speak(1, 284, 0.45, 1); speak(15, 300, 1.0, 1, dirt: 1.3, most: 4)                // 疯狂鹿!
        gang(9, 9, 318, 0.45); gang(6, 9, 334.05, 0.95, 0.9); speak(8, 351, 0.65, 1, dirt: 1.2)
        speak(tag, 397, 0.95, 1, dirt: 1.3, most: 3)                       // 劲爆舞曲!
        gang(9, 9, 402, 0.5); speak(16, 415, 0.6, 1); stutter(5, 422, 4, 0.25, 0.6); gang(5, 7, 430.05, 0.95, 0.9)
        speak(15, 434, 0.8, 1, dirt: 1.2, most: 5); speak(11, 447, 0.55, 1.1); speak(8, 455, 0.7, 1, dirt: 1.2); stutter(5, 461, 8, 0.25, 0.65)
        for b in stride(from: 466.0, to: 494, by: 4) { gang(b.truncatingRemainder(dividingBy: 8) == 2 ? 5 : 9, 9, b, 0.5) }
        speak(0, 497, 0.55); speak(11, 508, 0.55, 0.8)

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
            for i in a..<b { let g = max(0, 1 - Float(i - a) / 500); hush[i] = max(0, 1 - Float(i - a) / 9_000); softL[i] *= g; softR[i] *= g; synthL[i] *= g; synthR[i] *= g; bass[i] *= g; sub[i] *= g; chordL[i] *= g; chordR[i] *= g; drumL[i] *= g; drumR[i] *= g }
            let n = Int((h.1 - h.0 > 2.5 ? 0.7 : 0.25) * spb * sampleRate)
            for i in b - n..<b { let g = max(0, 1 - Float(i - (b - n)) / 700); voxL[i] *= g; voxR[i] *= g }
        }
        let delay = Int(0.75 * spb * sampleRate)
        var l = empty, r = empty, slowL: Float = 0, slowR: Float = 0, talk: Float = 0, cutL: Float = 0, cutR: Float = 0
        let tuneful = [Int(drops[0] * spb * sampleRate)..<Int(96 * spb * sampleRate), Int(drops[1] * spb * sampleRate)..<Int(192 * spb * sampleRate)]
        for i in 0..<total {
            let j = i - delay, still = hush[i], eL = j >= 0 ? synthR[j] * still : 0, eR = j >= 0 ? synthL[j] * still : 0
            slowL += (synthL[i] - slowL) * 0.23; slowR += (synthR[i] - slowR) * 0.23
            let airL = tanh((synthL[i] - slowL) * 4) * 0.42, airR = tanh((synthR[i] - slowR) * 4) * 0.42
            var leadL = synthL[i], leadR = synthR[i], roof: Float = 0.60
            cutL += (synthL[i] - cutL) * 0.034; cutR += (synthR[i] - cutR) * 0.034
            let sings = tuneful.contains { $0.contains(i) }
            if sings { leadL -= cutL * 0.8; leadR -= cutR * 0.8; roof = 0.80 }          // nothing below 260 Hz: that's where the bass lives
            let v = max(abs(voxL[i]), abs(voxR[i])); talk += (v - talk) * (v > talk ? 0.01 : 0.0004)
            let room = 1 - 0.45 * min(1, talk * 1.4)       // the music leans back while someone's yelling
            let sL = (leadL + airL + 0.25 * eL) * duck[i] * 0.80, sR = (leadR + airR + 0.25 * eR) * duck[i] * 0.80, low = bass[i] * 0.40 * duck[i]
            // The music gets crushed on its own and kept under a ceiling. Everything above that belongs to the drums and the sub.
            let hit = min(1, abs(sub[i])), deep = sub[i] * (sings ? 0.44 * (0.72 + 0.28 * duck[i]) : 0.80), shy = 1.1 - 0.45 * hit      // while a boom sounds, everything else steps back
            // In the two tuneful drops lead, chords and bass each keep their own lane. Distorting them together is what made mud.
            let mL: Float, mR: Float
            if sings {
                let dip = 0.45 + 0.55 * duck[i]
                mL = tanh((leadL * 0.85 + airL * 1.7 + 0.14 * eL) * 1.15) * roof * dip + chordL[i] * 0.58 * duck[i]
                mR = tanh((leadR * 0.85 + airR * 1.7 + 0.14 * eR) * 1.15) * roof * dip + chordR[i] * 0.58 * duck[i]
            } else { mL = tanh((sL + low) * 1.5) * roof * shy; mR = tanh((sR + low) * 1.5) * roof * shy }
            l[i] = (mL + deep + drumL[i] * (sings ? 0.86 : 0.95)) * room + softL[i] * 0.42 * room + voxL[i] * 0.85
            r[i] = (mR + deep + drumR[i] * (sings ? 0.86 : 0.95)) * room + softR[i] * 0.42 * room + voxR[i] * 0.85
            l[i] = tanh(l[i] * 1.15) * 0.97; r[i] = tanh(r[i] * 1.15) * 0.97
        }
        // The finished mix gets stuck now and then. Always for a few beats, always back on time.
        func stuck(_ beat: Double, _ slices: [Double]) {
            let from = Int(beat * spb * sampleRate), oldL = Array(l[from..<from + Int(spb * sampleRate)]), oldR = Array(r[from..<from + Int(spb * sampleRate)])
            var at = beat
            for s in slices {
                let start = Int(at * spb * sampleRate), n = Int(s * spb * sampleRate)
                for i in 0..<n { let g = min(1, min(Float(i), Float(n - 1 - i)) / 120); l[start + i] = oldL[i] * g; r[start + i] = oldR[i] * g }
                at += s
            }
        }
        let faster = [0.5, 0.5, 0.25, 0.25, 0.125, 0.125, 0.125, 0.125], triplets = [Double](repeating: 1.0 / 3, count: 6)
        stuck(94, faster); stuck(142, triplets); stuck(190, faster); stuck(270, faster); stuck(350, triplets); stuck(366, faster); stuck(446, triplets); stuck(494, faster)
        // Four to the floor goes before the wall of bass. Each part ends in a hole of silence, so they can be swapped whole.
        func swapped(_ x: [Float]) -> [Float] {
            let at = [0, 32, 52, 76].map { Int(Double($0) * 4 * spb * sampleRate) }
            return Array(x[at[0]..<at[1]] + x[at[2]..<at[3]] + x[at[1]..<at[2]] + x[at[3]...])
        }
        l = swapped(l); r = swapped(r)
        return Sound(name: "叮当铃铛", left: l, right: r, beat: Beat(bpm: 80, offset: 0),
                     padNames: ["叮当", "猛的", "锅炸了", "裤衩飞了"], cues: [0, 8, 32, 56].map { $0 * 4 * spb }, loud: true)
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
