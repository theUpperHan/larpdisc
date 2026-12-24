import Foundation

/// A set for two ghost hands, written down in beats. The rules it's written by: one deck owns the bass, one thing leads,
/// scratches are a fill of a beat or two before a change, samples answer the song and shut up while it's talking.
struct FilmSet {
    /// A knob over time: straight lines between points.
    struct Knob {
        var points: [(Double, Double)]
        init(_ p: (Double, Double)...) { points = p }
        func at(_ b: Double) -> Double {
            guard let next = points.firstIndex(where: { $0.0 > b }) else { return points.last!.1 }
            guard next > 0 else { return points[0].1 }
            let p = points[next - 1], q = points[next]; return p.1 + (q.1 - p.1) * (b - p.0) / (q.0 - p.0)
        }
    }
    /// Forward cuts: the record is pushed on every stroke and comes back silently, so what you hear is the sample, in rhythm.
    /// With no strokes the hand just stops the record.
    struct Move { let deck: Int, from: Double, to: Double; var strokes: [Double] = [], far = 0.10 }
    struct Hit { let at: Double, act: (Booth) -> Void }

    let bpm: Double, beats: Double
    var moves: [Move] = [], cues: [Hit] = []
    var fader = Knob((0, 0.5)), eq: [[Knob]] = [[Knob((0, 0)), Knob((0, 0)), Knob((0, 0))], [Knob((0, 0)), Knob((0, 0)), Knob((0, 0))]], filter = [Knob((0, 0)), Knob((0, 0))]
    /// Beats at which a finger is on the pad, turning the filter.
    var turning: [(deck: Int, from: Double, to: Double)] = []
    var ready: (Booth) -> Void = { _ in }

    /// Where the hand has the record, in seconds from where it grabbed it.
    static func place(_ m: Move, _ b: Double, _ spb: Double) -> Double {
        guard let k = m.strokes.lastIndex(where: { $0 <= b }) else { return 0 }
        let gap = (k + 1 < m.strokes.count ? m.strokes[k + 1] : m.to) - m.strokes[k], t = (b - m.strokes[k]) * spb, push = min(gap * spb * 0.62, m.far)
        if t < push { return t }                                               // at the record's own speed: it still sounds like itself
        let back = min(1, (t - push) / max(0.02, min(0.09, gap * spb - push))); return push * (1 - back * back * (3 - 2 * back))
    }

    /// Carol of the Bells has the tune, Black Skinhead has the drums and the bass.
    static func carol() -> FilmSet {
        var s = FilmSet(bpm: 130, beats: 120)
        func beat(_ d: Int, _ b: Booth) -> Beat { b.decks[d].view.sound?.beat ?? Beat(bpm: 130, offset: 0) }
        /// Puts a deck on a bar of its song, right on the beat it's asked for.
        func go(_ d: Int, _ bar: Double, at: Double, play: Bool = true) -> Hit {
            Hit(at: at) { b in let t = beat(d, b); if play, !b.decks[d].view.playing { b.togglePlay(d) }; b.decks[d].jump(to: t.offset + bar * 240 / t.bpm) }
        }
        s.ready = { b in for (d, bar) in [(0, 4.0), (1, 45.255)] { let t = beat(d, b); b.decks[d].jump(to: t.offset + bar * 240 / t.bpm) } }
        s.cues = [
            go(0, 4, at: 0),                                                    // bells, alone, coming out from under a blanket
            go(1, 6, at: 16),                                                   // eight bars of drums. Nobody touches anything.
            Hit(at: 56) { $0.decks[0].setLoop(beats: 2) }, Hit(at: 60) { $0.decks[0].setLoop(beats: 1) }, Hit(at: 62) { $0.decks[0].setLoop(beats: 1.0 / 3) },
            Hit(at: 64) { $0.decks[0].setLoop(beats: nil) }, go(0, 24, at: 64), go(1, 30, at: 64),
            Hit(at: 95) { $0.decks[1].setEcho(true) },                          // the last words land in the carol's own silence
            go(0, 32, at: 96), Hit(at: 96.02) { b in b.decks[1].setEcho(false); if b.decks[1].view.playing { b.togglePlay(1) } },
            Hit(at: 110.5) { $0.decks[0].setEcho(true) }, Hit(at: 112) { b in b.togglePlay(0); b.decks[0].setEcho(false) },
        ]
        let thirds = [0, 2.0 / 3, 1, 4.0 / 3, 5.0 / 3]
        s.moves = [
            Move(deck: 1, from: 13.9, to: 16, strokes: thirds.map { 14 + $0 }, far: 0.17),      // one shouted word, teased
            Move(deck: 0, from: 63.2, to: 64), Move(deck: 1, from: 63.2, to: 64),               // both hands down. Nothing.
            Move(deck: 0, from: 77.95, to: 80, strokes: thirds.map { 78 + $0 }, far: 0.11),     // the bells take the fill
        ]
        s.fader = Knob((0, 0), (13, 0), (13.8, 0.60), (15.9, 0.60), (16, 0.5), (64, 0.5), (64.1, 0.45), (96.5, 0.45), (97, 0))
        s.eq[0] = [Knob((0, 0), (14, 0), (16, -20), (95.9, -20), (96, 0)), Knob((0, 0), (47, 0), (49, -4), (63.9, -4), (64, -1), (75.5, -1), (76, 3), (79.8, 3), (80.2, -1), (95.9, -1), (96, 2)), Knob((0, 0), (47, 0), (49, 2), (95.9, 3), (96, 6))]
        // The right deck has the bass until the build, gets it back on the one, and loses it for the last two beats.
        s.eq[1] = [Knob((0, -9), (15.9, -9), (16, 0), (54, 0), (57, -24), (63.9, -24), (64, 0), (93.9, 0), (94, -26)), Knob((0, 5), (15.9, 5), (16, 0), (75.6, 0), (75.75, -26), (79.6, -26), (79.8, 0)), Knob((0, 1), (75.6, 0), (75.75, -26), (79.6, -26), (79.8, 0))]
        s.filter[0] = Knob((0, -0.36), (12, 0), (54, 0), (62.5, 0.46), (63.9, 0.46), (64, 0))
        s.turning = [(0, 0.5, 12), (0, 54, 63.1)]
        return s
    }

