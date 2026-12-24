import Foundation

struct Beat { var bpm: Double; var offset: Double }   // offset: seconds to the first beat

enum BeatFinder {
    /// Finds one steady tempo for the whole track. Nil for short or beatless sounds.
    static func find(_ x: [Float]) -> Beat? {
        guard Double(x.count) > 5 * sampleRate else { return nil }
        let hop = 256, rate = sampleRate / Double(hop)
        let frames = min(x.count, Int(240 * sampleRate)) / hop
        // Onsets: rises in loudness, for the full signal and for its treble.
        var onset = [Double](repeating: 0, count: frames)
        var lowBefore = 0.0, highBefore = 0.0, previous: Float = 0
        for f in 0..<frames {
            var low = 0.0, high = 0.0
            for i in f * hop..<(f + 1) * hop {
                let d = x[i] - previous; previous = x[i]
                low += Double(x[i] * x[i]); high += Double(d * d)
            }
            low = log10(1 + 1000 * low / Double(hop)); high = log10(1 + 1000 * high / Double(hop))
            if f > 0 { onset[f] = max(0, low - lowBefore) + max(0, high - highBefore) }
            lowBefore = low; highBefore = high
        }
        let mean = onset.reduce(0, +) / Double(frames)
        guard mean > 1e-5 else { return nil }
        for f in 0..<frames { onset[f] -= mean }

        func strength(_ hz: Double, _ range: Range<Int>) -> Double {
            let w = 2 * Double.pi * hz / rate, c = cos(w), s = sin(w)
            var re = 0.0, im = 0.0, pr = 1.0, pi = 0.0
            for f in range { re += onset[f] * pr; im += onset[f] * pi; (pr, pi) = (pr * c - pi * s, pr * s + pi * c) }
            return (re * re + im * im).squareRoot() / Double(range.count) / mean
        }
        func score(_ bpm: Double, _ range: Range<Int>) -> Double {
            let hz = bpm / 60
            return strength(hz, range) + 0.7 * strength(2 * hz, range) + 0.5 * strength(4 * hz, range)
        }
        // Coarse pass over a minute from the middle, then refine over everything.
        let window = min(frames, Int(60 * rate)), from = (frames - window) / 2
        var best = (0.0, 0.0)
        for bpm in stride(from: 70.0, to: 180, by: 0.2) {
            let taste = exp(-0.5 * pow(log2(bpm / 112) / 0.7, 2))   // settles half or double time
            let s = score(bpm, from..<from + window) * taste
            if s > best.0 { best = (s, bpm) }
        }
        guard best.0 > 0.25 else { return nil }
        let centre = best.1; best = (0, centre)
        for bpm in stride(from: centre - 0.4, through: centre + 0.4, by: 0.01) {
            let s = score(bpm, 0..<frames)
            if s > best.0 { best = (s, bpm) }
        }
        let period = 60 / best.1 * rate
        var offset = (-Double.infinity, 0.0)
        for k in 0..<96 {
            let start = Double(k) / 96 * period
            var sum = 0.0, at = start
            while at < Double(frames - 1) {
                let i = Int(at); sum += onset[i] + (onset[i + 1] - onset[i]) * (at - Double(i)); at += period
            }
            if sum > offset.0 { offset = (sum, start) }
        }
        return Beat(bpm: best.1, offset: offset.1 / rate)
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
        gap -= gap.rounded()
        return (tempo, gap / max(1, multiple) * 60 / y.bpm)
    }

    static func tick(leader: Deck, follower: Deck, jump: Bool = false) {
        let a = leader.view, b = follower.view
        guard let p = plan(leader: a, follower: b) else { follower.setNudge(0); return }
        follower.setTempo(p.tempo)
        guard a.playing, b.playing, !a.held, !b.held else { follower.setNudge(0); return }
        if jump { follower.jump(to: b.position + p.behind); follower.setNudge(0) }
        else { follower.setNudge(max(-0.05, min(0.05, p.behind * 1.5))) }
    }
}
