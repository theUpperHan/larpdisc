import Accelerate
import Foundation

struct Beat { var bpm: Double; var offset: Double }   // offset: seconds to the first beat, a kick rather than a snare

enum BeatFinder {
    /// How strongly the music pulses at every speed. Each frequency band counts by how much it changes, not how loud it is,
    /// so a flattened modern master works as well as a quiet one.
    private static func tempo(_ x: [Float]) -> Double? {
        let half = min(x.count, Int(240 * sampleRate)) / 2, size = 1_024, hop = 256, bins = size / 2, rate = sampleRate / 2 / Double(hop), frames = (half - size) / hop
        guard frames > 100, let fft = vDSP.FFT(log2n: 10, radix: .radix2, ofType: DSPSplitComplex.self) else { return nil }
        let low = (0..<half).map { (x[$0 * 2] + x[$0 * 2 + 1]) / 2 }, window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: size, isHalfWindow: false)
        var pulse = [Float](repeating: 0, count: frames), before = [Float](repeating: 0, count: bins), re = before, im = before, outRe = before, outIm = before
        for f in 0..<frames {
            let piece = vDSP.multiply(low[f * hop..<f * hop + size], window); var level = before
            re.withUnsafeMutableBufferPointer { r in im.withUnsafeMutableBufferPointer { i in outRe.withUnsafeMutableBufferPointer { a in outIm.withUnsafeMutableBufferPointer { b in
                for k in 0..<bins { r[k] = piece[2 * k]; i[k] = piece[2 * k + 1] }
                var into = DSPSplitComplex(realp: a.baseAddress!, imagp: b.baseAddress!)
                fft.forward(input: DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!), output: &into)
                b[0] = 0
                for k in 0..<bins { level[k] = log1p(0.4 * (a[k] * a[k] + b[k] * b[k]).squareRoot()) }
            } } } }
            if f > 0 { var sum: Float = 0; for k in 0..<bins { sum += max(0, level[k] - before[k]) }; pulse[f] = sum }
            before = level
        }
        // Against its own surroundings, so a loud chorus doesn't outvote the rest.
        var sums = [0.0]; for v in pulse { sums.append(sums.last! + Double(v)) }
        let long = 1 << 19; var wave = [Float](repeating: 0, count: long)
        for f in 0..<frames { let a = max(0, f - 32), b = min(frames, f + 32); wave[f] = (pulse[f] - Float((sums[b] - sums[a]) / Double(b - a))) * Float(0.5 - 0.5 * cos(2 * .pi * Double(f) / Double(frames))) }
        guard let wide = vDSP.FFT(log2n: 19, radix: .radix2, ofType: DSPSplitComplex.self) else { return nil }
        var r = [Float](repeating: 0, count: long / 2), i = r, a = r, b = r
        for k in 0..<long / 2 { r[k] = wave[2 * k]; i[k] = wave[2 * k + 1] }
        r.withUnsafeMutableBufferPointer { r in i.withUnsafeMutableBufferPointer { i in a.withUnsafeMutableBufferPointer { a in b.withUnsafeMutableBufferPointer { b in
            var into = DSPSplitComplex(realp: a.baseAddress!, imagp: b.baseAddress!); wide.forward(input: DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!), output: &into)
        } } } }
        func strength(_ bpm: Double) -> Double { let p = bpm / 60 / rate * Double(long), k = Int(p), t = p - Double(k); func at(_ k: Int) -> Double { Double((a[k] * a[k] + b[k] * b[k]).squareRoot()) }; return at(k) + (at(k + 1) - at(k)) * t }
        func score(_ v: Double) -> Double { strength(v) + strength(2 * v) + 0.6 * strength(4 * v) + 0.3 * strength(v / 2) }
        let speeds = Array(stride(from: 70.0, to: 180, by: 0.01)), scores = speeds.map(score)
        guard let top = speeds.indices.max(by: { scores[$0] * taste(speeds[$0]) < scores[$1] * taste(speeds[$1]) }) else { return nil }
        // A beat towers over every other speed. Noise and speech have hills everywhere.
        let usual = scores.sorted()[scores.count / 2]
        return scores[top] > usual * 3 ? speeds[top] : nil
    }
    private static func taste(_ bpm: Double) -> Double { exp(-0.5 * pow(log2(bpm / 112) / 0.7, 2)) }      // settles half or double time

    /// Finds one steady tempo for the whole track. Nil for short or beatless sounds.
    static func find(_ x: [Float]) -> Beat? {
        guard Double(x.count) > 5 * sampleRate else { return nil }
        let hop = 256, rate = sampleRate / Double(hop)
        let frames = min(x.count, Int(240 * sampleRate)) / hop
        // Onsets: rises in loudness, for the full signal and for its treble.
        var onset = [Double](repeating: 0, count: frames)
        // Snares and claps on their own, roughly 1.5 to 5 kHz. These say where the beat is.
        var snare = onset, snareBefore = 0.0
        var hp1: Float = 0, hp2: Float = 0, lp: Float = 0
        var lowBefore = 0.0, highBefore = 0.0, previous: Float = 0
        for f in 0..<frames {
            var low = 0.0, high = 0.0, crack = 0.0
            for i in f * hop..<(f + 1) * hop {
                let d = x[i] - previous; previous = x[i]
                low += Double(x[i] * x[i]); high += Double(d * d)
                hp1 += (x[i] - hp1) * 0.18; let a = x[i] - hp1
                hp2 += (a - hp2) * 0.18; lp += (a - hp2 - lp) * 0.45
                crack += Double(lp * lp)
            }
            // Square root, not log: a snare should count for far more than a hi-hat.
            low = (low / Double(hop)).squareRoot(); high = 2 * (high / Double(hop)).squareRoot()
            if f > 0 { onset[f] = max(0, low - lowBefore) + max(0, high - highBefore) }
            crack = (crack / Double(hop)).squareRoot()
            if f > 0 { snare[f] = max(0, crack - snareBefore) }
            lowBefore = low; highBefore = high; snareBefore = crack
        }
        let mean = onset.reduce(0, +) / Double(frames)
        guard mean > 1e-5 else { return nil }
        let snareMean = max(1e-9, snare.reduce(0, +) / Double(frames))
        for f in 0..<frames { onset[f] -= mean }

        guard let bpm = tempo(x) else { return nil }
        let period = 60 / bpm * rate
        var offset = (-Double.infinity, 0.0)
        for k in 0..<96 {
            let start = Double(k) / 96 * period
            // Loud things on every beat count. So does a snare on every other beat: hi-hats
            // between the beats hit evenly, so only the difference between neighbours is a clue.
            var sum = 0.0, cracks = [0.0, 0.0], at = start, n = 0
            while at < Double(frames - 1) {
                let i = Int(at), t = at - Double(i)
                sum += (onset[i] + (onset[i + 1] - onset[i]) * t) / mean
                cracks[n % 2] += (snare[i] + (snare[i + 1] - snare[i]) * t) / snareMean
                at += period; n += 1
            }
            let total = sum + 2 * abs(cracks[0] - cracks[1])
            // Count from the kick side, so snares fall on beats 2 and 4.
            if total > offset.0 { offset = (total, cracks[0] > cracks[1] * 1.3 ? start + period : start) }
        }
        return Beat(bpm: bpm, offset: offset.1 / rate)
    }
}

