import Foundation

/// The records a pack brings along: a list in its theme file, pointing at sound files next to it.
enum Pack {
    static let themeNames = ["theme.larpdisc", "theme.djlarp"]      // the second is from when the app was DJ LARP
    static func theme(in folder: URL) -> URL? { themeNames.map { folder.appendingPathComponent($0) }.first { FileManager.default.fileExists(atPath: $0.path) } }
    static let limit = 300_000_000        // bytes, for the whole folder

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
        guard let theme = theme(in: from) else { throw Theme.Problem("There's no theme inside.") }
        let raw = try Theme.json(Data(contentsOf: theme)), fm = FileManager.default
        var names = Set<String>(), size = 0
        for r in raw["records"] as? [[String: Any]] ?? [] {
            if let f = r["file"] as? String { names.insert(f) }
            for p in r["pads"] as? [[String: Any]] ?? [] { if let f = p["file"] as? String { names.insert(f) } }
        }
        let files = try names.map { ($0, try file($0, in: from)) }
        for (_, u) in files { size += (try fm.attributesOfItem(atPath: u.path)[.size] as? Int) ?? 0 }
        guard size < limit else { throw Theme.Problem("That pack is too big.") }
        let draft = to.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString)")
        do {
            try fm.createDirectory(at: draft, withIntermediateDirectories: true)
            try fm.copyItem(at: theme, to: draft.appendingPathComponent("theme.larpdisc"))
            for (n, u) in files {
                let t = draft.appendingPathComponent(n)
                try fm.createDirectory(at: t.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.copyItem(at: u, to: t)
            }
            try fm.moveItem(at: draft, to: to)
        } catch { try? fm.removeItem(at: draft); throw error }
    }
}
