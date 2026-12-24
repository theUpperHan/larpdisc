import Foundation

struct Beat { var bpm: Double; var offset: Double }   // offset: seconds to the first beat, a kick rather than a snare

enum BeatFinder {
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
