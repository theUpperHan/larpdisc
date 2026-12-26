import AppKit
import AVFoundation
import SwiftUI

@main
struct Main {
    static func main() {
        if let i = CommandLine.arguments.firstIndex(of: "--make-christmas"), i + 1 < CommandLine.arguments.count { Export.run(to: CommandLine.arguments[i + 1]) }
        if let i = CommandLine.arguments.firstIndex(of: "--film-sound"), i + 2 < CommandLine.arguments.count { Export.film(to: CommandLine.arguments[i + 1], CommandLine.arguments[i + 2], with: CommandLine.arguments.last!) }
        if let i = CommandLine.arguments.firstIndex(of: "--beat"), i + 1 < CommandLine.arguments.count { print((try? Sounds.load(URL(fileURLWithPath: CommandLine.arguments[i + 1])))?.beat.map { "\($0.bpm) \($0.offset)" } ?? "none"); exit(0) }
        if CommandLine.arguments.contains("--selftest") { exit(SelfTest.run() ? 0 : 1) }
        LarpDiscApp.main()
    }
}

struct LarpDiscApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    var body: some Scene {
        Window("LarpDisc", id: "booth") {
            Stage(booth: delegate.booth, themes: delegate.themes).frame(minWidth: 1000, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 860)
        .commands { ThemeMenu(themes: delegate.themes, booth: delegate.booth); MusicMenu(booth: delegate.booth, themes: delegate.themes) }

        Window("Theme", id: "theme") { ThemeEditor(themes: delegate.themes) }
            .defaultSize(width: 420, height: 760)
            .defaultPosition(.trailing)
    }
}

struct ThemeMenu: Commands {
    @ObservedObject var themes: ThemeStore
    let booth: Booth
    @Environment(\.openWindow) private var openWindow
    var body: some Commands {
        CommandMenu("Theme") {
            ForEach(themes.entries) { e in
                Toggle(e.name, isOn: Binding(get: { themes.current == e.id }, set: { _ in themes.show(e.id) }))
            }
            Divider()
            Button("Next (N)") { themes.next() }
            Button("Import…") { if let said = themes.choose() { booth.message = said } }
            Button("Edit…") { openWindow(id: "theme") }.keyboardShortcut("e")
            Button("Show themes folder") { themes.reveal() }
        }
    }
}

