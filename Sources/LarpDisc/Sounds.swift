import AVFoundation

/// Everything here is synthesised on launch, so the repo ships no samples to clear.
enum Sounds {
    static func builtIns() -> [Sound] { [beat(), house(), kit("SCRATCH KIT", [ahh(), stab(), zap(), airhorn()]), siren()] }

    /// Several sounds on one record, with gaps. Each one gets a pad. `levels` makes some louder than others.
    static func kit(_ name: String, _ parts: [Sound], levels: [Float] = [], loud: Bool = false) -> Sound {
        let gap = [Float](repeating: 0, count: Int(0.2 * sampleRate))
        var all: [Float] = [], hits: [(start: Double, end: Double)] = []
        for (i, p) in parts.enumerated() {
            let start = Double(all.count) / sampleRate
            all += normalise(p.left, i < levels.count ? levels[i] : 0.8)
            hits.append((start, Double(all.count) / sampleRate + 0.02))
            all += gap
        }
        let kit = Sound(name: name, left: all, padNames: parts.map { $0.name.uppercased().filter { $0.isLetter || $0.isNumber || $0 == " " } }, loud: loud, hits: hits)
        kit.parts = parts; kit.levels = levels
        return kit
    }

    private static func normalise(_ x: [Float], _ peak: Float = 0.85) -> [Float] {
        let m = x.map(abs).max() ?? 1
        return m > 0 ? x.map { $0 / m * peak } : x
    }

    static func beat() -> Sound {
        let step = 60.0 / 92 / 4, total = Int(step * 32 * sampleRate)
        var out = [Float](repeating: 0, count: total)
        var seed: UInt32 = 7
        func noise() -> Float { seed = seed &* 1_664_525 &+ 1_013_904_223; return Float(seed >> 8) / Float(1 << 23) - 1 }
        func add(_ at: Double, _ length: Double, _ f: (Double) -> Float) {
            let start = Int(at * sampleRate)
            for i in 0..<Int(length * sampleRate) { out[(start + i) % total] += f(Double(i) / sampleRate) }
        }
        func swing(_ s: Int) -> Double { (Double(s) + (s % 2 == 1 ? 0.22 : 0)) * step }
        for bar in 0..<2 {
            for s in [0, 7, 10] + (bar == 1 ? [13] : []) {
                add(swing(bar * 16 + s), 0.35) { t in
                    Float(sin(2 * .pi * (48 * t + 5.5 * (1 - exp(-t * 28)))) * exp(-t * 9))
                }
            }
            for s in [4, 12] {
                add(swing(bar * 16 + s), 0.22) { t in
                    noise() * Float(0.5 * exp(-t * 20)) + Float(0.45 * sin(2 * .pi * 185 * t) * exp(-t * 26))
                }
            }
            var last: Float = 0
            for s in stride(from: 0, to: 16, by: 2) {
                add(swing(bar * 16 + s), 0.06) { t in
                    let x = noise(), hp = x - last; last = x
                    return hp * Float(0.13 * exp(-t * 75))
                }
            }
            for (s, hz) in [(0, 55.0), (3, 55), (6, 65.41), (10, 49), (14, 41.2)] {
                add(swing(bar * 16 + s), 0.3) { t in
                    Float(0.38 * tanh(1.6 * sin(2 * .pi * hz * t)) * min(1, t * 200) * exp(-t * 4))
                }
            }
        }
        return Sound(name: "BOOM BAP", left: normalise(out), beat: Beat(bpm: 92, offset: 0))
    }

    /// Buzzy source through three vocal formants.
    static func ahh() -> Sound {
        let n = Int(0.85 * sampleRate)
        var source = [Float](repeating: 0, count: n), phase = 0.0
        for i in 0..<n {
            let t = Double(i) / sampleRate
            phase += (235 - 50 * t + 3 * sin(2 * .pi * 5.5 * t)) / sampleRate
            source[i] = Float(2 * (phase - phase.rounded(.down)) - 1) + Float.random(in: -0.12...0.12)
        }
        var out = [Float](repeating: 0, count: n)
        for (hz, width, amp) in [(820.0, 90.0, 1.0), (1_250, 110, 0.7), (2_750, 170, 0.4)] {
            let r = exp(-.pi * width / sampleRate), c = 2 * r * cos(2 * .pi * hz / sampleRate)
            var y1 = 0.0, y2 = 0.0
            for i in 0..<n {
                let y = Double(source[i]) * (1 - r) + c * y1 - r * r * y2
                y2 = y1; y1 = y; out[i] += Float(y * amp)
            }
        }
        for i in 0..<n {
            let t = Double(i) / sampleRate
            out[i] *= Float(min(1, t * 90) * min(1, max(0, (0.72 - t) * 7)))
        }
        return Sound(name: "AHHH", left: normalise(out))
    }

