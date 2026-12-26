import Foundation

/// Runs the record physics offline, with no sound or trackpad.
enum SelfTest {
    static func run() -> Bool {
        var ok = true
        func check(_ name: String, _ pass: Bool, _ note: String = "") {
            print(pass ? "ok   " : "FAIL ", name, note); if !pass { ok = false }
        }
        // A steady tone that never stops by itself
        let tone = Sound(name: "TONE", left: (0..<48_000).map { Float(0.3 * sin(2 * .pi * 440 * Double($0) / 48_000)) }, beat: Beat(bpm: 120, offset: 0))
        let deck = Deck(); deck.load(tone)
        let master = Master()
        var l = [Float](repeating: 0, count: 128), r = l, peak: Float = 0, finite = true
        func run(_ seconds: Double, _ each: () -> Void = {}) {
            peak = 0
            for _ in 0..<Int(seconds * sampleRate / 128) {
                each(); master.render([deck], 128, &l, &r)
                for x in l { peak = max(peak, abs(x)); if !x.isFinite { finite = false } }
            }
        }
        let block = 128 / sampleRate
        run(0.2); check("still record is silent", peak < 0.001, "peak \(peak)")
        deck.setPlaying(true); run(1.5)
        check("motor reaches 1x", abs(deck.view.speed - 1) < 0.01, "speed \(deck.view.speed)")
        check("motor makes sound", peak > 0.1, "peak \(peak)")
        deck.hold(true); run(0.3)
        check("a still hand stops it", abs(deck.view.speed) < 0.01 && peak > 0, "speed \(deck.view.speed)")
        let from = deck.view.position
        run(0.2) { deck.move(seconds: -2 * block) }
        check("pulling back plays backwards", deck.view.speed < -1.8, "speed \(deck.view.speed)")
        check("backwards makes sound", peak > 0.1, "peak \(peak)")
        run(0.2); let moved = deck.view.position - from
        check("record tracks the hand", abs(moved + 0.4) < 0.01, "moved \(moved)s, wanted -0.4s")
        run(0.15) { deck.move(seconds: 2 * block) }
        check("both reversals are counted", deck.view.reversals == 2, "\(deck.view.reversals)")
        deck.hold(false); run(1)
        check("letting go returns to 1x", abs(deck.view.speed - 1) < 0.01)
        deck.setMuted(true); run(0.1); run(0.1); check("cut mutes", peak < 0.001, "peak \(peak)")
        for s in Sounds.builtIns() { check("sound \(s.name)", s.left.allSatisfy(\.isFinite) && s.peaks.max()! > 0.3) }
        let ping = try? Sounds.load(URL(fileURLWithPath: "/System/Library/Sounds/Ping.aiff"))
        check("loads an audio file", (ping?.left.count ?? 0) > 10_000 && ping!.peaks.max()! > 0.01, "\(ping?.left.count ?? 0) samples")
        // Extra arguments are audio files to try: `--selftest song.flac`
        for path in CommandLine.arguments.dropFirst().filter({ !$0.hasPrefix("--") }) {
            let s = try? Sounds.load(URL(fileURLWithPath: path))
            check("loads \((path as NSString).lastPathComponent)", (s?.peaks.max() ?? 0) > 0.01,
                  String(format: "%.2fs  %.2f BPM, first beat %.3f", s?.seconds ?? 0, s?.beat?.bpm ?? 0, s?.beat?.offset ?? 0))
        }
        func pads(_ builtIn: Bool...) -> [Bool] {
            Trackpads.choose(builtIn.enumerated().map {
                Pad(ref: UnsafeMutableRawPointer(bitPattern: $0.offset + 1)!, builtIn: $0.element, width: 1, height: 1)
            }).map(\.builtIn)
        }
        check("two external pads win over built-in", pads(true, false, false) == [false, false])
        check("one external pad pairs with built-in", pads(false, true) == [true, false])
        check("built-in works alone", pads(true) == [true])
        // Tempo, cue
        deck.setTempo(1.1); run(1); check("tempo changes speed", abs(deck.view.speed - 1.1) < 0.01, "speed \(deck.view.speed)")
        deck.jump(to: 0.3); run(0.02); deck.setCue(); let cue = deck.view.cue
        run(0.5); deck.goToCue(); run(0.3)
        check("cue returns and stops", abs(deck.view.position - cue) < 0.001 && !deck.view.playing, "\(deck.view.position) vs \(cue)")

        // Effects: loudness of a tone after each one
        func level(_ hz: Double, _ setup: (Deck) -> Void) -> Float {
            let d = Deck()
            d.load(Sound(name: "T", left: (0..<48_000).map { Float(0.3 * sin(2 * .pi * hz * Double($0) / 48_000)) }, beat: Beat(bpm: 120, offset: 0)))
            setup(d); d.setPlaying(true)
            var loud: Float = 0; let m = Master()
            for i in 0..<750 { m.render([d], 128, &l, &r); if i > 500 { loud = max(loud, l.map(abs).max()!) } }
            return loud
        }
        let flat = level(100) { _ in }
        check("EQ low kill", level(60) { $0.setEQ(0, -30) } < flat * 0.1)
        check("EQ low leaves highs", abs(level(5_000) { $0.setEQ(0, -30) } / flat - 1) < 0.1)
        check("EQ high kill", level(12_000) { $0.setEQ(2, -30) } < flat * 0.1)
        check("EQ mid cut", level(1_000) { $0.setEQ(1, -24) } < flat * 0.1)
        check("filter left keeps bass", level(100) { $0.setFilter(-0.8) } > flat * 0.7 && level(6_000) { $0.setFilter(-0.8) } < flat * 0.1)
        check("filter right keeps highs", level(6_000) { $0.setFilter(0.7) } > flat * 0.7 && level(100) { $0.setFilter(0.7) } < flat * 0.1)
        check("loudness is evened out", abs(level(440) { _ in } - 0.59) < 0.04, "\(level(440) { _ in })")

        do {    // echo rings after the deck stops
            let d = Deck(); d.load(tone); d.setClock(echoSeconds: 0.25, chopHz: 8); d.setEcho(true); d.setPlaying(true)
            for _ in 0..<375 { master.render([d], 128, &l, &r) }
            d.setEcho(false); d.setMuted(true)
            for _ in 0..<150 { master.render([d], 128, &l, &r) }
            let early = l.map(abs).max()!
            for _ in 0..<2000 { master.render([d], 128, &l, &r) }
            check("echo rings, then dies", early > 0.02 && l.map(abs).max()! < 0.001, "\(early)")
        }
        do {    // loop, slip, pads
            let d = Deck(); d.load(Sounds.beat())
            func go(_ s: Double, _ each: () -> Void = {}) { for _ in 0..<Int(s * sampleRate / 128) { each(); master.render([d], 128, &l, &r) } }
            d.setPlaying(true); go(1); d.setLoop(beats: 1); let loop = d.view.loop!
            go(5); let p = d.view.position
            check("loop stays put", p >= loop.start - 0.01 && p <= loop.start + loop.length + 0.01 && abs(loop.length - 60.0 / 92) < 0.001)
            d.setLoop(beats: nil); go(1); check("loop lets go", d.view.position > loop.start + loop.length)
            d.setSlip(true); let before = d.view.position
            d.hold(true); go(1) { d.move(seconds: -block) }; d.hold(false); go(0.02)
            check("slip returns to where it would be", abs(d.view.position - before - 1.02) < 0.02, "\(d.view.position - before)")
            d.pad(2); go(0.1); let late = d.view.position - d.view.pads[2]! - 0.1
            check("pad jumps, within half a beat", abs(late) <= 30.0 / 92 + 0.02, "\(late)")
            let phase = { (t: Double) in (t * 92 / 60).truncatingRemainder(dividingBy: 1) }
            let was = d.view.position; d.pad(0); go(0.2)
            var slip = phase(d.view.position) - phase(was + 0.2); slip -= slip.rounded()
            check("pads stay in the groove", abs(slip) < 0.02, "\(slip) beats")
        }
        do {    // a record of separate sounds behaves like a sampler
            let gap = [Float](repeating: 0, count: 9_600), a = Sounds.ahh().left
            let kit = Sound(name: "KIT", left: a + gap + a + gap + a)
            check("finds the hits", kit.hits.count == 3 && kit.beat == nil, "\(kit.hits.count)")
            let d = Deck(); d.load(kit); d.pad(1)
            for _ in 0..<150 { master.render([d], 128, &l, &r) }
            let on = d.view.playing
            for _ in 0..<375 { master.render([d], 128, &l, &r) }
            check("pad plays one hit and stops", on && !d.view.playing && d.view.position < kit.hits[2].start, "\(d.view.position)")
            d.setCut(.stab); d.hold(true); var back: Float = 0
            for i in 0..<100 { d.move(seconds: -block); master.render([d], 128, &l, &r); if i > 20 { back = max(back, l.map(abs).max()!) } }
            check("stab mutes the way back", back < 0.001, "\(back)")
        }
        do {    // seams don't click: biggest step stays near the tone's own
            let d = Deck(); d.load(tone); d.setPlaying(true); var last: Float = 0, step: Float = 0
            for i in 0..<1500 {
                if i > 300, i % 97 == 0 { d.jump(to: Double(i % 7) * 0.0731) }
                master.render([d], 128, &l, &r)
                for x in l { if i > 300 { step = max(step, abs(x - last)) }; last = x }
            }
            check("jumps don't click", step < 0.06, "\(step)")
        }
        // Key lock
        let kits0 = Sounds.beat()
        func capture(_ sound: Sound, tempo: Double, lock: Bool, seconds: Double) -> [Float] {
            let d = Deck(), m = Master(); d.load(sound); d.jump(to: 0); d.setKeyLock(lock); d.setTempo(tempo); d.setPlaying(true)
            var out: [Float] = []
            for _ in 0..<Int((seconds + 1) * sampleRate / 128) { m.render([d], 128, &l, &r); out += l }
            return Array(out.dropFirst(48_000))
        }
        func pitch(_ x: [Float]) -> Double {    // upward zero crossings, first to last
            var first = 0.0, last = 0.0, n = -1.0
            for i in 1..<x.count where x[i - 1] < 0 && x[i] >= 0 {
                last = Double(i) - Double(x[i] / (x[i] - x[i - 1])); if n < 0 { first = last }; n += 1
            }
            return n / (last - first) * sampleRate
        }
        func evenness(_ x: [Float]) -> Float {  // quietest 25 ms against the loudest
            let v = stride(from: 0, to: x.count - 1200, by: 1200).map { i in x[i..<i + 1200].reduce(0) { $0 + $1 * $1 } }
            return (v.min()! / v.max()!).squareRoot()
        }
        for tempo in [0.72, 0.94, 1.08, 1.4] {
            let locked = capture(tone, tempo: tempo, lock: true, seconds: 3), free = capture(tone, tempo: tempo, lock: false, seconds: 3)
            check("key lock at \(tempo)x holds the pitch", abs(pitch(locked) - 440) < 1.5 && abs(pitch(free) - 440 * tempo) < 1 && evenness(locked) > 0.9,
                  String(format: "%.1f Hz locked, %.1f Hz free, evenness %.2f", pitch(locked), pitch(free), evenness(locked)))
        }
        let chord = Sound(name: "C", left: (0..<96_000).map { i in
            Float([55.0, 220, 277, 330, 1_000].reduce(0) { $0 + sin(2 * .pi * $1 * Double(i) / 48_000) } * 0.1) }, beat: Beat(bpm: 120, offset: 0))
        check("key lock keeps a bassy chord steady", evenness(capture(chord, tempo: 1.25, lock: true, seconds: 3)) > 0.6 * evenness(capture(chord, tempo: 1, lock: false, seconds: 3)))
        do {    // at normal speed it must be invisible
            let on = capture(kits0, tempo: 1, lock: true, seconds: 4), off = capture(kits0, tempo: 1, lock: false, seconds: 4)
            let worst = zip(on, off).map { abs($0 - $1) }.max()!
            check("key lock is silent at 1x", worst < 0.01, "\(worst)")
        }
        for tempo in [0.8, 1.25] {    // drum hits: right count, right time, not doubled
            var x = [Float](repeating: 0, count: 96_000)
            for k in 0..<4 { for i in 0..<2_000 { x[k * 24_000 + i] = Float(sin(2 * .pi * 180 * Double(i) / 48_000) * exp(-Double(i) / 350)) } }
            let out = capture(Sound(name: "K", left: x, beat: Beat(bpm: 120, offset: 0)), tempo: tempo, lock: true, seconds: 6)
            var hits: [Int] = [], quiet = 10_000
            for (i, v) in out.enumerated() { if abs(v) > 0.12 { if quiet > 2_400 { hits.append(i) }; quiet = 0 } else { quiet += 1 } }
            let gap = 24_000 / tempo, gaps = zip(hits.dropFirst(), hits).map { Double($0 - $1) }
            let worst = gaps.map { abs($0 - gap) }.max() ?? 1e9
            check("key lock keeps drums tight at \(tempo)x", abs(Double(hits.count) - 6 * 2 * tempo) <= 1.01 && worst < 0.02 * sampleRate,
                  String(format: "%d hits, worst %.1f ms off", hits.count, worst / 48))
        }
        do {    // speed: two busy decks
            let a = Deck(), b = Deck()
            for d in [a, b] { d.load(Sounds.beat()); d.setPlaying(true); d.setEQ(0, -6); d.setEQ(1, 3); d.setEQ(2, -3); d.setFilter(0.3); d.setEcho(true); d.setTempo(1.3) }
            let t = Date(); for _ in 0..<3750 { master.render([a, b], 128, &l, &r) }
            let load = Date().timeIntervalSince(t) / 10 * 100
            check("audio is cheap", load < 15, String(format: "%.1f%% of one core", load))
        }

        // Beat finding, on click-and-noise tracks with a known answer
        func track(_ bpm: Double, _ start: Double) -> Sound {
            var x = (0..<Int(40 * sampleRate)).map { _ in Float.random(in: -0.02...0.02) }
            var n = 0
            while true {
                let at = Int((start + Double(n) * 30 / bpm) * sampleRate)
                if at + 4000 >= x.count { break }
                for i in 0..<4000 {
                    let t = Double(i) / sampleRate
                    x[at + i] += n % 2 == 0 ? Float(0.8 * sin(2 * .pi * 60 * t) * exp(-t * 30)) : Float.random(in: -0.2...0.2) * Float(exp(-t * 90))
                }
                n += 1
            }
            return Sound(name: "T", left: x)
        }
        let one = track(124, 0.2), two = track(98.5, 0.37)
        for (s, bpm, start) in [(one, 124.0, 0.2), (two, 98.5, 0.37)] {
            let b = s.beat ?? Beat(bpm: 0, offset: 0), period = 60 / bpm
            var late = b.offset - start; late -= (late / period).rounded() * period
            check("finds \(bpm) BPM", abs(b.bpm - bpm) < 0.1 && abs(late) < 0.02, String(format: "got %.2f, beat off by %.0f ms", b.bpm, late * 1000))
        }
        check("no beat in a vowel", Sounds.ahh().beat == nil)
        let a = Deck(), b = Deck(); a.load(one); b.load(two); a.setPlaying(true)
        func both(_ seconds: Double) {
            for i in 0..<Int(seconds * sampleRate / 128) {
                master.render([a, b], 128, &l, &r)
                if i % 12 == 0 { Sync.tick(leader: a, follower: b) }
            }
        }
        both(1.3); b.setPlaying(true); Sync.tick(leader: a, follower: b, jump: true); both(6)
        let gap = Sync.plan(leader: a.view, follower: b.view)!.behind
        check("sync locks the beats", abs(gap) < 0.01 && abs(b.view.tempo - 124 / 98.5) < 0.005, String(format: "%.1f ms apart, tempo %.3f", gap * 1000, b.view.tempo))
        b.hold(true); both(0.4); b.hold(false); both(0.5)
        check("half a second after a scratch it's back in sync", abs(Sync.plan(leader: a.view, follower: b.view)!.behind) < 0.01)
        do {    // the real thing: boom bap against house, started at a random moment
            let kits = Sounds.builtIns(), x = Deck(), y = Deck(), z = Booth()
            x.load(kits[1]); y.load(kits[0]); x.setPlaying(true)
            func mix(_ s: Double) { for i in 0..<Int(s * sampleRate / 128) { master.render([x, y], 128, &l, &r); if i % 12 == 0 { Sync.tick(leader: x, follower: y) } } }
            mix(1.77); y.setPlaying(true); Sync.tick(leader: x, follower: y, jump: true); mix(12)
            let pair = { (v: Deck.View, bpm: Double) in (v.position * bpm / 60).truncatingRemainder(dividingBy: 2) }
            var off = pair(x.view, 122) - pair(y.view, 92); off -= (off / 2).rounded() * 2
            check("kick meets kick, snare meets snare", abs(off) < 0.03, "\(off) beats")
            y.setLoop(beats: 1); let loop = y.view.loop!; mix(4)
            check("sync respects a one-beat loop", y.view.position >= loop.start - 0.05 && y.view.position <= loop.start + loop.length + 0.05)

            z.put(kits[0], on: 0); z.put(kits[1], on: 1)
            z.togglePlay(1); z.togglePlay(0)
            check("the newcomer follows", z.follower == 0 && abs(z.decks[0].view.tempo - 122.0 / 92) < 0.001)
            z.setTempo(0, z.decks[0].view.tempo * 0.9)
            check("synced tempos move together", abs(z.decks[1].view.tempo - 0.9) < 0.001 && abs(z.decks[0].view.tempo * 92 - 0.9 * 122) < 0.1)
        }

        // Hands
        func play(_ steps: [(Int, Float)]) -> [Hand.Move] {   // fingers down, x position; 10 ms apart
            var hand = Hand(), all: [Hand.Move] = []
            for (i, s) in steps.enumerated() {
                let f = (0..<s.0).map { Finger(id: Int32($0), x: s.1, y: 0.5) }
                all += hand.update(f, width: 100, height: 80, at: Double(i) * 0.01)
            }
            return all
        }
        func drags(_ m: [Hand.Move]) -> Double { m.reduce(0) { if case .drag(let d) = $1 { return $0 + d }; return $0 } }
        let still = { (n: Int) in play([(n, 0.5), (n, 0.5), (0, 0)]) }
        check("one-finger tap plays", still(1) == [.tap(1)])
        check("three-finger tap cues", still(3).last == .tap(3))
        check("two-finger tap does nothing", !still(2).contains { if case .tap = $0 { return true }; return false })
        let slide = play([(1, 0.2), (1, 0.425), (0, 0)])
        check("one-finger slide filters, then lets go", slide.count == 2 && slide.last == .sweep(0) && { if case .sweep(let v) = slide[0] { return abs(v - 0.5) < 0.01 }; return false }())
        check("one finger can't scratch", drags(slide) == 0 && !slide.contains(.hold(true)))
        let kits = Sounds.builtIns()
        check("scratch kit fills the pads", kits[2].cues.count == 4, "\(kits[2].hits.count) hits")
        check("house is a clean loop", BeatFinder.find(kits[1].left).map { abs($0.bpm - 122) < 0.1 } ?? false)
        for (i, bpm) in [(0, 92.0), (1, 122.0)] {      // offsets: both really start on the beat
            let long = (0..<4).flatMap { _ in kits[i].left }
            let b = BeatFinder.find(long) ?? Beat(bpm: 1, offset: 0), period = 60 / bpm
            var late = b.offset; late -= (late / period).rounded() * period
            check("finds the beat of \(kits[i].name)", abs(b.bpm - bpm) < 0.1 && abs(late) < 0.03, String(format: "%.2f BPM, off by %.0f ms", b.bpm, late * 1000))
        }
        check("sharp fader stays open in the middle", Booth.levels(0.1, sharp: true) == (1, 1) && Booth.levels(0, sharp: true).b == 0)
        check("smooth fader blends", Booth.levels(0.25, sharp: false) == (1, 0.5))
        let scratch = play([(1, 0.2), (2, 0.2), (2, 0.3), (1, 0.4), (0, 0)])
        check("two fingers scratch", scratch.contains(.hold(true)) && scratch.last == .hold(false) && abs(drags(scratch) - 20) < 0.01)
        check("four fingers are ignored", play([(4, 0.2), (4, 0.6), (2, 0.8), (0, 0)]).isEmpty)
        do {    // Jingle Bells: right notes, right time
            let made = Date(), sound = Jingle.record(), took = Date().timeIntervalSince(made), spb = 60 / Jingle.bpm
            check("jingle is 32 bars", abs(sound.seconds - 128 * spb) < 0.001 && Jingle.melody.reduce(0) { $0 + $1.length } == Jingle.beats, String(format: "%.1fs, made in %.1fs", sound.seconds, took))
            check("jingle's beat is where we say", BeatFinder.find(sound.left).map { b in abs(b.bpm - 104) < 0.1 && abs(b.offset * 104 / 60 - (b.offset * 104 / 60).rounded()) < 0.08 } ?? false, "\(BeatFinder.find(sound.left) ?? Beat(bpm: 0, offset: 0))")
            let t = Date(), rage = Jingle.rage(voices: [[Float](repeating: 0.1, count: 20_000)]), spent = Date().timeIntervalSince(t), found = BeatFinder.find(rage.left)
            check("rage is \(Jingle.rageBars) bars and under full scale", abs(rage.seconds - Double(Jingle.rageBars) * 1.5) < 0.001 && rage.left.allSatisfy { abs($0) < 1 }, String(format: "%.1fs, made in %.1fs", rage.seconds, spent))
            check("rage's beat is where we say", found.map { b in [80.0, 160].contains { abs(b.bpm - $0) < 0.2 } && abs(b.offset * 160 / 60 - (b.offset * 160 / 60).rounded()) < 0.1 } ?? false, "\(found ?? Beat(bpm: 0, offset: 0))")
            func loudness(_ beat: Double, _ length: Double) -> Double {      // above what a laptop can't play
                var lp: Float = 0, lp2: Float = 0, sum = 0.0; let a = Int(beat * 18_000), n = Int(length * 18_000)
                for i in a..<a + n { lp += (rage.left[i] - lp) * 0.026; let h = rage.left[i] - lp; lp2 += (h - lp2) * 0.026; let y = h - lp2; sum += Double(y * y) }
                return 10 * log10(sum / Double(n) + 1e-9)
            }
            for bar in Jingle.rageDrops {
                let d = Double(bar * 4), jump = loudness(d, 1) - loudness(d - 8, 5)
                let gap = loudness(d - 0.5, 0.45), slam = loudness(d, 1)
                check("drop at bar \(bar) hits", jump > 10 && slam - gap > 25, String(format: "%.1f dB over the build, %.0f dB out of silence", jump, slam - gap))
            }
/// How often the bass is standing on the root of the chord it should be under.
            func inTune(_ bar: Int, _ spots: [Double]) -> Double {      // spots: beats where a note is sounding
                let roots: [Double] = [-15, -15, -19, -12, -19, -12, -22, -17]; var right = 0, all = 0
                for k in 0..<8 { for b in spots {
                    let from = Int((Double(bar + k) * 4 + b) * 18_000), size = 7_200
                    func power(_ hz: Double) -> Double { var re = 0.0, im = 0.0; for i in stride(from: 0, to: size, by: 8) { let w = 2 * .pi * hz * Double(i) / sampleRate, v = Double(rage.left[from + i]) * (0.5 - 0.5 * cos(2 * .pi * Double(i) / Double(size))); re += v * cos(w); im += v * sin(w) }; return re * re + im * im }
                    var f = Jingle.hz(roots[k]); while f > 78 { f /= 2 }; while f < 41 { f *= 2 }
                    let heard = stride(from: 38.0, to: 84, by: 0.5).max { power($0) < power($1) }!
                    all += 1; if abs(12 * log2(heard / f)) < 0.6 { right += 1 }
                } }
                return Double(right) / Double(all)
            }
            check("the bass plays the song, not itself", inTune(8, [0.2, 0.35, 2.85]) > 0.8 && inTune(56, [0.2, 0.6, 2.7]) > 0.8, String(format: "on the root %.0f%% and %.0f%% of the time", inTune(8, [0.2, 0.35, 2.85]) * 100, inTune(56, [0.2, 0.6, 2.7]) * 100))
            /// Share of the time the low end is actually sounding.
            func busy(_ bar: Int) -> Double {
                var a: Float = 0, b: Float = 0, e: [Float] = [], sum: Float = 0; let from = bar * 72_000
                for i in from..<from + 16 * 72_000 { a += (rage.left[i] - a) * 0.0165; b += (a - b) * 0.0165; sum += b * b; if i % 960 == 959 { e.append((sum / 960).squareRoot()); sum = 0 } }
                let top = e.sorted()[e.count * 95 / 100]; return Double(e.filter { $0 > top * 0.35 }.count) / Double(e.count)
            }
            check("the bass leaves room", busy(8) < 0.42 && busy(56) < 0.52, String(format: "sounding %.0f%% and %.0f%% of the time", busy(8) * 100, busy(56) * 100))
            func split(_ beat: Double, _ length: Double) -> Double {      // chest (90-250 Hz) against everything above 1 kHz, in dB
                var a: Float = 0, b: Float = 0, c: Float = 0, d: Float = 0, chest = 0.0, bright = 0.0; let from = Int(beat * 18_000)
                for i in from..<from + Int(length * 18_000) { let x = rage.left[i]; a += (x - a) * 0.032; b += (a - b) * 0.0117; chest += Double((a - b) * (a - b)); c += (x - c) * 0.123; d += (x - c - d) * 0.123; let h = x - c - d; bright += Double(h * h) }
                return 10 * log10(chest / bright)
            }
func band(_ beat: Double, _ length: Double, _ lo: Float, _ hi: Float) -> Double {      // one-pole band, in dB
                var a: Float = 0, b: Float = 0, sum = 0.0; let from = Int(beat * 18_000), n = Int(length * 18_000)
                for i in from..<from + n { a += (rage.left[i] - a) * hi; b += (a - b) * lo; sum += Double((a - b) * (a - b)) }
                return 10 * log10(sum / Double(n) + 1e-9)
            }
            let floor = band(32, 8, 0.004, 0.032), roof = band(32, 8, 0.23, 0.9)
            check("the first drop is heavy and bright at once", floor > -14 && roof > -22, String(format: "lows %.1f dB, highs %.1f dB", floor, roof))
            func deep(_ bar: Int) -> Double {      // what only a subwoofer plays
                var a: Float = 0, b: Float = 0, sum = 0.0; let from = bar * 72_000, n = 8 * 72_000
                for i in from..<from + n { a += (rage.left[i] - a) * 0.0085; b += (a - b) * 0.0085; sum += Double(b * b) }
                return 10 * log10(sum / Double(n) + 1e-9)
            }
            check("the third drop is the deepest of the first three", deep(56) > deep(8) + 0.5 && deep(56) > deep(32) + 1, String(format: "%.1f dB, against %.1f and %.1f", deep(56), deep(8), deep(32)))
            check("rage pads sit on the sections", rage.cues == [0, 12, 48, 84], "\(rage.cues)")
            // Listen to the bells alone and name each note.
            let x = Jingle.melodyOnly(); var wrong = 0
            for n in Jingle.melody where n.length >= 1 {
                let from = Int((n.at + 0.3) * spb * sampleRate), size = 9_600
                func power(_ hz: Double) -> Double {
                    var re = 0.0, im = 0.0
                    for i in 0..<size { let w = 2 * .pi * hz * Double(i) / sampleRate, v = Double(x[(from + i) % x.count]) * (0.5 - 0.5 * cos(2 * .pi * Double(i) / Double(size))); re += v * cos(w); im += v * sin(w) }
                    return re * re + im * im
                }
                let heard = (-13...12).max { power(Jingle.hz(Double($0))) < power(Jingle.hz(Double($1))) }!
                if heard != Jingle.semitones(n.step) { wrong += 1 }
            }
            check("jingle plays the tune", wrong == 0, "\(wrong) wrong of \(Jingle.melody.filter { $0.length >= 1 }.count)")
        }

        do {    // the laughs
            let song = Moxing.carol()
            let drums = Sounds.beat(), fake = Sounds.kit("F", [drums, drums])
            check("a kit is never mistaken for a song", BeatFinder.find(drums.left + drums.left) != nil && fake.beat == nil && fake.oneShot && fake.cues.count == 2)
            // A quiet, squashed record has as much of a beat as a loud one, and hiss has none.
            var dice: UInt32 = 7; let hiss = (0..<960_000).map { _ -> Float in dice = dice &* 1_664_525 &+ 1_013_904_223; return Float(dice >> 8) / Float(1 << 23) - 1 }
            let flat = zip((0..<8).flatMap { _ in drums.left }, hiss).map { tanh($0 * 6 + $1 * 0.4) * 0.5 }
            check("a flattened master still has its beat", BeatFinder.find(flat).map { abs($0.bpm - 92.01) < 0.3 } ?? false, "\(BeatFinder.find(flat)?.bpm ?? 0)")
            check("hiss has no beat", BeatFinder.find(hiss) == nil)
            if Moxing.recorded {      // only on a Mac that has our recordings
            // Does the clown hit the notes? Listen in the middle of each "ha".
            var right = 0, at = 0.0; let eighth = 60.0 / 160 / 2 * 1.05
            for n in Jingle.melody.prefix(11) {
                let x = song?.left ?? [], from = Int((at + 0.03) * sampleRate), size = 4_096; at += n.length * eighth
                guard from + size < x.count else { continue }
                func power(_ hz: Double) -> Double {
                    var re = 0.0, im = 0.0
                    for i in 0..<size { let w = 2 * .pi * hz * Double(i) / sampleRate, v = Double(x[from + i]) * (0.5 - 0.5 * cos(2 * .pi * Double(i) / Double(size))); re += v * cos(w); im += v * sin(w) }
                    return re * re + im * im
                }
                let heard = stride(from: -6.0, through: 14, by: 0.5).max { a, b in power(Jingle.hz(a)) + power(Jingle.hz(a) * 2) < power(Jingle.hz(b)) + power(Jingle.hz(b) * 2) }!
                if abs(heard - Double(Jingle.semitones(n.step))) <= 1 { right += 1 }
            }
            check("the clown can sing", right >= 9, "\(right) of 11 notes")
            }
            let shy = Sounds.ahh().left.map { $0 * 0.2 }, bold = Moxing.louder(shy, to: -9)
            func rms(_ x: [Float]) -> Double { let p = x.map(abs).max()!, y = x.filter { abs($0) > p * 0.02 }; return 10 * log10(Double(y.reduce(0) { $0 + $1 * $1 }) / Double(y.count)) }
            check("quiet sounds come up", rms(bold) > rms(shy) + 8 && bold.allSatisfy { abs($0) < 0.98 }, String(format: "%.1f to %.1f dB", rms(shy), rms(bold)))
            if Moxing.recorded {
            let roar = Moxing.deer(Sounds.ahh().left)
            // The word has to stay a word: loud and rough, but shaped like the voice it came from.
            func shape(_ x: [Float]) -> [Double] {
                stride(from: 0, to: 24, by: 1).flatMap { k -> [Double] in
                    let f = 160 * pow(5_000 / 160, Double(k) / 23), w = Float(2 * sin(.pi * f / sampleRate)); var lo: Float = 0, bp: Float = 0, sum = 0.0, out: [Double] = []
                    for (i, v) in x.enumerated() { lo += w * bp; bp += w * (v - lo - 0.3 * bp); sum += Double(bp * bp); if i % 1_920 == 1_919 { out.append(log10(sum / 1_920 + 1e-5)); sum = 0 } }
                    return out
                }
            }
            // It stumbles for three sixteenths first; the word itself starts after that.
            let own = Moxing.deerVoice(Sounds.ahh().left), long = own.count > 28_800, skip = long ? Int(3 * Moxing.sixteenth * sampleRate) : 0
            let mouth = Array(own.prefix(long ? 17_000 : own.count)), shaped = shape(mouth), heard = shape(Array(roar.dropFirst(skip).prefix(mouth.count)))
            let n = Double(min(shaped.count, heard.count)), ma = shaped.reduce(0, +) / n, mb = heard.reduce(0, +) / n
            var ab = 0.0, aa = 0.0, bb = 0.0; for (p, q) in zip(shaped, heard) { ab += (p - ma) * (q - mb); aa += (p - ma) * (p - ma); bb += (q - mb) * (q - mb) }
            let roll = Moxing.lulu(); check("噜噜噜 is short and safe", roll.count > 40_000 && roll.count < 90_000 && roll.allSatisfy { $0.isFinite && abs($0) <= 1 })
            check("the deer can be understood", ab / (aa * bb).squareRoot() > 0.9 && roar.allSatisfy { $0.isFinite && abs($0) <= 1 }, String(format: "%.2f like the plain voice", ab / (aa * bb).squareRoot()))
            let whole = Moxing.tag(), mark = whole.l + whole.r, low = Moxing.tagShout(), held = Moxing.sung(246.942, 1)
            check("the tag is short, loud and safe", mark.count > 60_000 && whole.l.count < 480_000 && low.count > 30_000 && low.count < 48_000 && low.count < mark.count && mark.allSatisfy { $0.isFinite && abs($0) < 0.98 } && rms(mark) > -14, String(format: "%.1fs, %.1f dB", Double(whole.l.count) / sampleRate, mark.isEmpty ? 0 : rms(mark)))
            var same: Float = 0, all: Float = 1e-9; let turn = Int((sampleRate / 246.942).rounded())
            if held.count == 48_000 { for i in 9_600..<14_400 { same += held[i] * held[i + turn]; all += held[i] * held[i] } }
            check("the end of the tag can sing a B", held.count == 48_000 && held.allSatisfy { $0.isFinite && abs($0) <= 1 } && same / all > 0.8, String(format: "%.2f", same / all))
            }
            // While a pad sounds, the song steps back, and then returns.
            let tune = Deck(), pads = Deck(), mix = Master(); tune.load(tone); tune.setPlaying(true)
            pads.load(Sounds.kit("K", [Sound(name: "S", left: [Float](repeating: 0, count: 24_000), hits: [])]))
            func level(_ blocks: Int) -> Float { var m: Float = 0; for i in 0..<blocks { mix.render([tune, pads], 128, &l, &r); if i > blocks / 2 { m = max(m, l.map(abs).max()!) } }; return m }
            let alone = level(400); pads.pad(0); let under = level(100); _ = level(400); let after = level(200)
            check("music makes room for a pad", under < alone * 0.7 && abs(after - alone) < alone * 0.03, String(format: "%.2f, %.2f, %.2f", alone, under, after))
            let deepTone = Sound(name: "SUB", left: (0..<48_000).map { Float(0.3 * sin(2 * .pi * 55 * Double($0) / 48_000)) }, beat: Beat(bpm: 120, offset: 0))
            tune.load(deepTone); _ = level(200); let bass = level(400); pads.pad(0); let still = level(100)
            check("but the bass doesn't move", still > bass * 0.93, String(format: "%.2f, %.2f", bass, still))
        }

        func theme(_ text: String) -> (Theme?, [String]) {
            do {
                let own = try Theme.json(Data(text.utf8)), base = try ThemeStore.complete(ThemeStore.builtInFolder.appendingPathComponent("takeover.larpdisc"))
                var p: [String] = []; let t = Theme(ThemeStore.layer(base, own), problems: &p); return (t, p)
            } catch { return (nil, [error.localizedDescription]) }
        }
        do {    // the old name still works
            let old = theme("{ \"djlarp\": 1, \"name\": \"Old\" }")
            check("files from DJ LARP still open", old.1.isEmpty && old.0?.name == "Old")
            let fm = FileManager.default, home = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString), themes = home.appendingPathComponent("Library/Application Support/DJ LARP/Themes")
            try? fm.createDirectory(at: themes, withIntermediateDirectories: true); try? fm.createDirectory(at: home.appendingPathComponent("Music/DJ LARP"), withIntermediateDirectories: true)
            fm.createFile(atPath: themes.appendingPathComponent("Mine.djlarp").path, contents: Data("{\"djlarp\":1}".utf8))
            let was = UserDefaults(suiteName: "larpdisc.test.old")!, now = UserDefaults(suiteName: "larpdisc.test.new")!
            now.removeObject(forKey: "theme"); was.set("blast", forKey: "theme")
            ThemeStore.moveIn(home: home, from: was, to: now); ThemeStore.moveIn(home: home, from: was, to: now)
            check("themes, recordings and settings move over", fm.fileExists(atPath: home.appendingPathComponent("Library/Application Support/LarpDisc/Themes/Mine.djlarp").path) && fm.fileExists(atPath: home.appendingPathComponent("Music/LarpDisc").path) && !fm.fileExists(atPath: themes.path) && now.string(forKey: "theme") == "blast")
            was.removePersistentDomain(forName: "larpdisc.test.old"); now.removePersistentDomain(forName: "larpdisc.test.new"); try? fm.removeItem(at: home)
        }

