import Foundation

/// Laughs you can't get out of your head. The recordings are not in the repo. Without them everything here comes back empty.
enum Moxing {
    private static func file(_ name: String) -> [Float] {
        let url = Workshop.folder.appendingPathComponent("workshop/\(name).flac")
        if let s = try? Sounds.load(url, search: false) { return s.left }
        return []
    }
    static let box = file("laugh-box"), small = file("laugh-box-small"), clown = file("laugh-clown"), old = file("laugh-1897")

    static var recorded: Bool { !box.isEmpty && !file("tag").isEmpty }

    private static func play(_ x: [Float], speed: Double) -> [Float] {
        guard x.count > 2 else { return [] }
        return (0..<Int(Double(x.count - 2) / speed)).map { i in
            let p = Double(i) * speed, k = Int(p); return x[k] + (x[k + 1] - x[k]) * Float(p - Double(k))
        }
    }

    /// Each round the box laughs a little faster and higher. It does not stop.
    static func bag() -> Sound? {
        guard !box.isEmpty else { return nil }
        return Sound(name: "笑袋", left: [1.0, 1.22, 1.5].flatMap { play(box, speed: $0) } + play(small, speed: 1.75))
    }

    /// A clown's "ha", cut out and tuned, laughing Jingle Bells.
    static func carol(notes: Int = 11) -> Sound? {
        guard clown.count > Int(1.6 * sampleRate) else { return nil }
        // Pull the cleanest single laughs out of the recording and find out what note each one is.
        let span = Int(0.105 * sampleRate), window = 2_400
        func pitch(_ from: Int) -> (hz: Double, sure: Float) {
            let x = Array(clown[from..<from + window * 2]); var best: (Int, Float) = (100, -1)
            let power = x[0..<window].reduce(0) { $0 + $1 * $1 } + 1e-9
            for lag in 60...320 {
                var dot: Float = 0, other: Float = 1e-9
                for i in stride(from: 0, to: window, by: 2) { dot += x[i] * x[i + lag]; other += x[i + lag] * x[i + lag] }
                let r = 2 * dot / (power * other).squareRoot(); if r > best.1 + 0.02 { best = (lag, r) }
            }
            return (sampleRate / Double(best.0), best.1)
        }
        var has: [(from: Int, hz: Double, score: Float)] = []
        for from in stride(from: 0, to: min(clown.count - window * 2 - span, Int(1.6 * sampleRate)), by: 480) {
            let p = pitch(from), loud = (clown[from..<from + span].reduce(0) { $0 + $1 * $1 } / Float(span)).squareRoot()
            if (380...720).contains(p.hz) { has.append((from, p.hz, p.sure * loud)) }
        }
        has.sort { $0.score > $1.score }
        var picks: [(from: Int, hz: Double, score: Float)] = []
        for h in has where picks.count < 3 && !picks.contains(where: { abs($0.from - h.from) < span }) { picks.append(h) }
        guard !picks.isEmpty else { return nil }
        let eighth = 60.0 / 160 / 2 * 1.05
        var out: [Float] = []
        for (n, note) in Jingle.melody.prefix(notes).enumerated() {
            let ha = picks[n % picks.count], target = Jingle.hz(Double(Jingle.semitones(note.step))), speed = target / ha.hz
            let slot = Int(note.length * eighth * sampleRate)
            // Long notes laugh twice, three times, as long as it takes.
            var piece = [Float](repeating: 0, count: slot); let one = Int(min(0.17, eighth * 0.95) * sampleRate)
            for start in stride(from: 0, to: slot - one / 2, by: Int(eighth * sampleRate)) {
                for i in 0..<min(one, slot - start) {
                    let p = Double(ha.from) + Double(i) * speed, k = Int(p); guard k + 1 < clown.count else { break }
                    let t = Float(i) / Float(one), edge = min(1, t * 14) * min(1, (1 - t) * 5)
                    piece[start + i] += (clown[k] + (clown[k + 1] - clown[k]) * Float(p - Double(k))) * edge
                }
            }
            let top = piece.map(abs).max() ?? 1
            out += piece.map { tanh($0 / max(0.01, top) * 1.8) }
        }
        return Sound(name: "哈哈哈哈", left: out)
    }
    static func clownRun() -> Sound? { clown.isEmpty ? nil : Sound(name: "小丑", left: Array(play(clown, speed: 1.12).prefix(Int(2.4 * sampleRate)))) }
    static func ancestor() -> Sound? { old.isEmpty ? nil : Sound(name: "1897", left: old) }