    /// 叮当铃铛 plays itself. The right hand has the 走你 button and answers back.
    static func jingle() -> FilmSet {
        let go = 1, deer = 0, haha = 3
        var s = FilmSet(bpm: 160, beats: 149)
        func hits(_ pad: Int, _ at: [Double]) -> [Hit] { at.map { t in Hit(at: t - 0.08) { $0.pad(1, pad) } } }      // the z of 走 comes before the beat
        func echo(_ from: Double, _ to: Double) -> [Hit] { [Hit(at: from - 0.1) { $0.decks[1].setEcho(true) }, Hit(at: to) { $0.decks[1].setEcho(false) }] }
        s.ready = { b in b.decks[0].jump(to: 0) }
        // The tag has the floor until beat 18. Then she sings a line, he says 走你, she sings a line, he says 走你.
        let talk = hits(go, [22.1, 24.4]) + hits(go, [31.25, 31.5, 31.75])
        // The drums come in and he loses it: threes against four, then faster, then out of the way.
        let drums = hits(go, [32, 33.5, 35, 36, 37.5, 39, 40, 41.5, 43, 44, 44.5, 45, 45.25, 45.5, 45.75, 46])
            + hits(deer, [50]) + hits(go, [56, 57.5, 59, 60, 60.5, 61, 61.25, 61.5, 61.75])
        let second = hits(go, [64, 65.5, 67]) + hits(haha, [72]) + hits(go, [80, 81.5, 83, 84]) + echo(84, 85)
        // Quiet again. Only answers, then the roll climbs and so does he.
        let climb = hits(deer, [115.5]) + hits(go, [118, 120, 121, 122, 122.5, 123, 123.5, 124, 124.25, 124.5, 124.75, 125, 125.25, 125.5, 125.75]) + hits(go, [126.5]) + echo(126.5, 127.2)
        let last = hits(go, [128, 129.5, 131, 132, 133.5, 135, 136]) + echo(136, 137) + hits(go, [140, 140.5, 141, 141.25, 141.5, 141.75, 142, 142.25, 142.5, 142.75])
            + [Hit(at: 143) { $0.togglePlay(0) }] + hits(go, [144]) + echo(144, 145)
        s.cues = ([Hit(at: 0) { b in b.togglePlay(0); b.decks[0].jump(to: 0) }] + talk + drums + second + climb + last).sorted { $0.at < $1.at }
        s.fader = Knob((0, 0.5), (31, 0.5), (32, 0.44), (94, 0.44), (96, 0.5))
        s.filter[0] = Knob((0, 0), (117, 0), (125.5, 0.38), (126, 0))
        return s
    }
}

/// Plays a set on a booth, one moment at a time. The window and the quick look-ahead both run on this.
final class FilmRun {
    let set: FilmSet, booth: Booth
    private var next = 0, active: [Int?] = [nil, nil], last = [0.0, 0.0]
    var show: (Int, [Finger]) -> Void = { _, _ in }
    init(_ set: FilmSet, _ booth: Booth) { self.set = set; self.booth = booth; for d in booth.decks { d.setSlip(true) }; booth.follower = 1; set.ready(booth) }

    func step(_ b: Double) {
        let spb = 60 / set.bpm
        booth.fader = set.fader.at(b)
        for d in 0...1 { for k in 0...2 { booth.decks[d].setEQ(k, set.eq[d][k].at(b)) }; booth.decks[d].setFilter(set.filter[d].at(b)) }
        var released: [Int] = []
        for d in 0...1 {
            let k = set.moves.firstIndex { $0.deck == d && b >= $0.from && b < $0.to }
            if active[d] != k {
                active[d] = k; last[d] = 0
                booth.decks[d].setCut(k.map { set.moves[$0].strokes.isEmpty ? .off : .stab } ?? .off); booth.decks[d].hold(k != nil)
                if k == nil { released.append(d) }
            }
            if let k { let now = FilmSet.place(set.moves[k], b, spb); booth.decks[d].move(seconds: now - last[d]); last[d] = now }
            if let k {
                let wave = Float(last[d] * 1.6), x: Float = (d == 0 ? 0.40 : 0.46) + wave * 0.6, y = 0.42 + wave
                show(d, [Finger(id: 1, x: x, y: y), Finger(id: 2, x: x + 0.12, y: y + 0.09)])
            } else if set.turning.contains(where: { $0.deck == d && b >= $0.from && b < $0.to }) {
                show(d, [Finger(id: 1, x: 0.45 + Float(set.filter[d].at(b)) * 0.7, y: 0.30)])
            } else { show(d, []) }
        }
        while next < set.cues.count, set.cues[next].at <= b { set.cues[next].act(booth); next += 1 }
    }
}
