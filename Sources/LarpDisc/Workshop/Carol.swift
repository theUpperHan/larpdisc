import Foundation

/// Carol of the Bells, for mixing with something heavier. The four notes and the falling bass are Mykola Leontovych's (1916),
/// everything on top is ours. A minor at 130, every beat split in three, so the four notes take two beats and never stop.
/// The first 32 bars have no drums at all: that's where the other record goes.
enum Carol {
    static let bpm = 130.0, bars = 80, drops = [32, 60]
    /// C B C A: semitones from A, and thirds of a beat.
    static let motif: [(semis: Double, at: Double, length: Double)] = [(3, 0, 2), (2, 2, 1), (3, 3, 1), (0, 4, 2)]
    static let falling: [Double] = [0, -2, -4, -5]          // A G F E, one per round
    static func hz(_ semis: Double) -> Double { 440 * pow(2, semis / 12) }

    static func record() -> Sound {
        let spb = 60 / bpm, total = Int((Double(bars) * 4 * spb * sampleRate).rounded()), empty = [Float](repeating: 0, count: total)
        var bellL = empty, bellR = empty, padL = empty, padR = empty, leadL = empty, leadR = empty, drumL = empty, drumR = empty, low = empty, duck = [Float](repeating: 1, count: total), none = empty
        var seed: UInt32 = 1916
        func noise() -> Float { seed = seed &* 1_664_525 &+ 1_013_904_223; return Float(seed >> 8) / Float(1 << 23) - 1 }
        func saw(_ p: Double) -> Double { 2 * (p - p.rounded(.down)) - 1 }
        func edge(_ t: Double, _ hold: Double, _ attack: Double, _ release: Double) -> Double { min(1, t * attack) * min(1, max(0, (hold - t) * release)) }
        func add(_ a: inout [Float], _ b: inout [Float], _ beat: Double, _ seconds: Double, _ gl: Double, _ gr: Double, _ f: (Double) -> Double) {
            let start = Int(beat * spb * sampleRate)
            for i in 0..<Int(seconds * sampleRate) where start + i < total { let x = f(Double(i) / sampleRate); a[start + i] += Float(x * gl); b[start + i] += Float(x * gr) }
        }

        /// Struck metal. Lots of partials, the high ones gone first.
        func bell(_ beat: Double, _ semis: Double, _ g: Double, _ pan: Double = 0, long: Double = 1) {
            let w = 2 * .pi * hz(semis)
            add(&bellL, &bellR, beat, 1.1 * long, g * (1 - max(0, pan)), g * (1 + min(0, pan))) { t in
                let body: Double = 0.7 * sin(w * t) * exp(-t * 5 / long) + 0.35 * sin(w * 2.004 * t) * exp(-t * 8 / long)
                let top: Double = 0.34 * sin(w * 3.01 * t) * exp(-t * 11 / long) + 0.24 * sin(w * 4.17 * t) * exp(-t * 14 / long) + 0.2 * sin(w * 5.43 * t) * exp(-t * 18 / long)
                return (body + top + 0.12 * sin(w * 8.9 * t) * exp(-t * 40)) * min(1, t * 1_500)
            }
        }
        /// A big church bell, with the minor third that real ones have.
        func toll(_ beat: Double, _ semis: Double, _ g: Double) {
            let w = 2 * .pi * hz(semis)
            add(&bellL, &bellR, beat, 2.6, g, g) { t in
                let a: Double = 0.5 * sin(w * 0.5 * t) * exp(-t * 1.1) + 0.7 * sin(w * t) * exp(-t * 1.8), b: Double = 0.4 * sin(w * 1.19 * t) * exp(-t * 2.4) + 0.3 * sin(w * 1.5 * t) * exp(-t * 3)
                return (a + b + 0.35 * sin(w * 2 * t) * exp(-t * 3.5) + 0.2 * sin(w * 2.6 * t) * exp(-t * 6)) * min(1, t * 900)
            }
        }
        /// Low strings, a few players who don't quite agree.
        func strings(_ beat: Double, _ semis: Double, _ beats: Double, _ g: Double, open: Double) {
            let f = hz(semis), hold = beats * spb + 0.08
            for (n, off) in [0.994, 1.003, 1.009].enumerated() {
                var a = 0.0, b = 0.0; let side = Double(n - 1) * 0.6
                add(&padL, &padR, beat, hold, g * (1 - max(0, side)), g * (1 + min(0, side))) { t in
                    a += (saw(f * off * t + Double(n) * 0.31) - a) * open; b += (a - b) * open; return b * edge(t, hold, 7, 9)
                }
            }
        }
        /// The lead in the drops: saws, a fifth, and dirt. Kept a good way apart, because saws that nearly agree whistle.
        func lead(_ beat: Double, _ semis: Double, _ thirds: Double, _ g: Double) {
            let f = hz(semis), hold = thirds * spb / 3 * 0.92
            func side(_ d: [Double]) -> (Double) -> Double {
                var lp = 0.0
                return { t in
                    var x = 0.8 * saw(f * 0.5 * t); for k in d { x += 0.7 * saw(f * k * t + k * 5) }; x += 0.4 * saw(f * 1.498 * t)
                    lp += (x - lp) * (0.25 + 0.5 * exp(-t * 14)); return tanh(lp * 1.6) * edge(t, hold, 400, 90)
                }
            }
            add(&leadL, &none, beat, hold, g, 0, side([1, 1.012, 0.988])); add(&leadR, &none, beat, hold, g, 0, side([1.002, 0.99, 1.015]))
        }
        func kick(_ beat: Double, _ g: Double) {
            var turn = 0.0
            add(&drumL, &drumR, beat, 0.3, g, g) { t in turn += (52 + 170 * exp(-t * 42)) / sampleRate; return tanh(2.2 * sin(2 * .pi * turn)) * exp(-t * 11) + Double(noise()) * 0.5 * exp(-t * 500) }
            let start = Int(beat * spb * sampleRate), n = Int(0.14 * sampleRate)
            for i in 0..<n where start + i < total { duck[start + i] = min(duck[start + i], 0.2 + 0.8 * Float(i) / Float(n)) }
        }
        func stomp(_ beat: Double, _ g: Double) {      // a room full of boots, and hands
            for ear in 0...1 {
                var last = 0.0, lp = 0.0
                let f: (Double) -> Double = { t in
                    let n = Double(noise()), hp = n - last * 0.7; last = n; lp += (n - lp) * 0.09
                    let hands: Double = exp(-abs(t - 0.012) * 260) * 0.7 + exp(-abs(t - 0.026) * 260) * 0.5 + exp(-t * 17)
                    return tanh((hp * 0.55 * hands + lp * 2.2 * exp(-t * 15) + 0.6 * sin(2 * .pi * 172 * t) * exp(-t * 24)) * 1.5)
                }
                if ear == 0 { add(&drumL, &none, beat, 0.32, g, 0, f) } else { add(&drumR, &none, beat, 0.32, g, 0, f) }
            }
        }
        func sleigh(_ beat: Double, _ g: Double, _ pan: Double = 0.3) {
            var last = 0.0
            add(&drumL, &drumR, beat, 0.12, g * (1 - max(0, pan)), g * (1 + min(0, pan))) { t in
                let n = Double(noise()), hp = n - last; last = n; let w = 2 * .pi * t
                return (hp * 0.5 + 0.2 * (sin(w * 5_930) + sin(w * 7_350) + sin(w * 8_610))) * exp(-t * 32)
            }
        }
        /// The bass slides into every note.
        func bass(_ beat: Double, _ semis: Double, _ from: Double, _ beats: Double, _ g: Double) {
            let f = hz(semis - 36), was = hz(from - 36), hold = beats * spb * 0.95; var turn = 0.0
            add(&low, &none, beat, hold, g, 0) { t in
                turn += (f + (was - f) * exp(-t * 30)) / sampleRate; let s = sin(2 * .pi * turn)
                return (tanh(2.6 * s) + 0.35 * tanh(4 * sin(4 * .pi * turn)) + 0.18 * sin(6 * .pi * turn)) * edge(t, hold, 300, 35) * (0.65 + 0.35 * exp(-t * 4))
            }
        }

        // Everything goes quiet for two beats before a drop.
        let holes = drops.map { (Double($0) * 4 - 2, Double($0) * 4) }
        func silent(_ beat: Double) -> Bool { holes.contains { beat >= $0.0 - 0.01 && beat < $0.1 - 0.01 } }
        for round in 0..<(bars * 2) {
            let at = Double(round) * 2, bar = round / 2, root = falling[round % 4], last = falling[(round + 3) % 4]
            guard !silent(at) else { bell(at, 12, 0.5, long: 1.6); continue }      // one ding in the dark
            let drop = (32..<48).contains(bar) || (60..<76).contains(bar), second = bar >= 60, end = bar >= 76
            for n in motif {
                let b = at + n.at / 3
                bell(b, n.semis, drop ? 0.26 : 0.44, 0)
                if bar >= 8 && !(48..<52).contains(bar) && !end { bell(b, [3: 7.0, 2: 5, 0: 3][n.semis]! + 12, drop ? 0.10 : 0.15, n.at < 3 ? -0.6 : 0.6) }      // E D E C, up high
                if drop { lead(b, n.semis - 12, n.length, 0.40); if second { lead(b, n.semis, n.length, 0.22) } }
            }
            if bar >= 4 && !(48..<50).contains(bar) {
                let rise = bar < 32 ? Double(bar - 4) / 28 : (50..<60).contains(bar) ? Double(bar - 50) / 10 : 0.4
                strings(at, root - 12, 2, drop ? 0.10 : 0.16, open: 0.05 + 0.10 * rise); if bar >= 12 { strings(at, root - 24, 2, drop ? 0 : 0.17, open: 0.05 + 0.08 * rise) }
                if bar >= 16 && !end { strings(at, [0.0: 3, -2: 2, -4: 0, -5: -1][root]!, 2, drop ? 0.07 : 0.10, open: 0.06 + 0.10 * rise) }      // Am, G, F, E
            }
            if bar >= 16 && bar < 32 || second && !end { toll(at, root - 12, bar < 32 ? 0.30 : 0.16) }
            // Our own line over the top: a slow climb, answered by a fall.
            if (24..<31).contains(bar) || second && bar >= 68 && !end {
                let line: [Double] = [[12, 14], [15, 14], [12, 10], [11, 8]][round % 4]
                for (k, s) in line.enumerated() { bell(at + Double(k), s, 0.24, k == 0 ? -0.3 : 0.3, long: 1.5); if second { lead(at + Double(k), s, 2.4, 0.13) } }
            }
            if (8..<32).contains(bar) || drop { for k in 0..<2 { sleigh(at + Double(k), drop ? 0.24 : 0.13); if drop { sleigh(at + Double(k) + 2.0 / 3, 0.13, -0.3) } } }
            if drop {
                kick(at, 0.95); kick(at + 2.0 / 3, 0.7); stomp(at + 1, 0.62)
                if second { kick(at + 5.0 / 3, 0.75) }
                if bar % 4 == 3 && round % 2 == 1 { for k in 0..<3 { stomp(at + 1 + Double(k) / 3, 0.35 + 0.12 * Double(k)) } }
                if second { for k in [0.0, 2, 3, 5] { bass(at + k / 3, root + (k == 5 ? 12 : 0), k == 0 ? last : root, k == 0 || k == 3 ? 0.62 : 0.3, 0.62) } } else { bass(at, root, last, 1.62, 0.62); bass(at + 5.0 / 3, root + 12, root, 0.3, 0.5) }
            }
            if end && round == bars * 2 - 2 { toll(at, -12, 0.4) }
        }
        for d in drops {
            let from = Double(d) * 4 - (d == 32 ? 32 : 16), end = Double(d) * 4 - 2, seconds = (end - from) * spb; var lp = 0.0, slow = 0.0
            add(&padL, &padR, from, seconds, 0.16, 0.16) { t in let k = t / seconds; lp += (Double(noise()) - lp) * (0.04 + 0.6 * k * k); slow += (lp - slow) * 0.05; return (lp - slow) * k * k }
            var b = end - 8
            while b < end - 0.01 { let near = 1 - (end - b) / 8; stomp(b, 0.12 + 0.30 * near); b += near < 0.5 ? 1 : near < 0.75 ? 1.0 / 3 : 1.0 / 6 }      // boots, closer and closer
            for ear in 0...1 {
                var a = 0.0; let f: (Double) -> Double = { t in let n = Double(noise()), hp = n - a; a = n; return hp * exp(-t * 2.4) }
                if ear == 0 { add(&drumL, &none, Double(d) * 4, 1.6, 0.30, 0, f) } else { add(&drumR, &none, Double(d) * 4, 1.6, 0.30, 0, f) }
            }
        }

        // The mix: strings, lead and bass step back for every kick, and the bells sit in a small hall.
        let taps: [(Int, Float, Bool)] = [(3_371, 0.20, true), (5_273, 0.17, false), (8_111, 0.13, true), (11_903, 0.10, false), (17_477, 0.07, true), (25_601, 0.045, false)]
        var l = empty, r = empty
        let shut = holes.map { (Int($0.0 * spb * sampleRate), Int($0.1 * spb * sampleRate)) }
        for i in 0..<total {
            var hallL: Float = 0, hallR: Float = 0
            for (d, g, left) in taps where i >= d { hallL += g * (left ? bellL[i - d] : bellR[i - d]); hallR += g * (left ? bellR[i - d] : bellL[i - d]) }
            var room: Float = 1; for h in shut where i >= h.0 && i < h.1 { room = max(0, 1 - Float(i - h.0) / 700) }
            let gate: Float = shut.contains { i >= $0.1 - 9_000 && i < $0.1 } ? 0 : 1
            let mL = tanh((leadL[i] * duck[i] + low[i] * (0.35 + 0.65 * duck[i])) * 1.1) * 0.75, mR = tanh((leadR[i] * duck[i] + low[i] * (0.35 + 0.65 * duck[i])) * 1.1) * 0.75
            let dry = (bellL[i] + hallL) * 0.80, wet = (bellR[i] + hallR) * 0.80
            l[i] = tanh((mL * room + padL[i] * duck[i] * room + drumL[i] * 0.72 * room + dry * gate) * 1.15) * 0.96
            r[i] = tanh((mR * room + padR[i] * duck[i] * room + drumR[i] * 0.72 * room + wet * gate) * 1.15) * 0.96
        }
        for i in 0..<9_600 { l[total - 1 - i] *= Float(i) / 9_600; r[total - 1 - i] *= Float(i) / 9_600 }
        return Sound(name: "CAROL OF THE BELLS", left: l, right: r, beat: Beat(bpm: bpm, offset: 0), padNames: ["BELLS", "DROP", "ALONE", "BIGGER"], cues: [0, 32, 48, 60].map { $0 * 4 * spb }, loud: true)
    }
}
