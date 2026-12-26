import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The themes on offer, the one on screen, and the folder they live in.
final class ThemeStore: ObservableObject {
    struct Entry: Identifiable {
        let id: String, name: String, url: URL, builtIn: Bool
        /// The folder, when this theme brings sounds along.
        var pack: URL? { Pack.themeNames.contains(url.lastPathComponent) ? url.deletingLastPathComponent() : nil }
    }
    /// Called with the pack folder and its file whenever a theme goes on. Nil for a theme without sounds.
    var onPack: ((URL?, [String: Any]) -> Void)? { didSet { tellPack() } }
    private func tellPack() {
        guard let e = entry else { return }
        onPack?(e.pack, e.pack == nil ? [:] : (try? Theme.json(Data(contentsOf: e.url))) ?? [:])
    }

    @Published private(set) var theme: Theme
    @Published private(set) var entries: [Entry] = []
    @Published private(set) var problems: [String] = []
    @Published private(set) var current = "takeover"
    @Published private(set) var edited = false
    @Published var arranging = false
    private var stamp: Date?
    private var watcher: Timer?
    private var undo: [[String: Any]] = []

    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("LarpDisc/Themes")
    static var builtInFolder: URL {
        let bundled = Bundle.main.resourceURL?.appendingPathComponent("Themes")
        if let bundled, FileManager.default.fileExists(atPath: bundled.path) { return bundled }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("themes")
    }

    /// Brings along what the app kept under its old name: settings, installed themes and recordings.
    static func moveIn(home: URL = FileManager.default.homeDirectoryForCurrentUser, from old: UserDefaults? = UserDefaults(suiteName: "com.theupperhan.djlarp"), to new: UserDefaults = .standard) {
        let fm = FileManager.default
        for place in ["Library/Application Support", "Music"] {
            let before = home.appendingPathComponent(place + "/DJ LARP"), after = home.appendingPathComponent(place + "/LarpDisc")
            if fm.fileExists(atPath: before.path), !fm.fileExists(atPath: after.path) { try? fm.moveItem(at: before, to: after) }
        }
        for key in ["theme", "lesson"] where new.object(forKey: key) == nil { if let v = old?.object(forKey: key) { new.set(v, forKey: key) } }
    }

    init() {
        ThemeStore.moveIn()
        var ignored: [String] = []
        theme = Theme((try? ThemeStore.complete(ThemeStore.builtInFolder.appendingPathComponent("takeover.larpdisc"))) ?? [:], problems: &ignored)
        scan()
        let own = UserDefaults.standard, carried = entries.first { $0.builtIn && $0.pack != nil }?.id
        show(ThemeStore.opening(last: own.string(forKey: "theme"), carried: carried, met: own.string(forKey: "met"), month: Calendar.current.component(.month, from: Date())))
        if let carried { own.set(carried, forKey: "met") }
        // Saving in a text editor shows up here within a second.
        watcher = Timer.scheduledTimer(withTimeInterval: 0.7, repeats: true) { [weak self] _ in self?.check() }
    }

    /// What's on at launch: whatever you had last. A copy of the app that carries a set starts with it, once.
    static func opening(last: String?, carried: String?, met: String?, month: Int) -> String {
        if let carried, carried != met { return carried }
        return last ?? (month == 12 ? "Christmas" : "hands")
    }

