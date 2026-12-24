import AVFoundation

/// Everything here is synthesised on launch, so the repo ships no samples to clear.
enum Sounds {
    static func builtIns() -> [Sound] { [beat(), ahh(), airhorn(), siren()] }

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
        return Sound(name: "AIR HORN", left: normalise(out, 0.6))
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

    static func load(_ url: URL) throws -> Sound {
        let file = try AVAudioFile(forReading: url)
        let source = file.processingFormat
        let frames = AVAudioFrameCount(min(file.length, Int64(source.sampleRate * 15 * 60)))
        guard frames > 0, let input = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: frames) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try file.read(into: input, frameCount: frames)
        return try convert([input], name: url.deletingPathExtension().lastPathComponent.uppercased())
    }

    static func convert(_ buffers: [AVAudioPCMBuffer], name: String) throws -> Sound {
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
                     right: Array(UnsafeBufferPointer(start: d[1], count: n)))
    }
}

/// The Mac reads the hype lines itself.
final class HypeMan {
    private let synth = AVSpeechSynthesizer()
    private var parts: [AVAudioPCMBuffer] = [], finished = false
    func say(_ text: String, name: String, done: @escaping (Sound) -> Void) {
        let line = AVSpeechUtterance(string: text)
        line.voice = AVSpeechSynthesisVoice(language: "en-US")
        line.pitchMultiplier = 0.8
        synth.write(line) { [weak self] buffer in
            DispatchQueue.main.async {
                guard let self, !self.finished, let pcm = buffer as? AVAudioPCMBuffer else { return }
                if pcm.frameLength > 0 { self.parts.append(pcm); return }
                self.finished = true
                if let s = try? Sounds.convert(self.parts, name: name) { done(s) }
            }
        }
    }
}