    // MARK: 崔少黄少为你尽情演绎，圣诞DJ，劲爆舞曲

    /// When things are said in `tag.flac`, in seconds.
    private static let hot = 3.76, dance = 4.14, vowel = (0.06, 0.27)

    /// The producer tag, in the makers' own voices: 崔少—— is one of them, 黄少—— the other, then one announces
    /// and both shout the end. In beats at 160.
    /// It's one long climb, and only one thing joins at a time: a plain voice, then its echo, then a robot choir under
    /// 为你尽情演绎, then 圣诞 D-D-D-D-D-D-D-DJ rolling faster, higher and wider, and everything at once for 劲爆舞曲 on beat 16.
    /// `tail` is how long the last vowel rings as a chord; the song plays its own.
    static func tag(tail: Double = 0) -> (l: [Float], r: [Float]) {
        let said = announced(); guard !said.isEmpty else { return ([], []) }
        let beat = 4 * sixteenth, count = Int((18.2 * beat + max(2.4, tail + 0.2)) * sampleRate), none = [Float](repeating: 0, count: count)
        var l = none, r = none, sent = none, robot = none
        let under = heavy(said, pitch: 1, only: true)
        /// Where a dial stands at a beat. It glides between the points, so nothing jumps.
        func dial(_ t: Double, _ points: [(Double, Double)]) -> Float {
            guard let next = points.firstIndex(where: { $0.0 > t }) else { return Float(points.last!.1) }
            guard next > 0 else { return Float(points[0].1) }
            let p = points[next - 1], q = points[next], k = (t - p.0) / (q.0 - p.0); return Float(p.1 + (q.1 - p.1) * k * k * (3 - 2 * k))
        }
        /// A stretch of the tag, played at a beat. Every effect is a dial. They climb together, and lean back for 劲爆舞曲 so the words land.
        func say(_ from: Double, _ to: Double, _ start: Double, of name: [Float]? = nil, bend: (Double, Double) = (1, 1), most: Double = 9, gain: Float = 1, pan: Float = 0) {
            var one = none; drop(name ?? said, from, to - from, into: &one, at: start * beat, bend: bend, most: most)
            let first = Int(start * beat * sampleRate), last = min(count, first + Int(min(most, (to - from) / min(bend.0, bend.1)) * sampleRate) + 1_800)
            for i in first..<last {
                let b = Double(i) / sampleRate / beat - 4, wide = dial(b, [(3, 0), (7, 0.12), (10.6, 0.26), (12, 0.20)]) * gain, sway = Int(190 * sin(2 * .pi * 0.8 * b * beat)), deep = Int(from * sampleRate) + i - first
                let mid = (tanh(one[i] * 1.6) * dial(b, [(0, 0.80), (8, 0.92), (11.9, 1.3)]) + (most > 1 && name == nil && bend.0 == 1 && deep < under.count && one[i] != 0 ? under[deep] : 0) * dial(b, [(3, 0), (12, 0.10)])) * gain
                func beside(_ d: Int) -> Float { i >= first + d ? one[i - d] : 0 }
                l[i] += mid * (1 - max(0, pan)) + beside(670 + sway) * wide; r[i] += mid * (1 + min(0, pan)) + beside(1_050 - sway) * wide
                sent[i] += one[i] * gain * (most > 1 ? 1 : 0.25) * dial(b, [(-3, 0), (0, 0.3), (3, 0.4), (8, 0.4), (12.8, 1)]); robot[i] += one[i] * gain * dial(b, [(3, 0), (6, 0.6), (10.5, 0.9), (11.9, 0.12), (13.2, 0.12), (13.8, 0.8)])
            }
        }
        let cui = called("tag-cui", vowel: (0.30, 0.62), speed: 1.05, for: 3.3 * beat), huang = called("tag-huang", vowel: (0.21, 0.35), speed: 0.95, for: 3.4 * beat)
        say(0, Double(cui.count) / sampleRate, 0, of: cui, gain: 0.68); say(0, Double(huang.count) / sampleRate, 4, of: huang, gain: 0.72)
        say(1.37, 3.145, 7.5)
        for (k, at) in [12.25, 12.75, 13.125, 13.375, 13.625, 13.875, 14.125, 14.375].enumerated() {      // 滴滴滴滴滴滴滴滴
            let up = 0.94 + 0.05 * Double(k), side = Float(k) / 7 * 0.7
            say(3.15, 3.27, at, bend: (up, up), most: (k < 2 ? 0.34 : 0.245) * beat, gain: 0.7 + 0.045 * Float(k), pan: k % 2 == 0 ? -side : side)
        }
        say(3.15, 3.64, 14.625, bend: (1.05, 0.95))
        say(hot - 0.03, 4.56, 16 - 0.03 / beat)

        // The robot: the voice opens and shuts eighteen filters on a chord, one step up the chord per pair of words.
        let steps: [(Double, [Double])] = [(0, [195.998, 246.942, 293.665]), (10, [246.942, 293.665, 391.995]), (13.1, [293.665, 391.995, 493.883]), (14.1, [391.995, 493.883, 587.33]), (15.9, [195.998, 293.665, 391.995])]
        var seed: UInt32 = 25, choir = none, chord = none
        for i in 0..<count {
            let at = Double(i) / sampleRate, notes = steps.last { $0.0 <= at / beat }!.1; var x = 0.0
            for hz in notes { for off in [0.996, 1.005] { let p = hz * off * at; x += 2 * (p - p.rounded(.down)) - 1 } }
            seed = seed &* 1_664_525 &+ 1_013_904_223; chord[i] = Float(x) * 0.2 + (Float(seed >> 8) / Float(1 << 23) - 1) * 0.25
        }
        for k in 0..<18 {
            let f = 150 * pow(7_000 / 150, Double(k) / 17), w = Float(2 * sin(.pi * f / sampleRate)); var a: Float = 0, b: Float = 0, c: Float = 0, d: Float = 0, open: Float = 0
            for i in 0..<count {
                a += w * b; b += w * (robot[i] - a - 0.22 * b); c += w * d; d += w * (chord[i] - c - 0.22 * d)
                let e = abs(b); open += (e - open) * (e > open ? 0.02 : 0.002); choir[i] += d * open * Float(1 + 0.12 * Double(k))
            }
        }
        let most = max(0.01, choir.map(abs).max() ?? 1), wide = Int(0.011 * sampleRate)
        for i in 0..<count { let v = tanh(choir[i] / most * 2) * 0.5; l[i] += v; if i + wide < count { r[i + wide] += v } }

        // 劲, backwards, getting louder until it's the real one. And a boom under it.
        let first = Array(said[Int(hot * sampleRate)..<Int((hot + 0.36) * sampleRate)].reversed()), edge = Int(16 * beat * sampleRate) - first.count - Int(0.03 * sampleRate)
        for (i, v) in first.enumerated() { let t = Float(i) / Float(first.count); l[edge + i] += v * t * t * 0.4; r[edge + i] += v * t * t * 0.4 }
        var turn = 0.0, last: Float = 0; let hit = Int(16 * beat * sampleRate)
        for i in 0..<Int(0.9 * sampleRate) where hit + i < count {
            let t = Double(i) / sampleRate; turn += (49 + 110 * exp(-t * 28)) / sampleRate
            seed = seed &* 1_664_525 &+ 1_013_904_223; let n = Float(seed >> 8) / Float(1 << 23) - 1, hiss = (n - last) * 0.10 * Float(exp(-t * 7)); last = n
            let boom = Float(tanh(1.8 * sin(2 * .pi * turn)) * exp(-t * 4) * min(1, t * 400)) * 0.35
            l[hit + i] += boom + hiss; r[hit + i] += boom - hiss
        }

        // While somebody's talking the echo steps aside. It fills the gaps, swings from side to side, and takes over at the end.
        var talk: Float = 0; let shy = zip(l, r).map { p, q -> Float in let v = max(abs(p), abs(q)); talk += (v - talk) * (v > talk ? 0.02 : 0.00025); return 1 - 0.8 * min(1, talk * 2) }
        let gap = Int(3 * sixteenth * sampleRate)
        for k in 1...6 {
            var low: Float = 0, body: Float = 0; let dark = 0.42 * pow(0.72, Float(k)), g = 0.8 * pow(0.68, Float(k - 1)), near: Float = 1, far: Float = 0.25
            for i in 0..<count - gap * k { low += (sent[i] - low) * dark; body += (low - body) * 0.02; let v = (low - body) * g * shy[i + gap * k]; l[i + gap * k] += v * (k % 2 == 0 ? near : far); r[i + gap * k] += v * (k % 2 == 0 ? far : near) }
        }
        if tail > 0 {
            for (n, hz) in [195.998, 246.942, 293.665].enumerated() {
                let one = sung(hz, tail), at = Int(17.8 * beat * sampleRate), side = Float(n - 1) * 0.5
                for (i, v) in one.enumerated() where at + i < count { let t = Double(i) / Double(one.count), x = v * Float(0.30 - 0.04 * Double(n)) * Float(min(1, t * 5) * min(1, (1 - t) * 2)); l[at + i] += x * (1 - max(0, side)); r[at + i] += x * (1 + min(0, side)) }
            }
        }
        for i in 0..<count { let g = min(1, Float(count - i) / 12_000); l[i] *= g; r[i] *= g }
        let both = louder(l + r, to: -10.5); return (Array(both.prefix(count)), Array(both.suffix(count)))
    }
    /// Just 劲爆舞曲, both of them, lower.
    static func tagShout(pitch: Double = 0.94) -> [Float] {
        let said = announced(); guard !said.isEmpty else { return [] }
        return louder(heavy(Array(said.dropFirst(Int((hot - 0.03) * sampleRate))), pitch: pitch), to: -10)
    }
    /// 舞曲 on its own, for chopping.
    static func tagChop() -> [Float] {
        let said = announced(); guard !said.isEmpty else { return [] }
        return heavy(Array(said[Int(dance * sampleRate)..<Int(4.52 * sampleRate)]), pitch: 1)
    }