    /// Reads a file and fills in what it leaves out from its base, Takeover unless it says otherwise.
    static func complete(_ url: URL, depth: Int = 0) throws -> [String: Any] {
        guard depth < 5 else { throw Theme.Problem("These themes are based on each other in a circle.") }
        let own = try Theme.json(Data(contentsOf: url))
        let isRoot = url.lastPathComponent == "takeover.larpdisc" && url.deletingLastPathComponent().path == builtInFolder.path
        if isRoot { return own }
        let base = own["base"] as? String ?? "takeover"
        guard let found = find(base, not: url) else { throw Theme.Problem("It builds on a theme called \"\(base)\", which isn't here.") }
        // Looks are inherited, sounds are not: their files live in the other pack.
        return layer(try complete(found, depth: depth + 1).filter { $0.key != "records" && $0.key != "start" }, own)
    }
    /// A theme that picks its own deck colour doesn't want the brighter version of somebody else's.
    static func layer(_ base: [String: Any], _ own: [String: Any]) -> [String: Any] {
        var base = base, colors = base["colors"] as? [String: Any] ?? [:]; let mine = own["colors"] as? [String: Any] ?? [:]
        for (deck, lit) in [("a", "litA"), ("b", "litB")] where mine[deck] != nil && mine[lit] == nil { colors[lit] = nil }
        base["colors"] = colors
        return Theme.merge(base, own)
    }
    private static func find(_ name: String, not me: URL) -> URL? {
        for dir in [builtInFolder, folder] {
            for f in files(dir) where f.path != me.path {
                if stem(f).lowercased() == name.lowercased() { return f }
                if let n = (try? Theme.json(Data(contentsOf: f)))?["name"] as? String, n.lowercased() == name.lowercased() { return f }
            }
        }
        return nil
    }
    private static func files(_ dir: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .compactMap { u -> URL? in
                switch u.pathExtension.lowercased() {
                case "larpdisc", "djlarp": return u
                case "larpdiscpack", "djlarpack": return Pack.theme(in: u)
                default: return nil
                }
            }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// "Christmas" for both Christmas.larpdisc and Christmas.larpdiscpack/theme.larpdisc
    private static func stem(_ url: URL) -> String {
        (Pack.themeNames.contains(url.lastPathComponent) ? url.deletingLastPathComponent() : url).deletingPathExtension().lastPathComponent
    }

    static func builtInThemes() -> [Theme] { files(builtInFolder).compactMap { u in var p: [String] = []; return (try? complete(u)).map { Theme($0, problems: &p) } } }

    static let modes = ["hands", "Christmas"]
    func scan() {
        let order = ThemeStore.modes
        // Two modes for now. The other built-in looks stay in the folder, to build on, until they come back as packs.
        entries = [(ThemeStore.builtInFolder, true), (ThemeStore.folder, false)].flatMap { dir, builtIn in
            ThemeStore.files(dir).map { url in
                let stem = ThemeStore.stem(url)
                let name = (try? Theme.json(Data(contentsOf: url)))?["name"] as? String ?? stem
                return Entry(id: builtIn ? stem : "user/" + stem, name: name, url: url, builtIn: builtIn)
            }.filter { !builtIn || ThemeStore.modes.contains($0.id) }.sorted { (order.firstIndex(of: $0.id) ?? 99) < (order.firstIndex(of: $1.id) ?? 99) }
        }
    }
    var entry: Entry? { entries.first { $0.id == current } }

    func show(_ id: String) {
        guard let e = entries.first(where: { $0.id == id }) ?? entries.first else { return }
        do {
            var found: [String] = []
            let t = Theme(try ThemeStore.complete(e.url), problems: &found)
            let same = current == e.id && onPack != nil && stamp == modified(e.url)
            theme = t; problems = found; current = e.id; edited = false; undo = []
            stamp = modified(e.url)
            UserDefaults.standard.set(e.id, forKey: "theme")
            if !same { tellPack() }
        } catch { problems = ["\(e.name): \(error.localizedDescription)"]; stamp = modified(e.url) }
    }
    func next() {
        guard let i = entries.firstIndex(where: { $0.id == current }) else { return }
        show(entries[(i + 1) % entries.count].id)
    }

    private func modified(_ u: URL) -> Date? { try? FileManager.default.attributesOfItem(atPath: u.path)[.modificationDate] as? Date }
    private func check() {
        guard let e = entry, !e.builtIn, !edited, let m = modified(e.url), m != stamp else { return }
        scan(); show(e.id)
    }

    // MARK: Bringing files in

    /// A whole folder: with a manifest it goes on as a set, look and sounds together. Without one, its songs come back to be loaded.
    /// Importing a set again replaces the old copy, which goes to the Trash.
    func bring(folder url: URL) -> (said: String?, songs: [URL]) {
        do {
            switch try Pack.look(in: url) {
            case .nothing: return ("No manifest and no music in \(url.lastPathComponent).", [])
            case .songs(let songs): return (nil, songs)
            case .set(let raw, let from):
                let name = raw["name"] as? String ?? url.lastPathComponent, fm = FileManager.default
                try fm.createDirectory(at: ThemeStore.folder, withIntermediateDirectories: true)
                let to = ThemeStore.folder.appendingPathComponent(ThemeStore.fileName(name, "larpdiscpack")), fresh = ThemeStore.folder.appendingPathComponent(".\(UUID().uuidString).larpdiscpack")
                try Pack.install(from, to: fresh)
                do {
                    if fm.fileExists(atPath: to.path) { try fm.trashItem(at: to, resultingItemURL: nil) }
                    try fm.moveItem(at: fresh, to: to)
                } catch { try? fm.removeItem(at: fresh); throw error }
                scan(); current = ""; show("user/" + to.deletingPathExtension().lastPathComponent)
                let n = (raw["records"] as? [Any])?.count ?? 0
                return (problems.isEmpty ? "\(name) is in: \(n) record\(n == 1 ? "" : "s"), everything there." : problems.joined(separator: "  "), [])
            }
        } catch { return ("\(url.lastPathComponent): \(error.localizedDescription)", []) }
    }

    /// Checks a theme, copies it into the themes folder and puts it on. Themes hold settings only: nothing in one can run.
    @discardableResult func bring(_ url: URL) -> String {
        do {
            if ["larpdiscpack", "djlarpack"].contains(url.pathExtension.lowercased()) {
                guard let theme = Pack.theme(in: url) else { throw Theme.Problem("There's no theme inside.") }
                let own = try Theme.json(Data(contentsOf: theme)), name = own["name"] as? String ?? "Pack"
                try FileManager.default.createDirectory(at: ThemeStore.folder, withIntermediateDirectories: true)
                var to = url
                if url.standardizedFileURL.deletingLastPathComponent().path != ThemeStore.folder.standardizedFileURL.path {
                    to = ThemeStore.free(ThemeStore.folder.appendingPathComponent(ThemeStore.fileName(name, "larpdiscpack")))
                    try Pack.install(url, to: to)
                }
                scan(); show("user/" + to.deletingPathExtension().lastPathComponent)
                return "\(name) is on, sounds and all."
            }
            let data = try Data(contentsOf: url)
            let own = try Theme.json(data)
            _ = try ThemeStore.complete(url)
            try FileManager.default.createDirectory(at: ThemeStore.folder, withIntermediateDirectories: true)
            var to = ThemeStore.folder.appendingPathComponent(ThemeStore.fileName(own["name"] as? String ?? url.deletingPathExtension().lastPathComponent))
            if url.standardizedFileURL.deletingLastPathComponent().path == ThemeStore.folder.standardizedFileURL.path { to = url }
            else if (try? Data(contentsOf: to)) != data { to = ThemeStore.free(to); try data.write(to: to) }
            scan(); show("user/" + to.deletingPathExtension().lastPathComponent)
            let name = own["name"] as? String ?? "theme"
            return problems.isEmpty ? "\(name) is on." : "\(name) is on, with \(problems.count) thing\(problems.count == 1 ? "" : "s") to fix. See Theme > Edit."
        } catch {
            return "\(url.lastPathComponent): \(error.localizedDescription)"
        }
    }
    static func fileName(_ s: String, _ kind: String = "larpdisc") -> String {
        let safe = String(s.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || " -_".unicodeScalars.contains($0) }.map(Character.init)).trimmingCharacters(in: .whitespaces)
        return (safe.isEmpty ? "Theme" : String(safe.prefix(50))) + ".\(kind)"
    }
    static func free(_ url: URL) -> URL {
        var u = url, n = 2
        while FileManager.default.fileExists(atPath: u.path) {
            u = url.deletingLastPathComponent().appendingPathComponent("\(url.deletingPathExtension().lastPathComponent) \(n).\(url.pathExtension)"); n += 1
        }
        return u
    }
    func choose() -> String? {
        let p = NSOpenPanel()
        p.allowedContentTypes = [UTType(filenameExtension: "larpdisc") ?? .json, UTType(filenameExtension: "larpdiscpack") ?? .package]
        return p.runModal() == .OK ? p.url.map { bring($0) } : nil
    }

