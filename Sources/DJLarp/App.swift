import AppKit
import SwiftUI

@main
struct Main {
    static func main() {
        if CommandLine.arguments.contains("--selftest") { exit(SelfTest.run() ? 0 : 1) }
        DJLarpApp.main()
    }
}

struct DJLarpApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    var body: some Scene {
        Window("DJ LARP", id: "booth") {
            Stage(booth: delegate.booth).frame(minWidth: 960, minHeight: 740)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1200, height: 800)
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    let booth = Booth()
    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.regular); NSApp.activate()
        booth.start()
        let args = CommandLine.arguments
        // `open "build/DJ LARP.app" --args a.flac b.flac` starts with those on decks A and B.
        for (deck, path) in args.dropFirst().filter({ $0.hasPrefix("/") && !$0.hasSuffix(".png") }).prefix(2).enumerated() {
            booth.load(URL(fileURLWithPath: path), deck: deck)
        }
        if args.contains("--demo") { booth.demo() }
        if let i = args.firstIndex(of: "--shot"), i + 1 < args.count { shoot(args[i + 1]) }
    }
    /// `--demo --shot out.png`: silent, saves a picture of the window, quits.
    private func shoot(_ path: String) {
        booth.silence()
        NSApp.windows.first { $0.isVisible }?.level = .floating   // covered windows stop animating
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            guard let v = NSApp.windows.first(where: { $0.isVisible })?.contentView,
                  let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { exit(1) }
            v.cacheDisplay(in: v.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            print("visible:", v.window?.occlusionState.contains(.visible) ?? false, "scratches:", self.booth.decks[1].view.reversals, "pads:", self.booth.padCount, "message:", self.booth.message ?? "none", "decks:", self.booth.decks.map { $0.view.sound?.name ?? "-" })
            NSApp.terminate(nil)
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ n: Notification) { booth.setLive(false) }
}

/// Runs the record physics offline, with no sound or trackpad.
enum SelfTest {
    static func run() -> Bool {
        var ok = true
        func check(_ name: String, _ pass: Bool, _ note: String = "") {
            print(pass ? "ok   " : "FAIL ", name, note); if !pass { ok = false }
        }
        let deck = Deck(); deck.load(Sounds.ahh())
        var l = [Float](repeating: 0, count: 128), r = l, peak: Float = 0, finite = true
        func run(_ seconds: Double, _ each: () -> Void = {}) {
            peak = 0
            for _ in 0..<Int(seconds * sampleRate / 128) {
                each(); Booth.mix([deck], 128, &l, &r)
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
                  String(format: "%.2fs", Double(s?.left.count ?? 0) / sampleRate))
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
                Booth.mix([a, b], 128, &l, &r)
                if i % 12 == 0 { Sync.tick(leader: a, follower: b) }
            }
        }
        both(1.3); b.setPlaying(true); Sync.tick(leader: a, follower: b, jump: true); both(6)
        let gap = Sync.plan(leader: a.view, follower: b.view)!.behind
        check("sync locks the beats", abs(gap) < 0.01 && abs(b.view.tempo - 124 / 98.5) < 0.005, String(format: "%.1f ms apart, tempo %.3f", gap * 1000, b.view.tempo))
        b.hold(true); both(0.4); b.hold(false); both(9)
        check("sync recovers after a scratch", abs(Sync.plan(leader: a.view, follower: b.view)!.behind) < 0.01)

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
        check("one finger can't scratch", play([(1, 0.2), (1, 0.5), (0, 0)]).isEmpty)
        let scratch = play([(1, 0.2), (2, 0.2), (2, 0.3), (1, 0.4), (0, 0)])
        check("two fingers scratch", scratch.contains(.hold(true)) && scratch.last == .hold(false) && abs(drags(scratch) - 20) < 0.01)
        check("four fingers are ignored", play([(4, 0.2), (4, 0.6), (2, 0.8), (0, 0)]).isEmpty)
        check("output is finite", finite)
        return ok
    }
}
