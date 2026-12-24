import Foundation

/// A set for two ghost hands, in beats: what they scratch, which pads they hit, and who has the fader.
struct FilmSet {
    struct Move {
        let deck: Int, from: Double, to: Double, far: Double, often: Double      // far: seconds of record. often: strokes per beat
        var turn = 0.0, cut = Cut.off, pad: Int?, back = false
        /// Where the record is, `t` beats in. Hands aren't machines: they swell, and never quite repeat themselves.
        func place(_ t: Double) -> Double {
            if back { let k = min(1, t / 2); return -far * k * k * (3 - 2 * k) }      // one long pull, then a dead stop
            let swell = min(1, t * 1.5 + 0.35) * (1 + 0.10 * sin(t * 1.9 + from)), w = 2 * .pi * (often * t + turn)
            if pad != nil { return far * swell * (1 - cos(w)) / 2 }                    // a sample has nothing before it, so only forward
            return far * swell * (sin(w) + 0.16 * sin(2 * w + 0.7) - sin(2 * .pi * turn) - 0.16 * sin(4 * .pi * turn + 0.7))
        }
    }
    struct Hit { let at: Double, act: (Booth) -> Void }
    let bpm: Double, beats: Double, moves: [Move], cues: [Hit], ready: (Booth, Beat) -> Void, mix: (Booth, Double) -> Void

    /// Carol of the Bells on the left, something heavy on the right. The carol runs from bar 20, so its drop comes on beat 48.
    static func carol() -> FilmSet {
        func both(_ from: Double, _ to: Double, _ a: (Double, Double), _ b: (Double, Double)) -> [Move] {
            [Move(deck: 0, from: from, to: to, far: a.0, often: a.1), Move(deck: 1, from: from, to: to, far: b.0, often: b.1, turn: 0.5)]
        }
        let moves = [
            Move(deck: 0, from: 4, to: 8, far: 0.18, often: 1), Move(deck: 1, from: 12, to: 16, far: 0.18, often: 1.5),            // one, then the other
            Move(deck: 0, from: 18, to: 20, far: 0.14, often: 1.5), Move(deck: 1, from: 20, to: 22, far: 0.14, often: 1.5),
            Move(deck: 0, from: 22, to: 24, far: 0.11, often: 3), Move(deck: 1, from: 24, to: 26, far: 0.11, often: 3),
        ] + both(28, 36, (0.24, 0.75), (0.13, 1.5)) + [Move(deck: 1, from: 38, to: 41.5, far: 0.16, often: 1.5, cut: .stab)]
          + both(42, 46, (0.14, 3), (0.14, 3))                                      // right up to the silence
          + [Move(deck: 1, from: 56, to: 60, far: 0.18, often: 1.5), Move(deck: 0, from: 60, to: 64, far: 0.18, often: 1.5)]
          + both(66, 74, (0.20, 1), (0.20, 1)) + both(74, 78, (0.12, 3), (0.12, 3))
        return FilmSet(bpm: 130, beats: 84, moves: moves, cues: [
            Hit(at: 8) { b in guard let s = b.decks[1].view.sound?.beat else { return }; b.decks[1].jump(to: s.offset + 16 * 60 / s.bpm); b.togglePlay(1) },
        ], ready: { b, beat in b.fader = 0; b.decks[0].jump(to: beat.offset + 80 * 60 / beat.bpm); b.togglePlay(0) }, mix: { booth, b in
            booth.fader = b < 7 ? 0 : b < 11 ? (b - 7) / 4 * 0.5 : b < 46 ? 0.5 : b < 47.95 ? 0 : 0.38      // the last two beats before the drop are for one bell
            booth.decks[0].setEQ(0, b < 10 || b > 46 ? 0 : -8); booth.decks[1].setEQ(0, b < 46 ? 0 : -24)      // whoever has the drop gets the bass
        })
    }

    /// 叮当铃铛 on the left, and somebody who has just found the 走你 button on the right. Song beat 0 is film beat 12.
    static func jingle() -> FilmSet {
        let go = 1, deer = 0, lulu = 2, haha = 3
        func hits(_ pad: Int, _ at: [Double]) -> [Hit] { at.map { t in Hit(at: t) { $0.pad(1, pad) } } }
        func run(_ from: Double, _ to: Double, _ step: Double) -> [Double] { Array(stride(from: from, to: to - 0.001, by: step)) }
        // 走你。走你。走你走你走你走走走走走走走走你!
        let opening = [0.0, 2] + run(4, 6, 1) + run(6, 8, 0.5) + run(8, 10, 0.25) + run(10, 11, 0.125) + [11.0]
        let cues = hits(go, opening) + [Hit(at: 12) { $0.togglePlay(0) }]
            + hits(deer, [47.5]) + hits(haha, [64]) + hits(go, run(70, 72, 0.5) + run(72, 73.5, 0.25))
            + [Hit(at: 76) { $0.decks[0].setLoop(beats: nil); $0.pad(0, 2) }]          // 锅炸了
            + hits(go, [78, 79, 80, 80.5, 81, 81.25, 81.5, 81.75, 82]) + hits(lulu, [84])
            + hits(go, run(102, 104, 0.5) + run(104, 106, 0.25) + run(106, 107.5, 0.125) + [111.5])
        let moves = [
            Move(deck: 0, from: 32, to: 36, far: 0.16, often: 1),
            Move(deck: 1, from: 53, to: 57, far: 0.40, often: 1, pad: go), Move(deck: 0, from: 57, to: 61, far: 0.17, often: 1),
            Move(deck: 1, from: 61, to: 63.5, far: 0.36, often: 2, pad: go),
            Move(deck: 0, from: 89, to: 97, far: 0.20, often: 0.5), Move(deck: 1, from: 89, to: 93, far: 0.42, often: 1, pad: go), Move(deck: 1, from: 93, to: 97, far: 0.34, often: 2, pad: go),      // both
            Move(deck: 0, from: 98, to: 101.5, far: 0.12, often: 2), Move(deck: 1, from: 98, to: 101.5, far: 0.5, often: 1, pad: deer),
            Move(deck: 0, from: 108, to: 118, far: 1.6, often: 0, back: true),                                                        // drags the whole song back, and holds it
        ]
        return FilmSet(bpm: 160, beats: 117, moves: moves, cues: cues.sorted { $0.at < $1.at }, ready: { b, _ in b.fader = 0.5; b.decks[0].jump(to: 0) }, mix: { _, _ in })
    }
}
