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
            Stage(booth: delegate.booth).frame(minWidth: 960, minHeight: 680)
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
        deck.toggleMotor(); run(1.5)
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
        check("output is finite", finite)
        return ok
    }
}