    private static func saw(_ x: Double) -> Double { 2 * (x - x.rounded(.down)) - 1 }

    static func stab() -> Sound {
        let out: [Float] = (0..<Int(0.55 * sampleRate)).map { i in
            let t = Double(i) / sampleRate
            let chord = [174.6, 207.7, 261.6, 311.1, 349.2].reduce(0) { $0 + saw($1 * t) + saw($1 * 1.004 * t) }
            return Float(tanh(chord * 0.35) * exp(-t * 5) * min(1, t * 400) * min(1, (0.55 - t) * 30))
        }
        return Sound(name: "STAB", left: normalise(out))
    }

    static func zap() -> Sound {
        var phase = 0.0
        let out: [Float] = (0..<Int(0.5 * sampleRate)).map { i in
            let t = Double(i) / sampleRate
            phase += (180 + 2_600 * exp(-t * 9)) / sampleRate
            return Float(tanh(4 * sin(2 * .pi * phase)) * min(1, t * 500) * min(1, (0.5 - t) * 12))
        }
        return Sound(name: "ZAP", left: normalise(out, 0.6))
    }

    /// Eight bars of house, so there is something to mix the boom bap with.
    static func house() -> Sound {
        let step = 60.0 / 122 / 4, total = Int(step * 128 * sampleRate)
        var l = [Float](repeating: 0, count: total), r = l, seed: UInt32 = 99
        func noise() -> Double { seed = seed &* 1_664_525 &+ 1_013_904_223; return Double(seed >> 8) / Double(1 << 23) - 1 }
        func add(_ s: Int, _ length: Double, _ pan: Double = 0, _ f: (Double) -> Double) {
            let start = Int(Double(s) * step * sampleRate)
            for i in 0..<Int(length * sampleRate) {
                let x = f(Double(i) / sampleRate), k = (start + i) % total
                l[k] += Float(x * (1 - max(0, pan))); r[k] += Float(x * (1 + min(0, pan)))
            }
        }
        let roots = [55.0, 55, 65.41, 49]
        for s in 0..<128 {
            let root = roots[s / 32], inBar = s % 16
            if s % 4 == 0 { add(s, 0.3) { t in sin(2 * .pi * (47 * t + 6 * (1 - exp(-t * 34)))) * exp(-t * 9) } }
            if s % 8 == 4 { add(s, 0.2) { t in noise() * 0.4 * exp(-t * 22) } }
            var last = 0.0
            if s % 4 == 2 { add(s, 0.14, 0.2) { t in let x = noise(), y = x - last; last = x; return y * 0.16 * exp(-t * 22) } }
            else { add(s, 0.04, -0.3) { t in let x = noise(), y = x - last; last = x; return y * 0.06 * exp(-t * 90) } }
            if s % 4 != 0 { add(s, step * 0.9) { t in
                tanh(2 * sin(2 * .pi * root * t) + 0.5 * sin(4 * .pi * root * t)) * 0.34 * min(1, t * 300) * min(1, (step * 0.9 - t) * 200) } }
            if [3, 6, 11, 14].contains(inBar) {
                add(s, 0.3, inBar < 8 ? -0.4 : 0.4) { t in
                    [4.0, 4.757, 5.993, 7.127].reduce(0) { $0 + sin(2 * .pi * root * $1 * t) + 0.3 * sin(4 * .pi * root * $1 * t) } * 0.07 * exp(-t * 11) * min(1, t * 400)
                }
            }
        }
        let m = max(l.map(abs).max()!, r.map(abs).max()!)
        return Sound(name: "BASEMENT HOUSE", left: l.map { $0 / m * 0.85 }, right: r.map { $0 / m * 0.85 }, beat: Beat(bpm: 122, offset: 0))
    }

    static func airhorn() -> Sound {
        let n = Int(1.1 * sampleRate)
        var phases = [0.0, 0.0, 0.0]
        let out: [Float] = (0..<n).map { i in
            let t = Double(i) / sampleRate
            let hit = t < 0.12 ? t : t < 0.24 ? t - 0.12 : t < 0.36 ? t - 0.24 : t - 0.36
            let length = t < 0.36 ? 0.09 : 0.6
            var x = 0.0
            for (j, hz) in [466.0, 588, 699].enumerated() {
                phases[j] += hz * (1 - 0.06 * exp(-hit * 40)) / sampleRate
                x += 2 * (phases[j] - phases[j].rounded(.down)) - 1
            }
            return Float(tanh(x * 1.4) * min(1, hit * 300) * min(1, max(0, (length - hit) * 40)))
        }
        return Sound(name: "HORN", left: normalise(out, 0.6))
    }