        do {    // packs, with one made on the spot
            let fm = FileManager.default, pack = fm.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).larpdiscpack"); defer { try? fm.removeItem(at: pack) }
            try? fm.createDirectory(at: pack.appendingPathComponent("sounds"), withIntermediateDirectories: true)
            func write(_ x: [Float], _ name: String) { Export.one(x, to: pack.appendingPathComponent("sounds/" + name)) }
            // Two seconds of nothing, then the drop.
            var tune = [Float](repeating: 0, count: 480_000); for i in 96_000..<480_000 { tune[i] = Float(0.8 * sin(2 * .pi * 200 * Double(i) / 48_000 + 1)) }
            write(tune, "song.m4a")
            write(Sounds.ahh().left, "a.flac"); write(Sounds.stab().left, "b.wav")
            let raw: [String: Any] = ["larpdisc": 1, "name": "Mine", "records": [
                ["name": "Song", "file": "sounds/song.m4a", "bpm": 120, "first": 0, "loud": true, "pads": [["name": "Start", "at": 0], ["name": "Drop", "at": 2]]],
                ["name": "Kit", "pads": [["name": "Ahh", "file": "sounds/a.flac"], ["name": "Stab", "file": "sounds/b.wav"]]]], "start": ["Song", "Kit"]]
            try? JSONSerialization.data(withJSONObject: raw).write(to: pack.appendingPathComponent("theme.larpdisc"))
            let got = Pack.records(raw, in: pack), names = got.sounds.map(\.name)
            check("a pack brings its records", got.problems.isEmpty && names == ["Song", "Kit"] && got.start.allSatisfy(names.contains), got.problems.joined(separator: " "))
            check("its kit has named pads", got.sounds.last.map { $0.hits.count == 2 && $0.padNames == ["AHH", "STAB"] && $0.oneShot && $0.beat == nil } ?? false, "\(got.sounds.last?.hits.count ?? 0) \(got.sounds.last?.padNames ?? []) \(got.sounds.last?.oneShot ?? false)")
            if let song = got.sounds.first, song.left.count > 100_000 {
                // Compressed audio can start late. The drop has to be exactly where the pad says.
                let at = Int(song.cues[1] * sampleRate), early = song.left[(at - 4_000)..<(at - 200)].map(abs).max()!, late = song.left[at..<(at + 480)].map(abs).max()!
                check("the drop lands on its pad", early < 0.03 && late > 0.4, String(format: "%.3f before, %.2f after", early, late))
            }
            var bad = raw; bad["records"] = [["name": "Sneaky", "file": "../takeover.larpdisc"], ["name": "Gone", "file": "sounds/nope.flac"], ["name": "Abs", "file": "/etc/hosts"], ["name": "OK", "pads": [["name": "a", "file": "sounds/a.flac"], ["name": "b", "file": "../../x"]]]]
            let sad = Pack.records(bad, in: pack)
            check("packs can't reach outside, and one bad file isn't fatal", sad.sounds.map(\.name) == ["OK"] && sad.sounds[0].hits.count == 1 && sad.problems.count == 4, "\(sad.problems)")
            let away = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).larpdiscpack")
            try? Pack.install(pack, to: away)
            check("a pack installs complete", Pack.records((try? Theme.json(Data(contentsOf: away.appendingPathComponent("theme.larpdisc")))) ?? [:], in: away).sounds.count == 2)
            try? FileManager.default.removeItem(at: away)
            let plain = ThemeStore.builtInThemes().allSatisfy { $0.body.family == "system" && $0.body.chinese.isEmpty && $0.body.width == "standard" }
            check("every built-in theme has plain controls", plain && ThemeStore.builtInThemes().count == 13)
            do {    // a folder with a manifest
                let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString), set = root.appendingPathComponent("My Set"), out = root.appendingPathComponent("out.larpdiscpack"); defer { try? fm.removeItem(at: root) }
                try? fm.createDirectory(at: set.appendingPathComponent("sounds"), withIntermediateDirectories: true)
                Export.one(tune, to: set.appendingPathComponent("sounds/song.m4a")); Export.one(Sounds.ahh().left, to: set.appendingPathComponent("sounds/a.flac")); Export.one(Sounds.stab().left, to: set.appendingPathComponent("b.wav"))
                func manifest(_ s: String) { try? Data(s.utf8).write(to: set.appendingPathComponent("manifest.json")) }
                func found(_ u: URL) -> String {
                    do { switch try Pack.look(in: u) { case .set(let r, _): return "set " + (r["name"] as? String ?? ""); case .songs(let s): return "songs " + s.map(\.lastPathComponent).joined(separator: ","); case .nothing: return "nothing" } }
                    catch { return error.localizedDescription }
                }
                check("a folder without a manifest is just songs", found(set) == "songs b.wav", found(set))
                manifest("{ \"look\": \"Christmas\", \"records\": [\"sounds/song.m4a\", { \"name\": \"Kit\", \"pads\": [\"sounds/a.flac\", { \"name\": \"Hit\", \"file\": \"b.wav\" }] }] } // notes are fine")
                check("a manifest makes it a set, even one folder down", found(set) == "set My Set" && found(root) == "set My Set", found(root))
                try? Pack.install(set, to: out)
                let raw = (try? Theme.json(Data(contentsOf: out.appendingPathComponent("theme.larpdisc")))) ?? [:], got = Pack.records(raw, in: out)
                check("the whole set comes in", got.problems.isEmpty && got.sounds.map(\.name) == ["song", "Kit"] && got.start == ["song", "Kit"] && got.sounds[1].padNames == ["A", "HIT"] && raw["base"] as? String == "Christmas", "\(got.sounds.map(\.name)) \(got.problems)")
                func refused(_ s: String) -> String { manifest(s); let to = root.appendingPathComponent("no.larpdiscpack"); do { try Pack.install(set, to: to); return "installed" } catch { return fm.fileExists(atPath: to.path) ? "half" : error.localizedDescription } }
                let gone = refused("{ \"records\": [\"b.wav\", \"x.flac\", \"y.wav\"] }"), out2 = refused("{ \"records\": [\"../../secret.wav\"] }"), empty = refused("{ \"records\": [] }")
                check("a set with files missing stays out, and says which", gone.contains("x.flac, y.wav"), gone)
                check("a manifest can't point outside its folder", out2.contains("outside"), out2)
                check("a manifest without records says so", empty.contains("records"), empty)
            }
            // Nothing we ship makes a sound of its own.
            let shipped = (fm.enumerator(at: ThemeStore.builtInFolder, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []).filter { !["larpdisc"].contains($0.pathExtension) }
            check("the app ships no audio files", shipped.isEmpty, shipped.map(\.lastPathComponent).joined(separator: " "))
            check("imported music finds a free deck", Booth.places(3, playing: [false, false]) == [0, 1, nil] && Booth.places(1, playing: [true, false]) == [1] && Booth.places(2, playing: [true, true]) == [nil, nil])
            check("recent files: newest first, no doubles", Booth.remember("b", in: ["a", "b"]) == ["b", "a"] && Booth.remember("x", in: (0..<12).map(String.init)).count == 10)
        }

        // Themes
        for name in ["hands", "Christmas", "takeover", "blast", "33", "studio", "kronberg", "riso", "acid", "pocket", "tomato", "oxblood", "bottle"] {
            var p: [String] = []
            let t = (try? ThemeStore.complete(ThemeStore.builtInFolder.appendingPathComponent(name + ".larpdisc"))).map { Theme($0, problems: &p) }
            check("theme \(name) is complete and clean", t != nil && p.isEmpty && t!.colors.count >= Theme.colorNames.count - 2 && t!.slots.count >= Theme.parts.count - 2
                  && Theme.settings.allSatisfy { s in ["record.xB", "record.yB", "title.xB", "title.yB", "colors.litA", "colors.litB"].contains(s.path) || s.path.hasPrefix("fonts.wordmark.") || Theme.value(t!.raw, s.path) != nil }, p.joined(separator: " "))
            if let t {      // what we save must read back the same
                var q: [String] = []; let again = (try? Theme.json(Data(Theme.write(t.raw).utf8))).map { Theme($0, problems: &q) }
                check("theme \(name) survives saving", again != nil && q.isEmpty && NSDictionary(dictionary: again!.raw).isEqual(to: t.raw))
            }
        }
        let tiny = theme("{ \"larpdisc\": 1, \"name\": \"Pink\", \"colors\": { \"a\": \"#f0a\", \"accent\": \"a\" }, }")
        check("five-line theme works", tiny.1.isEmpty && tiny.0?.name == "Pink" && tiny.0?.color("accent") == Theme.hex("#ff00aa") && tiny.0?.color("b") == theme("{ \"larpdisc\": 1 }").0?.color("b"))
        let typo = theme("{ larpdisc: 1, colors: { backgroud: '#fff', a: 'orangeish' }, keys: { style: 'cel', slant: 900 }, rows: { keysA: [['play', 'coo']] }, layout: { stage: [0, 0], fadr: [0,0,9,9] } }")
        check("typos are explained, not fatal", typo.0 != nil && typo.1.count == 7 && typo.1.contains { $0.contains("Did you mean \"background\"") } && typo.1.contains { $0.contains("Did you mean \"cue\"") }, "\n        " + typo.1.joined(separator: "\n        "))
        let pink = theme("{ \"larpdisc\": 1, \"colors\": { \"b\": \"#ff88bb\" } }").0
        check("a new deck colour lights up in that colour", pink?.lit(1) == Theme.hex("#ff88bb") && pink?.lit(0) == theme("{ \"larpdisc\": 1 }").0?.lit(0))
        check("Oxblood, Tomato and Bottle light deck B in its own colour", ThemeStore.builtInThemes().filter { ["Oxblood", "Tomato", "Bottle"].contains($0.name) }.allSatisfy { $0.lit(1) == $0.deck(1) })
        check("bad values fall back to Takeover's", typo.0?.w("keys.style") == "cell" && typo.0?.color("a") == theme("{ \"larpdisc\": 1 }").0?.color("a") && typo.0?.slots["stage"]?.frame.width == 1280 && typo.0?.n("keys.slant") == 45)
        for (what, bad) in [("not JSON", "hello"), ("a list", "[1]"), ("no version", "{}"), ("newer version", "{\"larpdisc\": 99}"), ("empty", "")] { check("refuses \(what)", theme(bad).0 == nil, theme(bad).1.first ?? "") }
        check("file names are safe", ThemeStore.fileName("../../etc/pass:wd") == "etcpasswd.larpdisc" && ThemeStore.fileName("///") == "Theme.larpdisc")
        check("a part can be hidden", theme("{\"larpdisc\":1,\"layout\":{\"rank\":null}}").0?.slots["rank"] == nil)
        do {    // the picture of your hand
            let trace = Trace(); var v = Deck.View(), clock = 100.0
            func hand(_ seconds: Double, _ speed: Double) { for _ in 0..<Int(seconds * 120) { clock += 1.0 / 120; v.position += speed / 120; trace.sample(v, at: clock) } }
            hand(0.5, 1); check("no line without a hand", trace.dots.isEmpty && trace.calm == 1)
            v.held = true; hand(0.2, 1); let up = trace.y
            check("pushing goes up and clears the name", up > 0.12 && trace.calm == 0, "y \(up)")
            hand(0.3, -1); check("pulling back goes down", trace.y < 0, "y \(trace.y)")
            let before = trace.y; v.position += 40; hand(0.05, 0); check("a jump in the song isn't a hand", abs(trace.y - before) < 0.05)
            v.sound = tone; hand(0.1, 1); let bright = trace.dots.last!; v.shut = true; hand(0.1, 1); let dark = trace.dots.last!; v.shut = false
            check("lights burn with the sound and go out with it", bright.loud > 0.2 && dark.loud == 0 && dark.along > bright.along + 20, "\(bright.loud), \(dark.loud)")
            v.held = false; hand(1.6, 1); check("letting go brings the name back", trace.calm == 1)
            hand(4, 1); check("the line is forgotten", trace.dots.isEmpty)
            let d = Deck(); d.load(tone); d.setPlaying(true); d.setMuted(true)
            for _ in 0..<40 { master.render([d], 128, &l, &r) }
            check("a muted deck leaves a gap in the line", d.view.shut); d.setMuted(false)
            for _ in 0..<40 { master.render([d], 128, &l, &r) }; check("and an open one doesn't", !d.view.shut)
            do {    // two hands on one trackpad
                var side: [String: Int] = [:], hands = [Hand(), Hand()], moved = [0.0, 0.0], held = [false, false]
                func finger(_ id: Int32, _ x: Float) -> Finger { Finger(id: id, x: x, y: 0.5) }
                for k in 0...20 {      // left hand goes right across the middle, right hand goes left
                    let d = Float(k) * 0.02, all = [finger(1, 0.2 + d), finger(2, 0.3 + d), finger(3, 0.7 - d), finger(4, 0.8 - d)]
                    for (i, mine) in Booth.halves(all, side: &side).enumerated() {
                        for m in hands[i].update(mine, width: 150, height: 100, at: Double(k) * 0.01) {
                            if case .hold(let on) = m { held[i] = on }; if case .drag(let mm) = m { moved[i] += mm }
                        }
                    }
                }
                check("two hands scratch one pad at once", held == [true, true] && moved[0] > 50 && moved[1] < -50, "\(moved)")
                let z = Booth(), before = UserDefaults.standard.object(forKey: "onePad"); defer { UserDefaults.standard.set(before, forKey: "onePad") }
                z.padCount = 2; z.usePads(one: true); let on = z.onePad; z.usePads(one: false); let off = !z.onePad && z.message == nil
                z.padCount = 1; z.usePads(one: false)
                check("the switch: one, two, and only one connected", on && off && z.onePad && z.message != nil, z.message ?? "")
                check("a lifted finger is forgotten", Booth.halves([finger(1, 0.9)], side: &side)[0].count == 1 && Booth.halves([], side: &side) .allSatisfy(\.isEmpty) && Booth.halves([finger(1, 0.9)], side: &side)[1].count == 1)
            }
            do {    // both titles, one size
                func fit(_ a: String?, _ b: String?) -> (size: CGFloat, words: [[String]]) { StageArt.titles([a, b], lines: 2, size: 60, rooms: [120, 120]) { CGFloat($0.count) * $1 } }
                let near = fit("叮当铃铛", "疯狂鹿"), long = fit("Jail", "Supercalifragilisticexpialidocious Song"), one = fit("Hey", nil)
                check("both titles share one size", near.size == 40 && near.words == [["叮当", "铃铛"], ["疯狂鹿"]], "\(near.size)")
                check("a long name can't make the other one tiny", long.size == 30 && long.words[0] == ["Jail"] && long.words[1][0] == "Sup…" && long.words[1].allSatisfy { CGFloat($0.count) * 30 <= 120 }, "\(long)")
                check("an empty deck doesn't count", one.size == 40 && one.words[1].isEmpty)
            }
            check("a set inside the app goes on once", ThemeStore.opening(last: "hands", carried: "Christmas", met: nil, month: 3) == "Christmas" && ThemeStore.opening(last: "hands", carried: "Christmas", met: "Christmas", month: 3) == "hands"
                && ThemeStore.opening(last: nil, carried: nil, met: nil, month: 12) == "Christmas" && ThemeStore.opening(last: nil, carried: nil, met: nil, month: 3) == "hands")
            check("only the two modes are on offer", Set(ThemeStore.modes) == ["hands", "Christmas"] && ThemeStore.modes.allSatisfy { m in ["\(m).larpdisc", "\(m).larpdiscpack"].contains { FileManager.default.fileExists(atPath: ThemeStore.builtInFolder.appendingPathComponent($0).path) } })
        }
        check("output is finite", finite)
        return ok
    }
}