/// Keeps one deck in tempo and in step with the other.
enum Sync {
    /// How fast the follower must turn, and how far (in its own seconds) it is behind the leader.
    static func plan(leader: Deck.View, follower: Deck.View) -> (tempo: Double, behind: Double)? {
        guard let a = leader.sound, let b = follower.sound, let x = a.beat, let y = b.beat else { return nil }
        let leaderRate = x.bpm * leader.tempo
        var multiple = 1.0, tempo = leaderRate / y.bpm
        while tempo > 1.4143 { tempo /= 2; multiple *= 2 }      // leader beats per follower beat
        while tempo < 0.7071 { tempo *= 2; multiple /= 2 }
        func beats(_ v: Deck.View, _ s: Sound, _ b: Beat) -> Double {
            (v.position - (v.position / s.seconds).rounded(.down) * s.seconds - b.offset) * b.bpm / 60
        }
        let lead = beats(leader, a, x), own = beats(follower, b, y)
        var gap = multiple >= 1 ? lead - own * multiple : lead / multiple - own
        // Line up pairs of beats, so kick meets kick and snare meets snare. Short loops only have single beats.
        func beatsLooped(_ v: Deck.View, _ b: Beat) -> Double { v.loop.map { $0.length * b.bpm / 60 } ?? 4 }
        let shortest = min(beatsLooped(leader, x), beatsLooped(follower, y))
        if shortest < 0.99 { return (tempo, 0) }
        let unit = multiple == 1 && shortest > 1.99 ? 2.0 : 1.0
        gap -= (gap / unit).rounded() * unit
        return (tempo, gap / max(1, multiple) * 60 / y.bpm)
    }

    static func tick(leader: Deck, follower: Deck, jump: Bool = false) {
        let a = leader.view, b = follower.view
        // Nothing to follow while the leader is stopped: keep whatever tempo this deck has.
        guard a.playing, let p = plan(leader: a, follower: b) else { follower.setNudge(0); return }
        follower.setTempo(p.tempo)
        guard b.playing, !a.held, !b.held else { follower.setNudge(0); return }
        // Far off, for example after a scratch: snap straight back. Close: lean in, too gently to hear.
        if jump || abs(p.behind) > 0.06 { follower.jump(to: b.position + p.behind); follower.setNudge(0) }
        else { follower.setNudge(max(-0.05, min(0.05, p.behind * 1.5))) }
    }
}