    /// A name with its last vowel held: 崔少——. `speed` tunes it to a note of the song (a D and an E).
    private static func called(_ name: String, vowel: (Double, Double), speed: Double, for time: Double) -> [Float] {
        let x = play(file(name), speed: speed), a = vowel.0 / speed, b = vowel.1 / speed; guard x.count > Int(b * sampleRate) else { return [] }
        var held = whoop(x, a, b - a, for: time - a, up: 1); let end = Int(0.16 * sampleRate)
        for i in 0..<min(end, held.count) { held[held.count - 1 - i] *= Float(i) / Float(end) }
        return Array(x.prefix(Int(a * sampleRate))) + held
    }
    private static func announced() -> [Float] {
        var x = calm(file("tag")); guard x.count > Int(4.55 * sampleRate) else { return [] }
        let shout = calm(file("tag-shout")), at = Int((hot - 0.04) * sampleRate)      // both take the four syllables at the same pace
        for (i, v) in shout.enumerated() where at + i < x.count { x[at + i] = x[at + i] * 0.9 + v * 0.7 }
        return x
    }
    /// When the top is louder than the voice under it, turn the top down.
    private static func calm(_ x: [Float]) -> [Float] {
        var a: Float = 0, b: Float = 0, top: Float = 0, body: Float = 0
        return x.map { v in
            a += (v - a) * 0.22; b += (a - b) * 0.22; let hiss = v - b
            top += (abs(hiss) - top) * (abs(hiss) > top ? 0.05 : 0.002); body += (abs(b) - body) * 0.002
            return b + hiss * min(1, (body * 0.9 + 0.004) / max(0.004, top))
        }
    }
    /// The voice with a quieter one an octave below. That one is twice as long, so it's cut into pieces that keep step.
    private static func heavy(_ x: [Float], pitch: Double, only: Bool = false) -> [Float] {
        let voice = play(x, speed: pitch), deep = play(x, speed: pitch * 0.5), grain = 2_880
        var out = voice.map { only ? 0 : tanh($0 * 1.4) }
        for g in 0..<(voice.count / (grain / 2)) {
            for i in 0..<grain {
                let from = g * grain + i, to = g * grain / 2 + i; guard from < deep.count, to < out.count else { break }
                out[to] += tanh(deep[from] * 2) * (only ? 1 : 0.16) * Float(0.5 - 0.5 * cos(2 * .pi * Double(i) / Double(grain)))
            }
        }
        return out
    }

