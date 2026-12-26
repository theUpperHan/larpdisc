import Foundation

/// The records a pack brings along: a list in its theme file, pointing at sound files next to it.
enum Pack {
    static let themeNames = ["theme.larpdisc", "theme.djlarp"]      // the second is from when the app was DJ LARP
    static func theme(in folder: URL) -> URL? { themeNames.map { folder.appendingPathComponent($0) }.first { FileManager.default.fileExists(atPath: $0.path) } }
    static let limit = 300_000_000        // bytes, for the whole folder

    static let manifests = ["manifest.json", "metadata.json"]
    static let audio = ["flac", "wav", "mp3", "m4a", "aac", "aif", "aiff", "caf"]

    /// What somebody's folder turns out to be.
    enum Found { case set([String: Any], URL), songs([URL]), nothing }
    /// A manifest or a theme makes it a set. Without one it's just songs. A folder inside a folder, as zips like to do, is fine too.
    static func look(in folder: URL, deeper: Bool = true) throws -> Found {
        if let raw = try read(folder) { return .set(raw, folder) }
        let inside = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        let songs = inside.filter { audio.contains($0.pathExtension.lowercased()) }
        if !songs.isEmpty { return .songs(songs) }
        let folders = inside.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true && $0.lastPathComponent != "__MACOSX" }
        return deeper && folders.count == 1 ? try look(in: folders[0], deeper: false) : .nothing
    }
    /// The settings of a set: a full theme, or the short manifest filled in. Nil when there's neither.
    static func read(_ folder: URL) throws -> [String: Any]? {
        if let t = theme(in: folder) { return try Theme.json(Data(contentsOf: t)) }
        guard let m = manifests.map({ folder.appendingPathComponent($0) }).first(where: { FileManager.default.fileExists(atPath: $0.path) }) else { return nil }
        let any: Any
        do { any = try JSONSerialization.jsonObject(with: Data(contentsOf: m), options: [.json5Allowed]) }
        catch { throw Theme.Problem("Can't read \(m.lastPathComponent): \((error as NSError).userInfo["NSDebugDescription"] as? String ?? "not valid JSON")") }
        guard var raw = any as? [String: Any], let list = raw["records"] as? [Any], !list.isEmpty else { throw Theme.Problem("\(m.lastPathComponent) needs a \"records\" list with at least one record.") }
        // "song.flac" on its own is short for a record named after its file.
        func full(_ v: Any) -> [String: Any]? {
            if let f = v as? String { return ["name": ((f as NSString).lastPathComponent as NSString).deletingPathExtension, "file": f] }
            guard var d = v as? [String: Any] else { return nil }
            if let pads = d["pads"] as? [Any] { d["pads"] = pads.compactMap(full) }
            return d
        }
        let records = list.compactMap(full)
        raw["records"] = records; raw["larpdisc"] = 1
        raw["name"] = raw["name"] as? String ?? folder.lastPathComponent
        raw["base"] = raw["base"] as? String ?? raw["look"] as? String ?? "hands"; raw["look"] = nil
        if raw["start"] as? [String] == nil { raw["start"] = records.prefix(2).compactMap { $0["name"] as? String } }
        return raw
    }

    /// A sound file inside the pack. Anything that points outside is refused.
    private static func file(_ name: String, in folder: URL) throws -> URL {
        let root = folder.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        let url = folder.appendingPathComponent(name).resolvingSymlinksInPath().standardizedFileURL
        guard !name.hasPrefix("/"), url.path.hasPrefix(root) else { throw Theme.Problem("\(name) is outside the pack.") }
        guard FileManager.default.fileExists(atPath: url.path) else { throw Theme.Problem("\(name) is missing.") }
        return url
    }

    /// Builds every record. One bad file costs one record or pad, not the pack.
    static func records(_ raw: [String: Any], in folder: URL) -> (sounds: [Sound], start: [String], problems: [String]) {
        var out: [Sound] = [], problems: [String] = []
        func number(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
        for item in (raw["records"] as? [[String: Any]] ?? []).prefix(64) {
            let name = String((item["name"] as? String ?? "Untitled").prefix(40)), loud = item["loud"] as? Bool ?? false
            let pads = (item["pads"] as? [[String: Any]] ?? []).prefix(4)
            func label(_ p: [String: Any]) -> String { String((p["name"] as? String ?? "Pad").prefix(16)) }
            if let path = item["file"] as? String {
                do {
                    let s = try Sounds.load(file(path, in: folder), search: item["bpm"] == nil)
                    let beat = number(item["bpm"]).flatMap { $0 >= 30 && $0 <= 300 ? Beat(bpm: $0, offset: number(item["first"]) ?? 0) : nil } ?? s.beat
                    let spots = pads.map { max(0, min(s.seconds, number($0["at"]) ?? 0)) }
                    out.append(Sound(name: name, left: s.left, right: s.right, beat: beat, padNames: pads.map(label), cues: spots.isEmpty ? nil : spots, loud: loud))
                } catch { problems.append("\(name): \((error as? Theme.Problem)?.errorDescription ?? "can't play \(path)")") }
            } else {
                var parts: [Sound] = [], levels: [Float] = []
                for p in pads {
                    guard let path = p["file"] as? String else { problems.append("\(name): \(label(p)) needs a \"file\"."); continue }
                    do {
                        parts.append(Sound(name: label(p), left: try Sounds.load(file(path, in: folder), search: false).left, hits: []))
                        levels.append(Float(max(0.05, min(1, number(p["level"]) ?? 0.95))))
                    } catch { problems.append("\(name): \((error as? Theme.Problem)?.errorDescription ?? "can't play \(path)")") }
                }
                if !parts.isEmpty { out.append(Sounds.kit(name, parts, levels: levels, loud: loud)) }
            }
        }
        return (out, raw["start"] as? [String] ?? [], problems)
    }

    /// Copies a pack somebody sent us: the theme and the sounds it lists, and nothing else.
    static func install(_ from: URL, to: URL) throws {
        guard let raw = try read(from) else { throw Theme.Problem("There's no theme inside.") }
        let fm = FileManager.default
        var names = Set<String>(), size = 0
        for r in raw["records"] as? [[String: Any]] ?? [] {
            if let f = r["file"] as? String { names.insert(f) }
            for p in r["pads"] as? [[String: Any]] ?? [] { if let f = p["file"] as? String { names.insert(f) } }
        }
        // All of it or none of it. Say everything that's missing at once.
        let gone = names.filter { !$0.hasPrefix("/") && !$0.contains("..") && !fm.fileExists(atPath: from.appendingPathComponent($0).path) }.sorted()
        guard gone.isEmpty else { throw Theme.Problem("Not in the folder: \(gone.prefix(4).joined(separator: ", "))\(gone.count > 4 ? " and \(gone.count - 4) more" : ""). Nothing was imported.") }
        let files = try names.map { ($0, try file($0, in: from)) }
        for (_, u) in files { size += (try fm.attributesOfItem(atPath: u.path)[.size] as? Int) ?? 0 }
        guard size < limit else { throw Theme.Problem("That pack is too big.") }
        let draft = to.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString)")
        do {
            try fm.createDirectory(at: draft, withIntermediateDirectories: true)
            let settings = draft.appendingPathComponent("theme.larpdisc")
            if let theme = theme(in: from) { try fm.copyItem(at: theme, to: settings) }
            else { try JSONSerialization.data(withJSONObject: raw, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]).write(to: settings) }
            for (n, u) in files {
                let t = draft.appendingPathComponent(n)
                try fm.createDirectory(at: t.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.copyItem(at: u, to: t)
            }
            try fm.moveItem(at: draft, to: to)
        } catch { try? fm.removeItem(at: draft); throw error }
    }
}