/// Help: LarpDisc comes without songs, so the first thing anyone needs is a way to put their own in.
struct MusicMenu: Commands {
    @ObservedObject var booth: Booth
    let themes: ThemeStore
    var body: some Commands {
        CommandGroup(replacing: .help) {
            Button("Import Your Music…") { booth.importMusic() }.keyboardShortcut("o")
            Button("Import a Folder…") { booth.importFolder(themes) }.keyboardShortcut("o", modifiers: [.command, .shift])
            Divider()
            Button("Import to Left Deck…") { booth.pickFile(deck: 0) }
            Button("Import to Right Deck…") { booth.pickFile(deck: 1) }
            Menu("Recent") {
                ForEach(booth.recent.filter { FileManager.default.fileExists(atPath: $0) }, id: \.self) { path in
                    Button((path as NSString).lastPathComponent) { booth.bring([URL(fileURLWithPath: path)]) }
                }
            }.disabled(booth.recent.isEmpty)
        }
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    let booth = Booth(), themes = ThemeStore()
    private var opened = 0
    func application(_ app: NSApplication, open urls: [URL]) {
        for u in urls { booth.open(u, deck: opened % 2, themes: themes); if u.pathExtension.lowercased() != "larpdisc" { opened += 1 } }
    }
    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.regular); NSApp.activate()
        booth.start()
        booth.onNextTheme = { [themes] in themes.next() }
        themes.onPack = { [booth] in booth.use(pack: $0, $1) }
        let args = CommandLine.arguments
        // `open "build/LarpDisc.app" --args a.flac b.flac` starts with those on decks A and B.
        for (deck, path) in args.dropFirst().filter({ $0.hasPrefix("/") && !$0.hasSuffix(".png") && !args.contains("--film") }).prefix(2).enumerated() {
            booth.open(URL(fileURLWithPath: path), deck: deck, themes: themes)
        }
        if args.contains("--demo") { DispatchQueue.main.asyncAfter(deadline: .now() + (args.contains("--both") ? 1.5 : 0)) { self.booth.demo(both: args.contains("--both"), chop: args.contains("--chop")) } }   // both hands wait for a pack's records
        if let i = args.firstIndex(of: "--film"), i + 1 < args.count { film(into: URL(fileURLWithPath: args[i + 1]), args) }
        if let i = args.firstIndex(of: "--shot"), i + 1 < args.count { shoot(args[i + 1]) }
    }
    /// `--film folder jingle` or `--film folder carol song.flac`. Doesn't touch the theme you had on.
    private func film(into folder: URL, _ args: [String]) {
        let mine = UserDefaults.standard.string(forKey: "theme"), jingle = args.contains("jingle"); themes.show(jingle ? "Christmas" : "hands")
        if let mine { UserDefaults.standard.set(mine, forKey: "theme") }
        let pack = Workshop.folder.appendingPathComponent(jingle ? "packs/Jingle.larpdiscpack" : "packs/Carol.larpdiscpack")
        guard let raw = try? Theme.json(Data(contentsOf: pack.appendingPathComponent("theme.larpdisc"))) else { print("No pack at", pack.path); exit(1) }
        booth.use(pack: pack, raw)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [booth] in      // the records need a moment
            if !jingle, let song = args.last, let s = try? Sounds.load(URL(fileURLWithPath: song)) { booth.put(s, on: 1) }
            guard let w = NSApp.windows.first(where: { $0.isVisible && $0.title == "LarpDisc" }), let screen = w.screen?.visibleFrame else { exit(1) }
            w.level = .floating; let h = min(screen.height, 1_032), size = NSSize(width: h * 1_280 / 860, height: h)
            w.setFrame(NSRect(x: screen.midX - size.width / 2, y: screen.midY - h / 2, width: size.width, height: h), display: true)
            booth.posing = true; booth.live = true; print("window", w.windowNumber); fflush(stdout)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { booth.film(jingle ? .jingle() : .carol(), into: folder) { NSApp.terminate(nil) } }
        }
    }
    /// `--demo --shot out.png`: silent, saves a picture of the window, quits.
    private func shoot(_ path: String) {
        booth.silence(); booth.posing = true
        if let i = CommandLine.arguments.firstIndex(of: "--theme") { themes.show(CommandLine.arguments[i + 1]) }
        NSApp.windows.first { $0.isVisible }?.level = .floating   // covered windows stop animating
        if CommandLine.arguments.contains("--one-pad") { booth.pretendOnePad() }
        if CommandLine.arguments.contains("--live-look") { booth.live = true }   // the look only, cursor untouched
        if CommandLine.arguments.contains("--editor") {
            themes.arranging = true
            if let m = NSApp.mainMenu?.items.first(where: { $0.title == "Theme" })?.submenu, let i = m.items.firstIndex(where: { $0.title == "Edit…" }) { m.performActionForItem(at: i) }
        }
        let recording = CommandLine.arguments.contains("--rec")
        if recording { booth.toggleRecording() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            func save(_ title: String, _ path: String) -> NSView? {
                guard let v = NSApp.windows.first(where: { $0.isVisible && $0.title == title })?.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return nil }
                v.cacheDisplay(in: v.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                return v
            }
            _ = save("Theme", path + ".editor.png")
            guard let v = save("LarpDisc", path) else { exit(1) }
            print("visible:", v.window?.occlusionState.contains(.visible) ?? false, "scratches:", self.booth.decks[1].view.reversals, "pads:", self.booth.padCount, "theme:", self.themes.theme.name, self.themes.problems, "message:", self.booth.message ?? "none", "decks:", self.booth.decks.map { $0.view.sound?.name ?? "-" })
            guard recording else { return NSApp.terminate(nil) }
            self.booth.toggleRecording()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { print(self.booth.message ?? "no message"); NSApp.terminate(nil) }
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ n: Notification) { booth.setLive(false) }
}

/// Where our own recordings and packs live: on this Mac, never in the repo. Everything here works without them.
enum Workshop {
    static let folder = ProcessInfo.processInfo.environment["LARPDISC_WORKSHOP"].map { URL(fileURLWithPath: $0) }
        ?? FileManager.default.urls(for: .musicDirectory, in: .userDomainMask)[0].appendingPathComponent("LarpDisc/Private")
}