    /// The vowel of 曲, sung on any note for as long as you like. Single breaths of the voice are laid down at the
    /// speed of the new note, so the pitch changes and the person doesn't.
    static func sung(_ hz: Double, _ seconds: Double) -> [Float] {
        var x = file("tag-vowel"); guard x.count > Int((vowel.1 + 0.05) * sampleRate) else { return [] }
        var a: Float = 0, b: Float = 0; for i in x.indices { a += (x[i] - a) * 0.2; b += (a - b) * 0.2; x[i] = b }      // the note, not the breath
        var marks: [(at: Int, size: Int)] = [], at = Int(vowel.0 * sampleRate)
        while at < Int(vowel.1 * sampleRate) {
            var best = (400, Float(-1))
            for lag in 260...480 {
                var dot: Float = 0, p: Float = 1e-9, q: Float = 1e-9
                for i in stride(from: 0, to: 960, by: 3) { dot += x[at + i] * x[at + i + lag]; p += x[at + i] * x[at + i]; q += x[at + i + lag] * x[at + i + lag] }
                let r = dot / (p * q).squareRoot(); if r > best.1 { best = (lag, r) }
            }
            let near = marks.isEmpty ? 0..<best.0 : -best.0 / 8..<best.0 / 8, top = near.max { x[at + $0] < x[at + $1] } ?? 0
            marks.append((at + top, best.0)); at += top + best.0
        }
        guard marks.count > 4 else { return [] }
        let total = Int(seconds * sampleRate); var out = [Float](repeating: 0, count: total), t = 0.0, n = 0, seed: UInt32 = UInt32(hz)
        while Int(t) < total {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let round = 2 * (marks.count - 1), step = (n / 3 + Int(seed >> 30)) % round, m = marks[step < marks.count ? step : round - step]      // back and forth, never quite the same
            let piece = (-m.size..<m.size).map { x[m.at + $0] * Float(0.5 + 0.5 * cos(.pi * Double($0) / Double(m.size))) }
            let loud = (piece.reduce(0) { $0 + $1 * $1 } / Float(piece.count)).squareRoot() + 1e-5
            for (i, v) in piece.enumerated() { let k = Int(t) + i - m.size; if k >= 0, k < total { out[k] += v / loud * 0.2 } }
            t += sampleRate / (hz * (1 + 0.005 * sin(2 * .pi * 5.1 * t / sampleRate))); n += 1
        }
        let top = max(0.01, out.map(abs).max() ?? 1); return out.map { $0 / top }
    }