    static func siren() -> Sound {
        let n = Int(2 * sampleRate); var phase = 0.0
        let out: [Float] = (0..<n).map { i in
            let t = Double(i) / sampleRate
            phase += (760 + 420 * sin(2 * .pi * 1.5 * t)) / sampleRate
            return Float(tanh(3 * sin(2 * .pi * phase)))
        }
        return Sound(name: "DUB SIREN", left: normalise(out, 0.5))
    }

    static func load(_ url: URL, search: Bool = true) throws -> Sound {
        let file = try AVAudioFile(forReading: url)
        let source = file.processingFormat
        let frames = AVAudioFrameCount(min(file.length, Int64(source.sampleRate * 15 * 60)))
        guard frames > 0, let input = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: frames) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try file.read(into: input, frameCount: frames)
        return try convert([input], name: url.deletingPathExtension().lastPathComponent.uppercased(), search: search)
    }

    static func convert(_ buffers: [AVAudioPCMBuffer], name: String, search: Bool = true) throws -> Sound {
        guard let from = buffers.first?.format,
              let to = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
              let converter = AVAudioConverter(from: from, to: to) else { throw CocoaError(.fileReadCorruptFile) }
        let total = buffers.reduce(0) { $0 + Double($1.frameLength) }
        guard let out = AVAudioPCMBuffer(pcmFormat: to,
            frameCapacity: AVAudioFrameCount(total * sampleRate / from.sampleRate) + 4096) else { throw CocoaError(.fileReadCorruptFile) }
        var next = 0, failure: NSError?
        converter.convert(to: out, error: &failure) { _, status in
            guard next < buffers.count else { status.pointee = .endOfStream; return nil }
            defer { next += 1 }
            status.pointee = .haveData; return buffers[next]
        }
        if let failure { throw failure }
        let n = Int(out.frameLength)
        guard n > 4, let d = out.floatChannelData else { throw CocoaError(.fileReadCorruptFile) }
        return Sound(name: name, left: Array(UnsafeBufferPointer(start: d[0], count: n)),
                     right: Array(UnsafeBufferPointer(start: d[1], count: n)), hits: search ? nil : [])
    }
}

/// The Mac reads the hype lines itself. Results come back in the order asked, empty where a voice failed.
final class HypeMan {
    private let synth = AVSpeechSynthesizer()
    private var parts: [AVAudioPCMBuffer] = [], lines: [(text: String, voice: String)] = [], said: [Sound?] = []
    private var done: (([Sound?]) -> Void)?

    func say(_ lines: [(text: String, voice: String)], done: @escaping ([Sound?]) -> Void) { self.lines = lines; self.done = done; next() }

    private static func voice(_ name: String, for text: String) -> AVSpeechSynthesisVoice? {
        let language = text.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) } ? "zh-CN" : "en-US"
        return AVSpeechSynthesisVoice.speechVoices().first { !name.isEmpty && $0.language == language && $0.name.hasPrefix(name) } ?? AVSpeechSynthesisVoice(language: language)
    }
    private func next() {
        guard !lines.isEmpty else { done?(said); done = nil; return }
        let (text, name) = lines.removeFirst()
        parts = []
        let line = AVSpeechUtterance(string: text)
        // "Rocko@0.6" is Rocko, taking his time.
        let bits = name.split(separator: "@"), pace = bits.count > 1 ? Float(bits[1]) ?? 1 : 1
        line.voice = Self.voice(String(bits.first ?? ""), for: text)
        line.rate = AVSpeechUtteranceDefaultSpeechRate * pace
        line.pitchMultiplier = 0.8
        var finished = false
        func finish() { guard !finished else { return }; finished = true; said.append((try? Sounds.convert(parts, name: text))?.trimmed()); next() }
        synth.write(line) { [weak self] buffer in
            DispatchQueue.main.async {
                guard let self, !finished, let pcm = buffer as? AVAudioPCMBuffer else { return }
                if pcm.frameLength > 0 { self.parts.append(pcm) } else { finish() }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { finish() }     // a voice that never answers
    }
}

private extension Sound {
    func trimmed() -> Sound {
        let floor = (left.map(abs).max() ?? 0) * 0.03
        guard let a = left.firstIndex(where: { abs($0) > floor }), let b = left.lastIndex(where: { abs($0) > floor }), b > a + 100 else { return self }
        return Sound(name: name, left: Array(left[a...b]))
    }
}
