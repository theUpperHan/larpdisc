import Foundation

/// Laughs you can't get out of your head. Recordings are CC0, see workshop/CREDITS.md.
enum Moxing {
    private static func file(_ name: String) -> [Float] {
        let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("workshop/\(name).flac")
        if let s = try? Sounds.load(url, search: false) { return s.left }
        return []
    }
    static let box = file("laugh-box"), small = file("laugh-box-small"), clown = file("laugh-clown"), old = file("laugh-1897")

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

    // MARK: 乌奇玛奇艺给给

    /// The producer tag, in the user's own voice. The hiss in "qi" is held down, an octave below gives it weight,
    /// and the last word repeats off into the distance. `pitch` moves the whole thing up or down, `from` skips into it, in seconds.
    static func tag(pitch: Double = 1, from: Double = 0) -> [Float] {
        let raw = Array(file("tag").dropFirst(Int(from * sampleRate))); guard raw.count > 10_000 else { return [] }
        func calm(_ x: [Float]) -> [Float] {      // when the top is louder than the voice under it, turn the top down
            var a: Float = 0, b: Float = 0, top: Float = 0, body: Float = 0
            return x.map { v in
                a += (v - a) * 0.22; b += (a - b) * 0.22; let hiss = v - b
                top += (abs(hiss) - top) * (abs(hiss) > top ? 0.05 : 0.002); body += (abs(b) - body) * 0.002
                return b + hiss * min(1, (body * 0.9 + 0.004) / max(0.004, top))
            }
        }
        let clean = calm(raw), voice = play(clean, speed: pitch), deep = play(clean, speed: pitch * 0.5)
        var out = [Float](repeating: 0, count: voice.count + Int(1.1 * sampleRate))
        for (i, v) in voice.enumerated() { out[i] += tanh(v * 3) * 0.8 }
        // The low one is stretched twice as long, so it's cut into pieces that keep step with the voice.
        let grain = 2_880
        for g in 0..<(voice.count / (grain / 2)) {
            for i in 0..<grain {
                let from = g * grain / 2 * 2 + i, to = g * grain / 2 + i; guard from < deep.count, to < out.count else { break }
                out[to] += tanh(deep[from] * 3) * 0.42 * Float(0.5 - 0.5 * cos(2 * .pi * Double(i) / Double(grain)))
            }
        }
        let gap = Int(0.28125 * sampleRate), dry = out          // three sixteenths at 160
        for k in 1...4 { var lp: Float = 0; for i in dry.indices where i + gap * k < out.count { lp += (dry[i] - lp) * 0.25; out[i + gap * k] += lp * pow(0.42, Float(k)) } }
        let end = out.count; return louder(out.enumerated().map { i, v in v * min(1, Float(end - i) / 12_000) }, to: -11)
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