    // MARK: 疯狂鹿

    /// Lines in the makers' own voices. They're generated from recordings of the two of them, with their say-so.
    /// One of the makers if the file is there, otherwise the Mac, a little deeper. Nothing is done to the words.
    static func deerVoice(_ word: [Float]?) -> [Float] {
        let own = file("voice-deer"); if !own.isEmpty { return own }
        guard let word, word.count > 4_000 else { return [] }
        let said = play(word, speed: 0.88), top = max(0.01, said.map(abs).max() ?? 1)
        return said.map { $0 / top }
    }

    /// Drops a slice of a voice in at a moment. `bend` is its speed, start to end.
    private static func drop(_ x: [Float], _ from: Double, _ length: Double, into out: inout [Float], at: Double, bend: (Double, Double) = (1, 1), gain: Float = 1, most: Double = 9) {
        let start = Int(at * sampleRate), a = Int(from * sampleRate), n = Double(Int(length * sampleRate)); var p = 0.0, i = 0
        while p < n - 2, a + Int(p) + 1 < x.count, start + i < out.count, Double(i) < most * sampleRate {
            let k = a + Int(p), left = min((n - p) / 1.2, most * sampleRate - Double(i))
            out[start + i] += (x[k] + (x[k + 1] - x[k]) * Float(p - p.rounded(.down))) * gain * Float(min(1, Double(i) / 60) * min(1, left / 260))
            p += bend.0 + (bend.1 - bend.0) * p / n; i += 1
        }
    }
    /// Holds a vowel longer than it was said and lets the pitch climb: short overlapping pieces, each lined up with the last.
    private static func whoop(_ x: [Float], _ from: Double, _ length: Double, for time: Double, up: Double) -> [Float] {
        let hop = 600, size = 1_200, total = Int(time * sampleRate); var out = [Float](repeating: 0, count: total + size), at = 0
        while at < total {
            let along = Double(at) / Double(total), speed = 1 + (up - 1) * along * along, aim = (from + length * 0.92 * along) * sampleRate
            func sample(_ o: Double) -> Float { let k = Int(o); return k >= 0 && k + 1 < x.count ? x[k] + (x[k + 1] - x[k]) * Float(o - Double(k)) : 0 }
            var best = (Float(-1e9), 0.0)
            if at > 0 { for shift in stride(from: -260.0, through: 260, by: 4) { var m: Float = 0; for i in stride(from: 0, to: hop, by: 6) { m += out[at + i] * sample(aim + shift + Double(i) * speed) }; if m > best.0 { best = (m, shift) } } }
            for i in 0..<size { let w = Float(i < hop ? (at == 0 ? 1 : Double(i) / Double(hop)) : Double(size - i) / Double(hop)); out[at + i] += sample(aim + best.1 + Double(i) * speed) * w }
            at += hop
        }
        return Array(out.prefix(total))
    }
    /// The last bit again, thinner each time, like it's been thrown down a stairwell.
    private static func throwAway(_ out: inout [Float], from: Double, to: Double, every: Double, times: Int, _ g: Float) {
        let a = Int(from * sampleRate), b = min(out.count, Int(to * sampleRate)), tail = Array(out[a..<b])
        for k in 1...times {
            var low: Float = 0, body: Float = 0; let start = a + Int(every * Double(k) * sampleRate), gain = pow(g, Float(k))
            for (i, v) in tail.enumerated() where start + i < out.count { low += (v - low) * 0.06; body += (v - low - body) * 0.4; out[start + i] += body * gain * 1.6 }
        }
    }
    static let sixteenth = 60.0 / 160 / 4