    // MARK: Editing

    func change(_ path: String, _ value: Any, keepUndo: Bool = true) {
        if keepUndo { undo.append(theme.raw); if undo.count > 200 { undo.removeFirst() } }
        apply(Theme.set(theme.raw, path.split(separator: "."), value))
    }
    private func apply(_ raw: [String: Any]) {
        var found: [String] = []
        theme = Theme(raw, problems: &found); problems = found; edited = true
    }
    func undoChange() { if let last = undo.popLast() { apply(last) } }
    var canUndo: Bool { !undo.isEmpty }

    /// Moves one part on the 1280 by 860 sheet.
    func place(_ part: String, _ r: CGRect, keepUndo: Bool) {
        let old = Theme.value(theme.raw, "layout.\(part)")
        let frame = [r.minX, r.minY, r.width, r.height].map { Int($0.rounded()) }
        if var o = old as? [String: Any] { o["frame"] = frame; change("layout.\(part)", o, keepUndo: keepUndo) }
        else { change("layout.\(part)", frame, keepUndo: keepUndo) }
    }

    /// Saves over your own theme. A built-in one becomes a new copy.
    func save(as name: String? = nil) throws {
        try FileManager.default.createDirectory(at: ThemeStore.folder, withIntermediateDirectories: true)
        var raw = theme.raw; raw["larpdisc"] = Theme.version; raw["djlarp"] = nil; raw["base"] = nil
        var url = entry?.url
        if name != nil || entry?.builtIn != false {
            let wanted = name ?? "My \(theme.name)"
            raw["name"] = wanted
            url = ThemeStore.free(ThemeStore.folder.appendingPathComponent(ThemeStore.fileName(wanted, entry?.pack == nil ? "larpdisc" : "larpdiscpack")))
            if let pack = entry?.pack, let to = url { try Pack.install(pack, to: to); url = to.appendingPathComponent("theme.larpdisc") }
        }
        guard let url else { return }
        try Theme.write(raw).write(to: url, atomically: true, encoding: .utf8)
        scan(); show("user/" + ThemeStore.stem(url))
    }
    func revert() { show(current) }
    func reveal() {
        try? FileManager.default.createDirectory(at: ThemeStore.folder, withIntermediateDirectories: true)
        if let e = entry, !e.builtIn { NSWorkspace.shared.activateFileViewerSelecting([e.pack ?? e.url]) } else { NSWorkspace.shared.open(ThemeStore.folder) }
    }
    func openInEditor() {
        guard let e = entry, !e.builtIn else { return }
        NSWorkspace.shared.open([e.url], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"), configuration: NSWorkspace.OpenConfiguration())
    }
}
