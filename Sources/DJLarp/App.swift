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
            Stage(booth: delegate.booth).frame(minWidth: 1100, minHeight: 780)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 860)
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
        if CommandLine.arguments.contains("--live-look") { booth.live = true }   // the look only, cursor untouched
        let recording = CommandLine.arguments.contains("--rec")
        if recording { booth.toggleRecording() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            guard let v = NSApp.windows.first(where: { $0.isVisible })?.contentView,
                  let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { exit(1) }
            v.cacheDisplay(in: v.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            print("visible:", v.window?.occlusionState.contains(.visible) ?? false, "scratches:", self.booth.decks[1].view.reversals, "pads:", self.booth.padCount, "message:", self.booth.message ?? "none", "decks:", self.booth.decks.map { $0.view.sound?.name ?? "-" })
            guard recording else { return NSApp.terminate(nil) }
            self.booth.toggleRecording()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { print(self.booth.message ?? "no message"); NSApp.terminate(nil) }
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ n: Notification) { booth.setLive(false) }
}
