import Foundation

/// Laughs you can't get out of your head. Recordings are CC0, see sounds/CREDITS.md.
enum Moxing {
    private static func file(_ name: String) -> [Float] {
        let bundled = Bundle.main.resourceURL?.appendingPathComponent("Sounds/\(name).flac")
        let local = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("sounds/\(name).flac")
        for u in [bundled, local].compactMap({ $0 }) { if let s = try? Sounds.load(u) { return s.left } }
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

    static func kit() -> Sound? {
        let parts = [carol(), bag(), clownRun(), ancestor()].compactMap { $0 }
        return parts.isEmpty ? nil : Sounds.kit("哈哈哈哈 KIT", parts)
    }

    /// The shouting kit, from the Mac's voices. The voices themselves are left exactly as they came.
    static func meng(_ said: [Sound?]) -> Sound {
        func line(_ n: Int, _ name: String) -> Sound? { said[n].map { Sound(name: name, left: $0.left) } }
        return Sounds.kit("猛的 KIT", [subwoofer("猛的", said[7]?.left), line(6, "走你"), line(8, "所有的道路"), carol()].compactMap { $0 },
                          levels: [0.98, 0.56, 0.56, 0.42], loud: true)
    }

    /// The same voice, untouched, with a bass drop underneath.
    static func subwoofer(_ name: String, _ voice: [Float]?) -> Sound? {
        guard let voice, voice.count > 100 else { return nil }
        let top = max(0.01, voice.map(abs).max() ?? 1), long = Int(0.75 * sampleRate)
        let out: [Float] = (0..<max(voice.count, long)).map { i in
            let t = Double(i) / sampleRate
            // Falls from 95 Hz to 46. The faint octaves on top are for speakers that can't go there.
            let turn: Double = 2 * .pi * (46 * t + 49 / 14 * (1 - exp(-t * 14)))
            let boom: Double = sin(turn) + 0.30 * sin(turn * 2) + 0.16 * sin(turn * 3)
            let shape: Double = min(1, t * 250) * exp(-t * 2.6) * min(1, max(0, (0.75 - t) * 12))
            return (i < voice.count ? voice[i] / top * 0.62 : 0) + Float(boom * shape) * 0.58
        }
        return Sound(name: name, left: out)
    }
}