/// `--make-christmas folder`: builds the sound files for our Christmas pack. The app itself never does this.
enum Export {
    /// `--film-sound folder jingle` or `--film-sound folder carol song.flac`: the mix, and each deck on its own.
    static func film(to folder: String, _ name: String, with song: String) -> Never {
        let jingle = name == "jingle", pack = Workshop.folder.appendingPathComponent(jingle ? "packs/Jingle.larpdiscpack" : "packs/Carol.larpdiscpack")
        guard let raw = try? Theme.json(Data(contentsOf: pack.appendingPathComponent("theme.larpdisc"))) else { exit(1) }
        let own = Pack.records(raw, in: pack).sounds, other = jingle ? own[1] : try! Sounds.load(URL(fileURLWithPath: song))
        for only in [nil, 0, 1] as [Int?] {
            let booth = Booth(); booth.put(own[0], on: 0); booth.put(other, on: 1)
            let (l, r) = booth.filmSound(jingle ? .jingle() : .carol(), only: only)
            write(l, r, to: URL(fileURLWithPath: folder).appendingPathComponent("\(name)-\(only.map { ["a", "b"][$0] } ?? "mix").wav"))
        }
        exit(0)
    }
    /// One channel to a file: .m4a, .flac or .wav, going by its name.
    static func one(_ x: [Float], to url: URL) {
        let kind = ["m4a": kAudioFormatMPEG4AAC, "flac": kAudioFormatFLAC][url.pathExtension] ?? kAudioFormatLinearPCM
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!, buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(x.count))!
        buffer.frameLength = buffer.frameCapacity
        x.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: x.count) }
        try? AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kind, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 1]).write(from: buffer)
    }
    private static func write(_ l: [Float], _ r: [Float], to url: URL) {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!, buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(l.count))!
        buffer.frameLength = buffer.frameCapacity
        for (c, side) in [l, r].enumerated() { side.withUnsafeBufferPointer { buffer.floatChannelData![c].update(from: $0.baseAddress!, count: side.count) } }
        try? AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16]).write(from: buffer)
    }
    static func run(to folder: String) -> Never {
        let hype = HypeMan(), out = URL(fileURLWithPath: folder)
        func save(_ s: Sound?, _ name: String, stereo: Bool = false) {
            guard let s else { print("skipped", name); return }
            let song = stereo, url = out.appendingPathComponent(name + (song ? ".wav" : ".flac")), channels = stereo ? 2 : 1
            do {
                let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: AVAudioChannelCount(channels))!
                let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: song ? kAudioFormatLinearPCM : kAudioFormatFLAC, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: channels, AVLinearPCMBitDepthKey: 16])
                let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(s.left.count))!
                buffer.frameLength = buffer.frameCapacity
                for (c, side) in [s.left, s.right].prefix(channels).enumerated() { side.withUnsafeBufferPointer { buffer.floatChannelData![c].update(from: $0.baseAddress!, count: side.count) } }
                try file.write(from: buffer)
                print("wrote", url.lastPathComponent, String(format: "%.1fs", s.seconds))
            } catch { print("failed", url.path, error.localizedDescription) }
        }
        hype.say(Jingle.shouts + [("Ho! Ho! Ho!", ""), ("Merry Larpmas!", "")]) { said in
            let n = Jingle.shouts.count
            save(Jingle.rage(voices: Jingle.voices(said)), "jingle-rage", stereo: true)
            save(Jingle.record(), "jingle-bap", stereo: true)
            save(Carol.record(), "carol-of-the-bells", stereo: true)
            func pad(_ x: [Float]?, _ name: String, _ loudness: Double = -10) { save(x.flatMap { $0.isEmpty ? nil : Sound(name: name, left: Moxing.louder($0, to: loudness), hits: []) }, name) }
            pad(Moxing.deer(said[15]?.left), "deer", -10); pad(said[6]?.left, "zouni"); pad(Moxing.lulu(), "lulu", -10)
            pad(Moxing.carol(notes: 6)?.left, "haha-short"); pad(Moxing.carol()?.left, "haha-carol"); pad(Moxing.bag()?.left, "laugh-bag"); pad(Moxing.clownRun()?.left, "clown"); pad(Moxing.ancestor()?.left, "laugh-1897")
            pad(Jingle.sleighBells().left, "sleigh-bells", -12); pad(Jingle.chime().left, "chime", -12); let mark = Moxing.tag(tail: 3); pad(zip(mark.l, mark.r).map { ($0 + $1) / 2 }, "tag"); pad(said[n]?.left, "ho-ho-ho"); pad(said[n + 1]?.left, "merry-larpmas")
            exit(0)
        }
        RunLoop.main.run(); exit(1)
    }
}
