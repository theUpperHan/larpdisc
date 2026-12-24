import AppKit
import AVFoundation
import CoreAudio
import SwiftUI

final class Booth: ObservableObject {
    @Published var live = false
    @Published var swapped = false
    @Published var fader = 0.5 { didSet { applyFader() } }
    /// Which deck follows the other's beat. On by default, so mixes just line up.
    @Published var follower: Int? = 1
    @Published var padCount = 0
    @Published var crate: [Sound] = Sounds.builtIns()
    @Published var message: String?

    let decks = [Deck(), Deck()]
    private let engine = AVAudioEngine()
    private let hype = HypeMan()
    private var timer: Timer?
    private var demoTimer: Timer?
    private var syncTimer: Timer?

    // Touch state: written on the multitouch thread, read by the UI.
    private let touchLock = NSLock()
    private var hands = [Hand(), Hand()]
    private var side: [String: Int] = [:]
    private var shown: [[Finger]] = [[], []]
    private var listening = false, swappedForTouch = false

    /// Finger travel that equals one second of record: a hand about 8 cm from the spindle at 33 rpm.
    private let millimetresPerSecond = 280.0

    init() {
        decks[0].load(crate[0]); decks[1].load(crate[1])
        applyFader()
    }

    func start() {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        let decks = self.decks
        let node = AVAudioSourceNode(format: format) { _, _, count, list in
            let out = UnsafeMutableAudioBufferListPointer(list)
            guard out.count == 2, let l = out[0].mData?.assumingMemoryBound(to: Float.self),
                  let r = out[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            Booth.mix(decks, Int(count), l, r)
            return noErr
        }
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
        let sync = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.keepInSync() }
        RunLoop.main.add(sync, forMode: .common)
        syncTimer = sync
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] e in
            (self?.key(e) ?? false) ? nil : e
        }
        hype.say("I am a real DJ.", name: "I AM A REAL DJ") { [weak self] in self?.crate.append($0) }
    }

    static func mix(_ decks: [Deck], _ n: Int, _ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>) {
        l.update(repeating: 0, count: n); r.update(repeating: 0, count: n)
        for d in decks { d.render(n, l, r) }
        for i in 0..<n { l[i] = tanh(l[i]); r[i] = tanh(r[i]) }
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
        let single = pads.count == 1
        let now = ProcessInfo.processInfo.systemUptime
        for half in 0...1 {
            if !single && padIndex != half { continue }
            // One trackpad: left half is deck A, right half deck B, decided where a finger lands.
            let mine = single ? fingers.filter { f in
                let k = "f\(f.id)"
                if side[k] == nil { side[k] = f.x < 0.5 ? 0 : 1 }
                return side[k] == half
            } : fingers
            let deck = swappedForTouch ? 1 - half : half
            for move in hands[half].update(mine, width: pad.width, height: pad.height, at: now) {
                switch move {
                case .hold(let on): decks[deck].hold(on)
                case .drag(let mm): decks[deck].move(seconds: mm / millimetresPerSecond)
                case .tap(let n): DispatchQueue.main.async { n == 1 ? self.togglePlay(deck) : self.decks[deck].goToCue() }
                }
            }
            shown[deck] = mine
        }
        if single {
            let ids = Set(fingers.map { "f\($0.id)" })
            side = side.filter { ids.contains($0.key) }
        }
    }

    func fingers(_ deck: Int) -> [Finger] { touchLock.withLock { shown[deck] } }

    private func clearTouches() {
        touchLock.withLock { hands = [Hand(), Hand()]; side = [:]; shown = [[], []]; swappedForTouch = swapped }
        decks.forEach { $0.hold(false) }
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
        }
    }

    // MARK: Controls

    func togglePlay(_ deck: Int) {
        let on = !decks[deck].view.playing
        decks[deck].setPlaying(on)
        if on { keepInSync(jump: follower == deck) }
    }

    func toggleSync(_ deck: Int) {
        follower = follower == deck ? nil : deck
        decks.forEach { $0.setNudge(0) }
        keepInSync(jump: true)
    }

    /// Setting a tempo by hand takes that deck out of sync.
    func setTempo(_ deck: Int, _ value: Double) {
        if follower == deck, decks.allSatisfy({ $0.view.sound?.beat != nil }) { follower = nil; decks[deck].setNudge(0) }
        decks[deck].setTempo(min(1.3, max(0.7, value)))
    }

    private func keepInSync(jump: Bool = false) {
        guard let f = follower else { return }
        Sync.tick(leader: decks[1 - f], follower: decks[f], jump: jump)
    }

    private func applyFader() {
        decks[0].setLevel(Float(min(1, (1 - fader) * 2)))
        decks[1].setLevel(Float(min(1, fader * 2)))
    }

    func load(_ url: URL, deck: Int) {
        message = "Loading \(url.lastPathComponent)…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try Sounds.load(url) }
            DispatchQueue.main.async {
                switch result {
                case .success(let s): self?.decks[deck].load(s); self?.message = nil
                case .failure: self?.message = "Can't read \(url.lastPathComponent). Copy-protected files won't work."
                }
            }
        }
    }

    func pickFile(deck: Int) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        if panel.runModal() == .OK, let url = panel.url { load(url, deck: deck) }
    }

    private func key(_ e: NSEvent) -> Bool {
        if e.modifierFlags.contains(.command) { return false }
        let down = e.type == .keyDown
        switch e.keyCode {
        case 6: decks[0].setMuted(down); return true                       // Z
        case 44: decks[1].setMuted(down); return true                      // /
        case 123: if down { fader = max(0, fader - 0.05) }; return true    // left
        case 124: if down { fader = min(1, fader + 0.05) }; return true    // right
        case 125: if down { fader = 0.5 }; return true                     // down
        case 15, 3, 32, 38:                                                // R F, U J
            let deck = e.keyCode == 15 || e.keyCode == 3 ? 0 : 1
            let step = e.keyCode == 15 || e.keyCode == 32 ? 0.005 : -0.005
            if down { setTempo(deck, decks[deck].view.tempo + step) }
            return true
        default: break
        }
        guard down, !e.isARepeat else { return [36, 53, 49, 12, 35, 13, 31, 14, 34, 1].contains(e.keyCode) }
        let shift = e.modifierFlags.contains(.shift)
        switch e.keyCode {
        case 36: setLive(!live)                                            // return
        case 53: if !live { return false }; setLive(false)                 // esc
        case 12: togglePlay(0)                                             // Q
        case 35: togglePlay(1)                                             // P
        case 13: shift ? decks[0].setCue() : decks[0].goToCue()            // W
        case 31: shift ? decks[1].setCue() : decks[1].goToCue()            // O
        case 14: toggleSync(0)                                             // E
        case 34: toggleSync(1)                                             // I
        case 1: swapped.toggle(); clearTouches()                           // S
        default:
            guard let c = e.charactersIgnoringModifiers, let n = Int(c) else { return false }
            let i = n == 0 ? 9 : n - 1                    // 1-5 deck A, 6-0 deck B
            if i % 5 < crate.count { decks[i / 5].load(crate[i % 5]) }
        }
        return true
    }

    func silence() { engine.mainMixerNode.outputVolume = 0 }

    /// Ghost hands, for checking the app without touching anything.
    func demo() {
        togglePlay(0)
        var t = 0.0, x = 0.0
        decks[1].hold(true)
        demoTimer = Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { [weak self] _ in
            guard let self else { return }
            t += 0.01
            let next = 0.17 * (1 - cos(2 * .pi * 2.6 * t))
            self.decks[1].move(seconds: next - x); x = next
            self.touchLock.withLock { self.shown[1] = [Finger(id: 1, x: 0.4 + Float(x), y: 0.62), Finger(id: 2, x: 0.52 + Float(x), y: 0.68)] }
        }
    }
}
