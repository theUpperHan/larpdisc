import AppKit
import AVFoundation
import CoreAudio
import SwiftUI

final class Booth: ObservableObject {
    @Published var live = false
    @Published var swapped = false
    @Published var fader = 0.5 { didSet { applyFader() } }
    /// Which deck follows the other's beat, or nil with auto sync off. The newest arrival follows.
    @Published var follower: Int? = 1
    @Published var padCount = 0
    /// Both hands on one trackpad, even when there are two. With only one connected it's always that way.
    @Published private(set) var wantsOne = UserDefaults.standard.bool(forKey: "onePad")
    var onePad: Bool { wantsOne || padCount == 1 }
    @Published var crate: [Sound] = Sounds.builtIns()
    @Published var message: String?
    @Published private(set) var recent = UserDefaults.standard.stringArray(forKey: "recent") ?? []
    /// Sharp: both decks stay full until the very edge, for cutting. Off: a smooth blend.
    @Published var sharp = false { didSet { applyFader() } }
    @Published var loopBeats = [4.0, 4.0]
    @Published var recordingSince: Date?
    /// First-run lesson. Moves on when the move is actually made.
    @Published var lesson = UserDefaults.standard.integer(forKey: "lesson")

    let decks = [Deck(), Deck()]
    var onNextTheme: (() -> Void)?
    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    private var packed: [Sound] = [], packTurn = 0     // records that came with the theme
    private let recorder = Recorder()
    private let hype = HypeMan()
    private var timer: Timer?
    private var demoTimer: Timer?
    private var syncTimer: Timer?
    private var traceTimer: Timer?
    let traces = [Trace(), Trace()]

    // Touch state: written on the multitouch thread, read by the UI.
    private let touchLock = NSLock()
    private var hands = [Hand(), Hand()]
    private var side: [String: Int] = [:]
    private var shown: [[Finger]] = [[], []]
    private var oneForTouch = UserDefaults.standard.bool(forKey: "onePad"), owner: Int?      // on one pad: whichever trackpad was touched first, until it's let go
    private var listening = false, swappedForTouch = false, didSweep = false
    private var didTap = false, didPad = false, didFade = false

    /// Finger travel that equals one second of record: a hand about 8 cm from the spindle at 33 rpm.
    private let millimetresPerSecond = 280.0

    init() {
        decks[0].load(crate[0]); decks[1].load(crate[2])
        applyFader()
    }

