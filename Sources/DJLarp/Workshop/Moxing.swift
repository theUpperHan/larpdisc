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
    static func carol() -> Sound? {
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
        for (n, note) in Jingle.melody.prefix(11).enumerated() {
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

    // MARK: 疯狂鹿

    /// A man screaming the words. The word is spoken by the Mac, but its mouth is only used as a mold:
    /// what comes through it is a real scream. The last syllable tears loose into the scream itself, and an elk answers.
    static func deer(_ word: [Float]?) -> [Float] {
        let scream = file("scream"), long = file("scream-long"), elk = file("elk")
        guard let word, word.count > 4_000, scream.count > 10_000, long.count > 10_000, elk.count > 10_000 else { return [] }
        let said = play(word, speed: 0.82), top = max(0.01, said.map(abs).max() ?? 1), mouth = said.map { $0 / top }
        // Raw material: the loud middle of the scream, looped, with a torn vocal cord underneath.
        let middle = Array(scream[(scream.count / 5)..<(scream.count * 3 / 5)])
        var raw = [Float](repeating: 0, count: mouth.count), p = 0.0
        for i in raw.indices {
            let t = Double(i) / sampleRate, f = 215 + 60 * sin(t * 5), rasp = Float(0.6 + 0.4 * sin(2 * .pi * 71 * t))
            p += f / sampleRate
            let k = i % (middle.count - 480), blend = min(1, Float(k) / 480), a = middle[k], b = middle[(k + middle.count - 480) % middle.count]
            raw[i] = tanh((a * blend + b * (1 - blend)) * 3) * 0.8 + Float(2 * (p - p.rounded(.down)) - 1) * 0.55 * rasp + Float.random(in: -0.22...0.22)
        }
        var out = [Float](repeating: 0, count: Int(2.6 * sampleRate))
        // Twenty-two narrow bands. Each lets through as much scream as the word has there.
        for band in 0..<22 {
            let f = 150 * pow(7_600 / 150, Double(band) / 21), w = Float(2 * sin(.pi * min(f, 7_600) / sampleRate)), q: Float = 0.24
            var l1: Float = 0, b1: Float = 0, l2: Float = 0, b2: Float = 0, follow: Float = 0
            let tilt = Float(pow(f / 500, 0.32))
            for i in mouth.indices {
                l1 += w * b1; b1 += w * (mouth[i] - l1 - q * b1)
                l2 += w * b2; b2 += w * (raw[i] - l2 - q * b2)
                let e = abs(b1); follow += (e - follow) * (e > follow ? 0.03 : 0.0016)
                out[i] += b2 * q * follow * tilt * 9
            }
        }
        // A little of the plain word keeps it readable. Then the throat goes.
        for i in mouth.indices { out[i] = tanh((out[i] + mouth[i] * 0.35) * 3.2) * 0.85 }
        let torn = Int(Double(mouth.count) * 0.70)
        for (x, speed, start, g) in [(scream, 0.80, torn, 0.95), (long, 0.72, torn + 1_400, 0.6), (elk, 0.94, torn + 9_000, 0.5)] as [([Float], Double, Int, Float)] {
            for (i, v) in play(x, speed: speed).enumerated() where start + i < out.count { out[start + i] += tanh(v * 2.6) * g * min(1, Float(i) / 900) }
        }
        let end = out.count
        return out.enumerated().map { i, v in tanh(v * 1.5) * min(1, Float(end - i) / 9_000) }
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