    /// 疯、疯、疯狂鹿↑ An ad lib, not a sentence: it stumbles in on the beat, the last word takes off, and it's gone.
    static func deer(_ word: [Float]?) -> [Float] {
        let v = deerVoice(word), s = sixteenth
        guard v.count > Int(0.6 * sampleRate) else { return v }
        var out = [Float](repeating: 0, count: Int(1.75 * sampleRate))
        for k in 0..<3 { drop(v, 0, 0.16, into: &out, at: Double(k) * s, bend: (1 + 0.07 * Double(k), 1 + 0.07 * Double(k)), gain: 0.75 + 0.1 * Float(k), most: 0.086) }
        drop(v, 0, 0.375, into: &out, at: 3 * s)
        let up = whoop(v, 0.375, 0.25, for: 0.40, up: 1.55), at = Int((3 * s + 0.370) * sampleRate)
        for (i, x) in up.enumerated() where at + i < out.count { out[at + i] += x * min(1, Float(i) / 200) * min(1, Float(up.count - i) / 300) }
        throwAway(&out, from: 3 * s + 0.50, to: 3 * s + 0.77, every: 2 * s, times: 4, 0.5)
        return out.map { max(-1, min(1, $0)) }
    }

    /// 噜噜噜: single syllables rolling faster and higher until one pops.
    static func lulu() -> [Float] {
        let v = file("voice-lulu"); guard v.count > Int(1.4 * sampleRate) else { return [] }
        var out = [Float](repeating: 0, count: Int(1.7 * sampleRate)), at = 0.0, gap = 0.135
        let cuts = [(0.745, 0.20), (0.958, 0.17), (1.140, 0.20)]
        for k in 0..<11 {
            let c = cuts[k % 3], speed = 1 + 0.055 * Double(k)
            drop(v, c.0, c.1, into: &out, at: at, bend: (speed, speed * 1.06), gain: 0.6 + 0.035 * Float(k), most: gap * 0.96)
            at += gap; gap *= 0.90
        }
        drop(v, 1.140, 0.32, into: &out, at: at, bend: (1.75, 1.0), gain: 1)          // and back down with a plop
        throwAway(&out, from: at, to: at + 0.2, every: 1.5 * sixteenth, times: 3, 0.45)
        return out.map { max(-1, min(1, $0)) }
    }

    /// Turns a sound up to a set average loudness. A look-ahead limiter catches the peaks, so it gets louder, not dirtier.
    static func louder(_ x: [Float], to target: Double) -> [Float] {
        guard x.count > 480 else { return x }
        var gain = Float(1)
        func limited() -> [Float] {
            let look = 144; var out = x, g = Float(1), need = [Float](repeating: 1, count: x.count + look)
            for i in x.indices { let v = abs(x[i] * gain); if v > 0.96 { need[i] = 0.96 / v } }
            for i in x.indices {
                var low = Float(1); for j in stride(from: i, to: i + look, by: 4) { low = min(low, need[j]) }
                g = low < g ? g + (low - g) * 0.06 : g + (low - g) * 0.0008
                out[i] = max(-0.97, min(0.97, x[i] * gain * g))
            }
            return out
        }
        var out = x
        for _ in 0..<5 {
            out = limited()
            let peak = out.map(abs).max() ?? 1, loud = out.filter { abs($0) > peak * 0.02 }, now = 10 * log10(Double(loud.reduce(0) { $0 + $1 * $1 }) / Double(max(1, loud.count)) + 1e-9)
            if now > target - 0.4 { break }
            gain *= Float(pow(10, min(9, target - now) / 20))
        }
        return out
    }
}