    func start() {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        let decks = self.decks, master = Master()
        let node = AVAudioSourceNode(format: format) { _, _, count, list in
            let out = UnsafeMutableAudioBufferListPointer(list)
            guard out.count == 2, let l = out[0].mData?.assumingMemoryBound(to: Float.self),
                  let r = out[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            master.render(decks, Int(count), l, r)
            return noErr
        }
        source = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        startAudio()
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.startAudio()   // headphones came or went
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.setLive(false)
        }
        Trackpads.shared.onFrame = { [weak self] in self?.touched($0, $1) }
        refreshPads()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refreshPads() }
        let sync = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.keepInSync(); self?.keepTime(); self?.teach() }
        RunLoop.main.add(sync, forMode: .common)
        syncTimer = sync
        let trace = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
            guard let self else { return }
            for i in 0...1 { self.traces[i].sample(self.decks[i].view, at: ProcessInfo.processInfo.systemUptime) }
        }
        RunLoop.main.add(trace, forMode: .common)
        traceTimer = trace
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] e in
            (self?.key(e) ?? false) ? nil : e
        }
        hype.say(["Fresh!", "Oh yeah!", "Larp Disc!", "I am a real DJ."].map { ($0, "") }) { [weak self] said in
            let lines = said.compactMap { $0 }
            if !lines.isEmpty { self?.crate.append(Sounds.kit("HYPE KIT", lines)) }
        }
    }

    /// Puts a pack's records at the front of the crate, or takes the last pack's away again.
    /// Whatever is playing keeps playing.
    func use(pack folder: URL?, _ raw: [String: Any]) {
        packTurn += 1; let turn = packTurn
        let old = packed; packed = []
        crate.removeAll { s in old.contains { $0 === s } }
        func idle(_ i: Int) -> Bool { let v = decks[i].view; return !v.playing && !v.held && !live }
        for i in 0...1 where idle(i) && old.contains(where: { $0 === decks[i].view.sound }) { put(crate[i == 0 ? 0 : 2], on: i) }
        guard let folder else { return }
        let before = decks.map { $0.view.sound }                          // a song you load meanwhile stays on
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let found = Pack.records(raw, in: folder)
            DispatchQueue.main.async {
                guard let self, self.packTurn == turn else { return }
                self.packed = found.sounds
                self.crate.insert(contentsOf: found.sounds, at: 0)
                for (i, name) in found.start.prefix(2).enumerated() where idle(i) && self.decks[i].view.sound === before[i] { if let s = found.sounds.first(where: { $0.name == name }) { self.put(s, on: i) } }
                if !found.problems.isEmpty { self.message = found.problems.joined(separator: "  ") }
            }
        }
    }

    /// Your own sound on a pad. Kits only: on a song, pads are places in the song.
    func choosePad(_ deck: Int, _ i: Int) {
        guard let kit = decks[deck].view.sound, i < kit.parts.count else { message = "Put a kit on this deck first. On a song, pads are spots in the song."; return }
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.audio]
        guard panel.runModal() == .OK, let url = panel.url, let s = try? Sounds.load(url, search: false) else { return }
        let name = url.deletingPathExtension().lastPathComponent, short = Array(s.left.prefix(Int(12 * sampleRate)))
        var parts = kit.parts; parts[i] = Sound(name: String(name.prefix(16)), left: short, hits: [])
        let new = Sounds.kit(kit.name, parts, levels: kit.levels)
        if let at = crate.firstIndex(where: { $0 === kit }) { crate[at] = new }
        if let at = packed.firstIndex(where: { $0 === kit }) { packed[at] = new }
        put(new, on: deck)
    }

    private func startAudio() {
        // Small hardware buffer: the sound has to stick to the finger.
        if let unit = engine.outputNode.audioUnit {
            var device = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
            AudioUnitGetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device, &size)
            var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyBufferFrameSize,
                mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var frames: UInt32 = 128
            AudioObjectSetPropertyData(device, &address, 0, nil, 4, &frames)
        }
        do { try engine.start() } catch { message = "No audio output: \(error.localizedDescription)" }
    }

    private func refreshPads() {
        if Trackpads.shared.refresh() { clearTouches() }
        let n = Trackpads.shared.pads.count
        if n != padCount { padCount = n }
    }

    // MARK: Hands

    private func touched(_ pad: Pad, _ fingers: [Finger]) {
        touchLock.lock(); defer { touchLock.unlock() }
        guard listening else { return }
        let pads = Trackpads.shared.pads
        let padIndex = pads.firstIndex { $0 === pad } ?? 0
        guard padIndex < 2 else { return }
        let single = pads.count == 1 || oneForTouch
        if single, pads.count > 1 {
            if owner == nil, !fingers.isEmpty { owner = padIndex }
            guard owner == padIndex else { return }
            if fingers.isEmpty { owner = nil }
        }
        let halves = single ? Booth.halves(fingers, side: &side) : [fingers, fingers]
        let now = ProcessInfo.processInfo.systemUptime
        for half in 0...1 {
            if !single && padIndex != half { continue }
            let mine = halves[half]
            let deck = swappedForTouch ? 1 - half : half
            for move in hands[half].update(mine, width: pad.width, height: pad.height, at: now) {
                switch move {
                case .hold(let on): decks[deck].hold(on)
                case .drag(let mm): decks[deck].move(seconds: mm / millimetresPerSecond)
                case .sweep(let v): decks[deck].setSweep(v); if v != 0 { didSweep = true }
                case .tap(let n): DispatchQueue.main.async { n == 1 ? self.tapped(deck) : self.decks[deck].goToCue() }
                }
            }
            // Half a trackpad fills a whole one on screen.
            shown[deck] = single ? mine.map { Finger(id: $0.id, x: min(1, max(0, $0.x * 2 - Float(half))), y: $0.y) } : mine
        }
    }
    /// One trackpad, two hands: the left half is deck A, the right half deck B. A finger belongs to the half it landed on
    /// until it lifts, so a long scratch can cross the middle.
    static func halves(_ fingers: [Finger], side: inout [String: Int]) -> [[Finger]] {
        let ids = Set(fingers.map { "f\($0.id)" }); side = side.filter { ids.contains($0.key) }
        for f in fingers where side["f\(f.id)"] == nil { side["f\(f.id)"] = f.x < 0.5 ? 0 : 1 }
        return [0, 1].map { half in fingers.filter { side["f\($0.id)"] == half } }
    }
    func usePads(one: Bool) {
        if !one, padCount == 1 { flash("Connect a second trackpad to use two.") }
        guard one != wantsOne else { return }
        wantsOne = one; UserDefaults.standard.set(one, forKey: "onePad"); clearTouches()
    }
    /// Taking a picture or filming: whatever gets typed meanwhile isn't meant for us.
    var posing = false
    /// For pictures: the look of one pad, without changing what you chose.
    func pretendOnePad() { wantsOne = true }
    private func flash(_ said: String, for seconds: Double = 4) {
        message = said; DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in if self?.message == said { self?.message = nil } }
    }

    func fingers(_ deck: Int) -> [Finger] { touchLock.withLock { shown[deck] } }

    private func clearTouches() {
        touchLock.withLock { hands = [Hand(), Hand()]; side = [:]; shown = [[], []]; swappedForTouch = swapped; oneForTouch = wantsOne; owner = nil }
        decks.forEach { $0.hold(false); $0.setSweep(0) }
    }

    /// Live: the cursor is parked and hidden so the trackpads are nothing but records.
    func setLive(_ on: Bool) {
        guard on != live else { return }
        live = on
        touchLock.withLock { listening = on }
        clearTouches()
        if on {
            if let w = NSApp.keyWindow, let screen = NSScreen.screens.first {
                CGWarpMouseCursorPosition(CGPoint(x: w.frame.midX, y: screen.frame.maxY - w.frame.midY))
            }
            CGAssociateMouseAndMouseCursorPosition(0); NSCursor.hide()
            // Asks macOS to keep Mission Control and app switching out of the set.
            NSApp.presentationOptions = [.hideDock, .hideMenuBar, .disableProcessSwitching]
            if !decks.contains(where: { $0.view.playing }) { togglePlay(0) }
        } else {
            CGAssociateMouseAndMouseCursorPosition(1); NSCursor.unhide()
            NSApp.presentationOptions = []
            decks.forEach { $0.setMuted(false); $0.setEcho(false) }   // their key-up may never arrive
        }
    }

    private func tapped(_ deck: Int) { didTap = true; togglePlay(deck) }

    // MARK: First lesson

    static let lessons = [
        "Two fingers on the right trackpad. Scratch it.",
        "Tap with one finger to stop and start a record.",
        "Slide one finger sideways. That's the filter.",
        "Hit 7 8 9 0 for noises.",
        "← → decides who's louder.",
    ]
    private func teach() {
        guard live, lesson < Booth.lessons.count else { return }
        let done = [decks.reduce(0) { $0 + $1.view.reversals } >= 4, didTap, touchLock.withLock { didSweep }, didPad, didFade][lesson]
        guard done else { return }
        lesson += 1
        UserDefaults.standard.set(lesson, forKey: "lesson")
        didTap = false; didPad = false; didFade = false; touchLock.withLock { didSweep = false }
        if lesson == Booth.lessons.count {
            message = "That's it. You're a DJ now."
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in self?.message = nil }
        }
    }

    // MARK: Controls

    func togglePlay(_ deck: Int) {
        let on = !decks[deck].view.playing
        if on { arrive(deck) }
        decks[deck].setPlaying(on)
        if on { keepInSync(jump: true) }
    }

    /// A deck that joins while the other one is playing matches it, never the other way round.
    private func arrive(_ deck: Int) {
        guard follower != nil, decks[1 - deck].view.playing else { return }
        if follower != deck { follower = deck; decks.forEach { $0.setNudge(0) } }
    }

    func toggleSync(_ deck: Int) {
        follower = follower == deck ? nil : deck
        decks.forEach { $0.setNudge(0) }
        keepInSync(jump: true)
    }
    func toggleAutoSync() { toggleSync(follower ?? (decks[1].view.playing && !decks[0].view.playing ? 0 : 1)) }

    /// While synced the two tempos move together, whichever one is touched.
    func setTempo(_ deck: Int, _ value: Double) {
        var deck = deck, value = value
        if follower == deck, decks[1 - deck].view.playing, decks.allSatisfy({ $0.view.sound?.beat != nil }) {
            value = decks[1 - deck].view.tempo * value / decks[deck].view.tempo
            deck = 1 - deck
        }
        decks[deck].setTempo(min(1.3, max(0.7, value)))
        keepInSync()
    }

    /// "B follows A", or why not.
    var syncStatus: String {
        guard let f = follower else { return "Sync off" }
        let v = decks.map(\.view), names = ["A", "B"]
        if let i = v.firstIndex(where: { $0.sound?.beat == nil }) { return "\(names[i]) has no beat" }
        if !v[1 - f].playing { return "Next one matches" }
        return "\(names[f]) follows \(names[1 - f])"
    }

    private func keepInSync(jump: Bool = false) {
        guard let f = follower else { return }
        Sync.tick(leader: decks[1 - f], follower: decks[f], jump: jump)
    }

    /// Echo and chop follow the music, using the other deck's beat when this one has none.
    private func keepTime() {
        let v = decks.map(\.view)
        let bpm = v.map { d in d.sound?.beat.map { $0.bpm * d.tempo } }
        for i in 0...1 {
            let b = bpm[i] ?? bpm[1 - i] ?? 120
            decks[i].setClock(echoSeconds: 45 / b, chopHz: b / 15)
        }
    }

    /// How loud each deck is at a fader position.
    static func levels(_ x: Double, sharp: Bool) -> (a: Double, b: Double) {
        let edge = sharp ? 0.08 : 0.5
        return (min(1, (1 - x) / edge), min(1, x / edge))
    }
    private func applyFader() {
        let l = Booth.levels(fader, sharp: sharp)
        decks[0].setLevel(Float(l.a)); decks[1].setLevel(Float(l.b))
    }

    func pad(_ deck: Int, _ i: Int) { didPad = true; decks[deck].pad(i) }

    func toggleLoop(_ deck: Int) { decks[deck].setLoop(beats: decks[deck].view.loop == nil ? loopBeats[deck] : nil) }

    func resizeLoop(_ deck: Int, by factor: Double) {
        loopBeats[deck] = min(16, max(0.25, loopBeats[deck] * factor))
        if decks[deck].view.loop != nil { decks[deck].setLoop(beats: loopBeats[deck]) }
    }

    func nextCut(_ deck: Int) { decks[deck].setCut(Cut(rawValue: (decks[deck].view.cut.rawValue + 1) % Cut.allCases.count)!) }

    func put(_ sound: Sound, on deck: Int) {
        arrive(deck)
        decks[deck].load(sound)
        keepInSync(jump: true)
    }
    func nextRecord(_ deck: Int) { put(crate[((crate.firstIndex { $0 === decks[deck].view.sound } ?? -1) + 1) % crate.count], on: deck) }

    func toggleRecording() {
        if recordingSince != nil {
            recordingSince = nil
            source?.removeTap(onBus: 0)
            recorder.finish { [weak self] url in
                self?.message = url.map { "Saved \($0.lastPathComponent) in Music > LarpDisc" } ?? "Nothing was recorded."
                if let url, self?.live == false { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
            return
        }
        guard let source else { return }
        do {
            try recorder.begin(source.outputFormat(forBus: 0))
            source.installTap(onBus: 0, bufferSize: 4096, format: nil) { [recorder] buffer, _ in recorder.write(buffer) }
            recordingSince = Date(); message = nil
        } catch { message = "Can't record: \(error.localizedDescription)" }
    }

    /// Into the crate, and onto a deck if there's one for it.
    func load(_ url: URL, deck: Int?) {
        message = "Loading \(url.lastPathComponent)…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try Sounds.load(url) }
            DispatchQueue.main.async {
                switch result {
                case .success(let s):
                    self?.crate.append(s); if let deck { self?.put(s, on: deck) }; self?.message = nil
                    guard let self else { return }
                    self.recent = Booth.remember(url.path, in: self.recent); UserDefaults.standard.set(self.recent, forKey: "recent")
                case .failure: self?.message = "Can't read \(url.lastPathComponent). Copy-protected files won't work."
                }
            }
        }
    }

    func swapSides() { swapped.toggle(); clearTouches() }

    /// A song or a theme, from wherever: dropped, double-clicked or passed at launch.
    func open(_ url: URL, deck: Int, themes: ThemeStore) {
        if url.hasDirectoryPath || (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true, !["larpdiscpack", "djlarpack"].contains(url.pathExtension.lowercased()) {
            let got = themes.bring(folder: url)
            if let said = got.said { flash(said, for: 8) }
            return bring(got.songs)
        }
        guard ["larpdisc", "larpdiscpack", "djlarp", "djlarpack"].contains(url.pathExtension.lowercased()) else { return load(url, deck: deck) }
        let said = themes.bring(url)
        message = said
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in if self?.message == said { self?.message = nil } }
    }

    func pickFile(deck: Int) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]; panel.message = "FLAC, WAV, MP3, M4A or AIFF, for the \(deck == 0 ? "left" : "right") record"
        if panel.runModal() == .OK, let url = panel.url { load(url, deck: deck) }
    }
    /// Your own music, as many files as you like. The first two go on the decks, the rest wait in the crate.
    func importMusic() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]; panel.allowsMultipleSelection = true
        panel.message = "Pick your own music: FLAC, WAV, MP3, M4A or AIFF"; panel.prompt = "Import"
        if panel.runModal() == .OK { bring(panel.urls) }
    }
    /// A folder with a manifest, or just a folder of songs.
    func importFolder(_ themes: ThemeStore) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false; panel.canChooseDirectories = true
        panel.message = "Pick a folder. With a manifest.json inside, the whole set comes in at once."; panel.prompt = "Import"
        if panel.runModal() == .OK, let url = panel.url { open(url, deck: 0, themes: themes) }
    }
    /// Decks that are playing keep playing. One file goes to whichever deck is free.
    static func places(_ count: Int, playing: [Bool]) -> [Int?] {
        let free = [0, 1].filter { !playing[$0] }
        return (0..<count).map { $0 < free.count ? free[$0] : nil }
    }
    func bring(_ urls: [URL]) {
        let places = Booth.places(urls.count, playing: decks.map { $0.view.playing || $0.view.held })
        for (url, deck) in zip(urls, places) { load(url, deck: deck) }
    }
    /// The last few files you brought in, newest first.
    static func remember(_ path: String, in list: [String]) -> [String] { Array(([path] + list.filter { $0 != path }).prefix(10)) }

    /// Keys by position on the keyboard. Left hand runs deck A, right hand mirrors it on deck B.
    private func key(_ e: NSEvent) -> Bool {
        if posing { return true }
        let down = e.type == .keyDown, first = down && !e.isARepeat
        if e.modifierFlags.contains(.command) {
            guard e.keyCode == 15 else { return false }                    // command-R
            if first { toggleRecording() }
            return true
        }
        let shift = e.modifierFlags.contains(.shift)
        func deck(_ a: UInt16, _ b: UInt16) -> Int? { e.keyCode == a ? 0 : e.keyCode == b ? 1 : nil }

        // Held keys
        if let d = deck(6, 44) { decks[d].setMuted(down); return true }     // Z /
        if let d = deck(8, 46) { decks[d].setEcho(down); return true }      // C M
        // Repeating keys
        if let d = deck(15, 32) { if down { setTempo(d, decks[d].view.tempo + 0.005) }; return true }   // R U
        if let d = deck(3, 38) { if down { setTempo(d, decks[d].view.tempo - 0.005) }; return true }    // F J
        switch e.keyCode {
        case 123: if down { fader = max(0, fader - 0.05); didFade = true }; return true    // left
        case 124: if down { fader = min(1, fader + 0.05); didFade = true }; return true    // right
        case 125: if down { fader = 0.5 }; return true                                     // down
        case 53 where !live: return false                                                  // esc
        default: break
        }
        // Single presses
        let actions: [UInt16: () -> Void] = [
            36: { self.setLive(!self.live) }, 53: { self.setLive(false) },
            12: { self.togglePlay(0) }, 35: { self.togglePlay(1) },                        // Q P
            13: { shift ? self.decks[0].setCue() : self.decks[0].goToCue() },              // W
            31: { shift ? self.decks[1].setCue() : self.decks[1].goToCue() },              // O
            14: { self.toggleSync(0) }, 34: { self.toggleSync(1) },                        // E I
            2: { shift ? self.resizeLoop(0, by: 0.5) : self.toggleLoop(0) },               // D
            40: { shift ? self.resizeLoop(1, by: 0.5) : self.toggleLoop(1) },              // K
            7: { self.nextCut(0) }, 47: { self.nextCut(1) },                               // X .
            17: { self.decks[0].setSlip(!self.decks[0].view.slip) },                       // T
            16: { self.decks[1].setSlip(!self.decks[1].view.slip) },                       // Y
            5: { self.decks[0].setKeyLock(!self.decks[0].view.keyLock) },                  // G
            4: { self.decks[1].setKeyLock(!self.decks[1].view.keyLock) },                  // H
            11: { self.toggleAutoSync() },                                                 // B
            9: { self.sharp.toggle() },                                                    // V
            37: { self.usePads(one: !self.onePad) },                                       // L
            1: { self.swapSides() },                                                       // S
            45: { self.onNextTheme?() },                                                   // N
            23: { self.nextRecord(0) }, 22: { self.nextRecord(1) },                        // 5 6
        ]
        if let act = actions[e.keyCode] { if first { act() }; return true }
        if let i = [18, 19, 20, 21, 26, 28, 25, 29].firstIndex(of: Int(e.keyCode)) {        // 1-4, 7-0
            if first { shift ? decks[i / 4].clearPad(i % 4) : pad(i / 4, i % 4) }
            return true
        }
        return false
    }

    func silence() { engine.mainMixerNode.outputVolume = 0 }

    // MARK: The film

    /// `--film folder`: plays a written set with two ghost hands and saves its sound to the folder. A window recorder does the picture.
    /// Silent in the room.
    func film(_ set: FilmSet, into folder: URL, done: @escaping () -> Void) {
        silence()
        guard let source, let beat = decks[0].view.sound?.beat else { return done() }
        let format = source.outputFormat(forBus: 0), queue = DispatchQueue(label: "film"); var began = false
        guard let file = try? AVAudioFile(forWriting: folder.appendingPathComponent("sound.wav"), settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: format.sampleRate, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16]) else { return done() }
        source.installTap(onBus: 0, bufferSize: 1024, format: nil) { b, when in
            queue.async {
                if !began { began = true; try? "\(AVAudioTime.seconds(forHostTime: when.hostTime))".write(to: folder.appendingPathComponent("start.txt"), atomically: true, encoding: .utf8) }
                try? file.write(from: b)
            }
        }
        let run = FilmRun(set, self), t0 = ProcessInfo.processInfo.systemUptime + 0.6, spb = 60 / set.bpm; var over = false
        run.show = { [weak self] d, f in self?.touchLock.withLock { self?.shown[d] = f } }
        demoTimer = Timer.scheduledTimer(withTimeInterval: 0.002, repeats: true) { timer in
            guard !over else { return }
            let b = (ProcessInfo.processInfo.systemUptime - t0) / spb
            if b >= -0.5 { run.step(b) }
            guard b >= set.beats else { return }
            over = true; timer.invalidate(); source.removeTap(onBus: 0); queue.async { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: done) }
        }
    }
    /// The same set without a window or a clock, as fast as it renders. `only` leaves one deck in the mix, everything else being equal.
    func filmSound(_ set: FilmSet, only: Int? = nil) -> (l: [Float], r: [Float]) {
        let run = FilmRun(set, self), master = Master(), block = 96, spb = 60 / set.bpm, total = Int(set.beats * spb * sampleRate) / block
        var l = [Float](repeating: 0, count: total * block), r = l, silent = [Float](repeating: 0, count: block), quiet = silent
        for i in 0..<total {
            run.step(Double(i * block) / sampleRate / spb)
            if i % 16 == 0 { keepInSync(); keepTime() }
            l.withUnsafeMutableBufferPointer { l in r.withUnsafeMutableBufferPointer { r in
                if let only {
                    for d in decks { d.makeRoom = decks.contains { $0 !== d && $0.talking } && !d.talking }
                    decks[only].render(block, l.baseAddress! + i * block, r.baseAddress! + i * block)
                    silent.withUnsafeMutableBufferPointer { a in quiet.withUnsafeMutableBufferPointer { b in decks[1 - only].render(block, a.baseAddress!, b.baseAddress!) } }
                } else { master.render(decks, block, l.baseAddress! + i * block, r.baseAddress! + i * block) }
            } }
        }
        return (l, r)
    }

    /// Ghost hands, for checking the app without touching anything.
    func demo(both: Bool = false, chop: Bool = false) {
        togglePlay(0)
        var t = 0.0, x = 0.0, x0 = 0.0
        decks[1].hold(true)
        if both { decks[0].hold(true); if chop { decks[0].setCut(.chop) } }
        demoTimer = Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { [weak self] _ in
            guard let self else { return }
            t += 0.01
            let next = 0.17 * (1 - cos(2 * .pi * 2.6 * t))
            self.decks[1].move(seconds: next - x); x = next
            self.touchLock.withLock { self.shown[1] = [Finger(id: 1, x: 0.4 + Float(x), y: 0.62), Finger(id: 2, x: 0.52 + Float(x), y: 0.68)] }
            guard both else { return }
            let other = 0.13 * (1 - cos(2 * .pi * 1.3 * t)) + 0.05 * sin(2 * .pi * 3.9 * t)
            self.decks[0].move(seconds: other - x0); x0 = other
            self.touchLock.withLock { self.shown[0] = [Finger(id: 1, x: 0.38, y: 0.42 + Float(x0)), Finger(id: 2, x: 0.5, y: 0.48 + Float(x0))] }
        }
    }
}

/// Writes the mix to an .m4a in ~/Music/LarpDisc.
final class Recorder {
    private let queue = DispatchQueue(label: "recorder")
    private var file: AVAudioFile?

    func begin(_ format: AVAudioFormat) throws {
        let folder = FileManager.default.urls(for: .musicDirectory, in: .userDomainMask)[0].appendingPathComponent("LarpDisc")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = DateFormatter(); stamp.locale = Locale(identifier: "en_US_POSIX"); stamp.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let url = folder.appendingPathComponent("LarpDisc \(stamp.string(from: Date())).m4a")
        let file = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000,
        ])
        queue.sync { self.file = file }
    }
    func write(_ buffer: AVAudioPCMBuffer) { queue.async { try? self.file?.write(from: buffer) } }
    func finish(_ done: @escaping (URL?) -> Void) {
        queue.async {
            let url = self.file.flatMap { $0.length > 0 ? $0.url : nil }
            self.file = nil      // closes it
            DispatchQueue.main.async { done(url) }
        }
    }
}
