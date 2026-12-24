import SwiftUI

/// Everything a .larpdisc file can set, in one table. It checks files, fills the editor and is what THEMES.md describes.
enum Kind {
    case color, font, line, flag
    case number(ClosedRange<Double>)
    case choice([String])
}
struct Setting { let path: String, kind: Kind, label: String }

struct Slot: Equatable {
    var frame: CGRect          // on a 1280 by 860 sheet that stretches with the window
    var color: String?, size: Double?, align: String?
}

struct FontSpec {
    var family = "system", chinese = "", weight = "bold", width = "standard", letters = "asis", spacing = 0.0
    static let weights: [(String, Font.Weight)] = [("light", .light), ("regular", .regular), ("medium", .medium), ("semibold", .semibold), ("bold", .bold), ("heavy", .heavy), ("black", .black)]
    static let widths: [(String, Font.Width)] = [("compressed", .compressed), ("condensed", .condensed), ("standard", .standard), ("expanded", .expanded)]

    func font(_ size: CGFloat) -> Font {
        let w = FontSpec.weights.first { $0.0 == weight }?.1 ?? .bold
        let base = family == "system" ? Font.system(size: size) : Font.custom(family, fixedSize: size)
        return base.weight(w).width(FontSpec.widths.first { $0.0 == width }?.1 ?? .standard)
    }
    func set(_ s: String) -> String {
        switch letters { case "upper": s.uppercased(); case "lower": s.lowercased(); case "title": s.capitalized.replacingOccurrences(of: "Larpdisc", with: "LARPDISC"); default: s }
    }
    /// Chinese gets its own font when the theme names one: the first of the list that's installed.
    func text(_ s: String, _ size: CGFloat) -> Text {
        let s = set(s)
        guard !chinese.isEmpty, s.unicodeScalars.contains(where: FontSpec.isChinese), let name = FontSpec.installed(chinese) else { return Text(s).font(font(size)).tracking(size * spacing) }
        var runs: [(String, Bool)] = []
        for c in s {
            let han = c.unicodeScalars.contains(where: FontSpec.isChinese)
            if let last = runs.last, last.1 == han || c == " " { runs[runs.count - 1].0.append(c) } else { runs.append((String(c), han)) }
        }
        return runs.reduce(Text("")) { $0 + ($1.1 ? Text($1.0).font(.custom(name, fixedSize: size * 1.08)).tracking(-size * 0.09) : Text($1.0).font(font(size)).tracking(size * spacing)) }
    }
    private static func isChinese(_ u: Unicode.Scalar) -> Bool { (0x2E80...0x9FFF).contains(u.value) || (0xF900...0xFAFF).contains(u.value) }
    private static var found: [String: String?] = [:]
    /// The heaviest cut of the first family that exists here.
    private static func installed(_ list: String) -> String? {
        if let known = found[list] { return known }
        let families = Set(NSFontManager.shared.availableFontFamilies)
        let name = list.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.first { families.contains($0) }.flatMap {
            NSFontManager.shared.availableMembers(ofFontFamily: $0)?.max { ($0[2] as? Int ?? 0) < ($1[2] as? Int ?? 0) }?[0] as? String
        }
        found[list] = name; return name
    }
}

struct Theme {
    static let version = 1
    static let sheet = CGSize(width: 1280, height: 860)
    static let colorNames = ["background", "text", "line", "a", "b", "onA", "onB", "record", "needle", "key", "keyText", "accent", "litA", "litB"]
    static let parts = ["stage", "wordmark", "hint", "rank", "live", "pads", "closeupA", "closeupB", "overviewA", "overviewB", "crateA", "crateB",
                        "tempoA", "tempoB", "keysA", "keysB", "keysMix", "eqA", "eqB", "fader"]
    private static func font(_ p: String, _ name: String) -> [Setting] {
        [Setting(path: "fonts.\(p).family", kind: .font, label: "\(name) font"),
         Setting(path: "fonts.\(p).chinese", kind: .line, label: "Chinese font"),
         Setting(path: "fonts.\(p).weight", kind: .choice(FontSpec.weights.map(\.0)), label: "Weight"),
         Setting(path: "fonts.\(p).width", kind: .choice(FontSpec.widths.map(\.0)), label: "Width"),
         Setting(path: "fonts.\(p).letters", kind: .choice(["asis", "upper", "lower", "title"]), label: "Letters"),
         Setting(path: "fonts.\(p).spacing", kind: .number(-0.12...0.3), label: "Spacing")]
    }
    static let settings: [Setting] = [
        ("background", "Background"), ("text", "Text"), ("line", "Lines"), ("a", "Deck A"), ("b", "Deck B"), ("onA", "On deck A"), ("onB", "On deck B"),
        ("record", "Record"), ("needle", "Needle"), ("key", "Keys"), ("keyText", "Key text"), ("accent", "Accent"),
        ("litA", "Deck A, lit"), ("litB", "Deck B, lit"),
    ].map { Setting(path: "colors.\($0.0)", kind: .color, label: $0.1) } + font("display", "Big") + font("body", "Small") + font("wordmark", "Name") + [
        Setting(path: "stage.scene", kind: .choice(["records", "hands"]), label: "Picture"),
        Setting(path: "stage.line", kind: .choice(["ink", "lights"]), label: "Scratch line"),
        Setting(path: "stage.bulbs", kind: .line, label: "Bulb colours"),
        Setting(path: "stage.split", kind: .choice(["fader", "fixed", "none"]), label: "Colour split"),
        Setting(path: "stage.angle", kind: .number(0...60), label: "Split angle"),
        Setting(path: "stage.beats", kind: .flag, label: "Beat columns"),
        Setting(path: "stage.grain", kind: .number(0...1), label: "Grain"),
        Setting(path: "stage.halftone", kind: .number(0...1), label: "Halftone"),
        Setting(path: "stage.snow", kind: .number(0...1), label: "Snow"),
        Setting(path: "record.style", kind: .choice(["disc", "burst", "cut", "vinyl"]), label: "Record"),
        Setting(path: "record.ink", kind: .choice(["record", "on"]), label: "Record colour"),
        Setting(path: "record.size", kind: .number(0.2...2.5), label: "Record size"),
        Setting(path: "record.x", kind: .number(-0.5...1.5), label: "Record A across"),
        Setting(path: "record.y", kind: .number(-0.5...1.5), label: "Record A down"),
        Setting(path: "record.xB", kind: .number(-0.5...1.5), label: "Record B across"),
        Setting(path: "record.yB", kind: .number(-0.5...1.5), label: "Record B down"),
        Setting(path: "title.size", kind: .number(12...400), label: "Title size"),
        Setting(path: "title.lines", kind: .number(1...3), label: "Title lines"),
        Setting(path: "title.angle", kind: .number(-90...90), label: "Title angle"),
        Setting(path: "title.align", kind: .choice(["left", "center"]), label: "Title align"),
        Setting(path: "title.x", kind: .number(-0.5...1.5), label: "Title A across"),
        Setting(path: "title.y", kind: .number(-0.5...1.5), label: "Title A down"),
        Setting(path: "title.xB", kind: .number(-0.5...1.5), label: "Title B across"),
        Setting(path: "title.yB", kind: .number(-0.5...1.5), label: "Title B down"),
        Setting(path: "title.color", kind: .choice(["on", "deck"] + colorNames), label: "Title colour"),
        Setting(path: "title.knockout", kind: .flag, label: "Flip colour over the record"),
        Setting(path: "title.misprint", kind: .number(0...20), label: "Misprint"),
        Setting(path: "title.snow", kind: .number(0...30), label: "Snow on the letters"),
        Setting(path: "title.flourish", kind: .flag, label: "Flourish"),
        Setting(path: "wordmark.text", kind: .line, label: "Name on the door"),
        Setting(path: "bpm.size", kind: .number(10...200), label: "BPM size"),
        Setting(path: "bpm.corner", kind: .choice(["topLeft", "topRight", "bottomLeft", "bottomRight", "outside", "inside", "none"]), label: "BPM corner"),
        Setting(path: "keys.style", kind: .choice(["cell", "block", "outline", "text"]), label: "Key style"),
        Setting(path: "keys.flow", kind: .choice(["rows", "columns"]), label: "Key flow"),
        Setting(path: "keys.align", kind: .choice(["left", "center"]), label: "Key align"),
        Setting(path: "keys.slant", kind: .number(0...45), label: "Key slant"),
        Setting(path: "keys.radius", kind: .number(0...40), label: "Key corners"),
        Setting(path: "keys.gap", kind: .number(0...20), label: "Key gap"),
        Setting(path: "keys.scale", kind: .number(0.4...2), label: "Key text size"),
        Setting(path: "keys.quiet", kind: .flag, label: "No boxes on the last row"),
        Setting(path: "keys.icons", kind: .flag, label: "Play as a symbol"),
        Setting(path: "keys.hints", kind: .flag, label: "Show shortcuts"),
        Setting(path: "meters.style", kind: .choice(["bars", "knobs", "text"]), label: "EQ style"),
        Setting(path: "fader.style", kind: .choice(["split", "line", "handle"]), label: "Fader style"),
        Setting(path: "closeup.bar", kind: .number(1...14), label: "Waveform bar"),
        Setting(path: "closeup.space", kind: .number(0...10), label: "Waveform space"),
    ]
    static let keyNames = ["play", "cue", "sync", "pad1", "pad2", "pad3", "pad4", "loop", "half", "double", "key", "slip", "cut", "echo", "mute",
                           "faster", "slower", "next", "autosync", "curve", "record", "live", "pads", "swap", "theme"]

    // MARK: Parsed values

    let raw: [String: Any]
    var name = "Untitled", author = ""
    var colors: [String: Color] = [:]
    var display = FontSpec(), body = FontSpec(), wordmark = FontSpec()      // the name in the corner follows the big font unless it has its own
    var numbers: [String: Double] = [:], words: [String: String] = [:], flags: [String: Bool] = [:]
    var slots: [String: Slot] = [:]
    var rows: [String: [[(name: String, width: Double, height: Double)]]] = [:]
    var labels: [String: String] = [:], keyColors: [String: Color] = [:]

    func n(_ p: String) -> CGFloat { CGFloat(numbers[p] ?? 0) }
    func w(_ p: String) -> String { words[p] ?? "" }
    func f(_ p: String) -> Bool { flags[p] ?? false }
    func color(_ name: String) -> Color { colors[name] ?? .gray }
    func deck(_ i: Int) -> Color { color(i == 0 ? "a" : "b") }
    func on(_ i: Int) -> Color { color(i == 0 ? "onA" : "onB") }
    /// Deck colour for controls: waveforms, lit keys, meters. Dark deck colours need a brighter one to show up.
    func lit(_ i: Int) -> Color { colors[i == 0 ? "litA" : "litB"] ?? deck(i) }
    func onLit(_ i: Int) -> Color { lit(i) == deck(i) ? on(i) : color("background") }
    func at(_ p: String, _ deck: Int) -> CGPoint {
        CGPoint(x: numbers[deck == 1 ? p + ".xB" : ""] ?? numbers[p + ".x"] ?? 0.5, y: numbers[deck == 1 ? p + ".yB" : ""] ?? numbers[p + ".y"] ?? 0.5)
    }

    // MARK: Reading

    struct Problem: LocalizedError { let errorDescription: String?; init(_ s: String) { errorDescription = s } }

    static func json(_ data: Data) throws -> [String: Any] {
        guard data.count < 2_000_000 else { throw Problem("That file is too big for a theme.") }
        let any: Any
        do { any = try JSONSerialization.jsonObject(with: data, options: [.json5Allowed]) }   // comments and trailing commas are fine
        catch {
            let detail = (error as NSError).userInfo["NSDebugDescription"] as? String ?? "not valid JSON"
            throw Problem("Can't read the file: \(detail)")
        }
        guard let d = any as? [String: Any] else { throw Problem("A theme starts with { and ends with }.") }
        // The app used to be called DJ LARP. Its files still open.
        guard let v = ((d["larpdisc"] ?? d["djlarp"]) as? NSNumber)?.intValue else { throw Problem("Missing \"larpdisc\": 1 at the top.") }
        guard v <= version else { throw Problem("This theme was made for a newer LarpDisc.") }
        return d
    }

    /// The file's own values win, everything else comes from the base.
    static func merge(_ base: [String: Any], _ top: [String: Any]) -> [String: Any] {
        base.merging(top) { old, new in
            if let o = old as? [String: Any], let n = new as? [String: Any], o["frame"] == nil || n["frame"] == nil { return merge(o, n) }
            return new
        }
    }

    static func value(_ d: [String: Any], _ path: String) -> Any? {
        path.split(separator: ".").reduce(d as Any?) { ($0 as? [String: Any])?[String($1)] }
    }
    static func set(_ d: [String: Any], _ path: [Substring], _ v: Any?) -> [String: Any] {
        var d = d; let k = String(path[0])
        d[k] = path.count == 1 ? v : set(d[k] as? [String: Any] ?? [:], Array(path.dropFirst()), v)
        return d
    }

    static func hex(_ s: String) -> Color? {
        var h = s.hasPrefix("#") ? String(s.dropFirst()) : s
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        guard h.count == 6 || h.count == 8, h.allSatisfy(\.isHexDigit), let v = UInt64(h.count == 6 ? h + "ff" : h, radix: 16) else { return nil }
        return Color(.sRGB, red: Double(v >> 24 & 255) / 255, green: Double(v >> 16 & 255) / 255, blue: Double(v >> 8 & 255) / 255, opacity: Double(v & 255) / 255)
    }

    /// Reads a complete, merged theme. Mistakes are listed and skipped, so one typo never kills a theme.
    /// A value that makes no sense falls back to Takeover's.
    init(_ raw: [String: Any], problems: inout [String]) {
        self.init(reading: raw, problems: &problems)
        guard !problems.isEmpty, let safe = Theme.fallback else { return }
        var ignored: [String] = []
        let base = Theme(reading: safe, problems: &ignored)
        colors.merge(base.colors) { mine, _ in mine }; numbers.merge(base.numbers.filter { !$0.key.hasSuffix("B") }) { mine, _ in mine }
        words.merge(base.words) { mine, _ in mine }; flags.merge(base.flags) { mine, _ in mine }; rows.merge(base.rows) { mine, _ in mine }
        let hidden = (raw["layout"] as? [String: Any] ?? [:]).filter { $0.value is NSNull }.keys
        slots.merge(base.slots.filter { !hidden.contains($0.key) }) { mine, _ in mine }
        display = spec("display"); body = spec("body"); wordmark = words["fonts.wordmark.family"] == nil ? display : spec("wordmark")
    }
    static let fallback: [String: Any]? = try? json(Data(contentsOf: ThemeStore.builtInFolder.appendingPathComponent("takeover.larpdisc")))

    private func spec(_ p: String) -> FontSpec {
        FontSpec(family: words["fonts.\(p).family"] ?? "system", chinese: words["fonts.\(p).chinese"] ?? "", weight: words["fonts.\(p).weight"] ?? "bold", width: words["fonts.\(p).width"] ?? "standard",
                 letters: words["fonts.\(p).letters"] ?? "asis", spacing: numbers["fonts.\(p).spacing"] ?? 0)
    }

    private init(reading raw: [String: Any], problems: inout [String]) {
        self.raw = raw
        name = String((raw["name"] as? String ?? "Untitled").prefix(60)); author = String((raw["author"] as? String ?? "").prefix(60))
        func wrong(_ p: String, _ v: Any, _ want: String) { problems.append("\(p): \(JSONSerialization.isValidJSONObject([v]) ? Theme.inline(v) : "that") should be \(want).") }
        func number(_ v: Any) -> Double? {
            guard let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite else { return nil }
            return n.doubleValue
        }

        for s in Theme.settings {
            guard let v = Theme.value(raw, s.path), !(v is NSNull) else { continue }
            switch s.kind {
            case .color:
                var text = v as? String, hops = 0
                while let t = text, Theme.colorNames.contains(t), hops < 5 { text = Theme.value(raw, "colors.\(t)") as? String; hops += 1 }
                if let c = text.flatMap(Theme.hex) { colors[String(s.path.dropFirst(7))] = c } else { wrong(s.path, v, "a colour like \"#ff3c00\"") }
            case .font, .line:
                if let t = v as? String { words[s.path] = t } else { wrong(s.path, v, "text in quotes") }
            case .flag:
                if let n = v as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() { flags[s.path] = n.boolValue } else { wrong(s.path, v, "true or false") }
            case .number(let range):
                guard let n = number(v) else { wrong(s.path, v, "a number"); continue }
                numbers[s.path] = min(range.upperBound, max(range.lowerBound, n))
                if !range.contains(n) { problems.append("\(s.path): \(n) is outside \(range.lowerBound) to \(range.upperBound), so I used the nearest.") }
            case .choice(let options):
                if let t = v as? String, options.contains(t) { words[s.path] = t } else { wrong(s.path, v, "one of \(options.joined(separator: ", "))") }
            }
        }
        display = spec("display"); body = spec("body"); wordmark = words["fonts.wordmark.family"] == nil ? display : spec("wordmark")

        for (part, v) in raw["layout"] as? [String: Any] ?? [:] where !(v is NSNull) {
            guard Theme.parts.contains(part) else { problems.append(Theme.unknown("layout.\(part)", part, Theme.parts)); continue }
            let o = v as? [String: Any]
            let list = (o?["frame"] ?? v) as? [Any] ?? [], f = list.compactMap(number)
            guard f.count == 4, list.count == 4, f.allSatisfy({ abs($0) < 10_000 }), f[2] > 0, f[3] > 0 else { wrong("layout.\(part)", v, "[x, y, width, height]"); continue }
            let tint = o?["color"] as? String
            if let tint, !Theme.colorNames.contains(tint) { problems.append(Theme.unknown("layout.\(part).color", tint, Theme.colorNames)) }
            slots[part] = Slot(frame: CGRect(x: f[0], y: f[1], width: f[2], height: f[3]), color: tint,
                               size: o?["size"].flatMap(number).map { min(200, max(6, $0)) }, align: o?["align"] as? String)
        }
        for (group, v) in raw["rows"] as? [String: Any] ?? [:] {
            guard ["keysA", "keysB", "keysMix"].contains(group) else { problems.append(Theme.unknown("rows.\(group)", group, ["keysA", "keysB", "keysMix"])); continue }
            guard let lines = v as? [[String]] else { wrong("rows.\(group)", "that", "lists of key names"); continue }
            rows[group] = lines.prefix(12).map { line in
                line.prefix(12).compactMap { item in
                    let bits = item.split(separator: ":"), key = String(bits.first ?? "")     // "play:2" is a double-width play
                    guard Theme.keyNames.contains(key) else { problems.append(Theme.unknown("rows.\(group)", key, Theme.keyNames)); return nil }
                    // "play:2:1.5" also makes its row half as tall again
                    func size(_ k: Int) -> Double { min(10, max(0.2, bits.count > k ? Double(bits[k]) ?? 1 : 1)) }
                    return (key, size(1), size(2))
                }
            }.filter { !$0.isEmpty }
        }
        for (key, v) in Theme.value(raw, "keys.labels") as? [String: Any] ?? [:] {
            if Theme.keyNames.contains(key), let t = v as? String { labels[key] = String(t.prefix(24)) } else { problems.append(Theme.unknown("keys.labels", key, Theme.keyNames)) }
        }
        for (key, v) in Theme.value(raw, "keys.colors") as? [String: Any] ?? [:] {
            guard Theme.keyNames.contains(key) else { problems.append(Theme.unknown("keys.colors", key, Theme.keyNames)); continue }
            if let t = v as? String, let c = colors[t] ?? Theme.hex(t) { keyColors[key] = c } else { wrong("keys.colors.\(key)", v, "a colour") }
        }

        // Typos
        let known = Set(Theme.settings.map(\.path)).union(["keys.labels", "keys.colors"])
        let groups = Set(known.map { String($0.split(separator: ".")[0]) }), extra: Set = ["larpdisc", "djlarp", "name", "author", "base", "layout", "rows", "records", "start"]
        func walk(_ d: [String: Any], _ prefix: String) {
            for (k, v) in d {
                let p = prefix + k
                if known.contains(p) { continue }
                if known.contains(where: { $0.hasPrefix(p + ".") }), let inner = v as? [String: Any] { walk(inner, p + "."); continue }
                let near = known.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
                problems.append(Theme.unknown(p, k, prefix.isEmpty ? Array(groups.union(extra)) : near))
            }
        }
        walk(raw.filter { !extra.contains($0.key) }, "")
        problems.sort()
    }

    private static func unknown(_ path: String, _ word: String, _ options: [String]) -> String {
        func distance(_ a: [Character], _ b: [Character]) -> Int {
            var row = Array(0...b.count)
            for (i, x) in a.enumerated() {
                var last = row[0]; row[0] = i + 1
                for (j, y) in b.enumerated() { let keep = row[j + 1]; row[j + 1] = min(row[j + 1] + 1, row[j] + 1, last + (x == y ? 0 : 1)); last = keep }
            }
            return row[b.count]
        }
        let near = options.map { ($0, distance(Array(word.lowercased()), Array($0.lowercased()))) }.min { ($0.1, $0.0) < ($1.1, $1.0) }
        if let near, near.1 <= 3, near.1 < max(2, word.count) { return "\(path): I don't know \"\(word)\". Did you mean \"\(near.0)\"?" }
        return "\(path): I don't know \"\(word)\"."
    }

    // MARK: Writing

    private static func quote(_ s: String) -> String { String(data: try! JSONSerialization.data(withJSONObject: s, options: [.fragmentsAllowed, .withoutEscapingSlashes]), encoding: .utf8)! }
    private static func inline(_ v: Any) -> String {
        switch v {
        case let s as String: return quote(s)
        case let n as NSNumber:
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue ? "true" : "false" }
            let r = (n.doubleValue * 1000).rounded() / 1000
            return r == r.rounded() && abs(r) < 1e12 ? String(Int(r)) : String(r)
        case let a as [Any]: return "[" + a.map(inline).joined(separator: ", ") + "]"
        case let o as [String: Any]: return "{ " + o.keys.sorted().map { quote($0) + ": " + inline(o[$0]!) }.joined(separator: ", ") + " }"
        default: return "null"
        }
    }

    static func write(_ d: [String: Any]) -> String {
        let order = ["larpdisc", "name", "author", "base", "colors", "fonts", "stage", "wordmark", "record", "title", "bpm", "keys", "meters", "fader", "closeup", "rows", "layout", "records", "start"]
        func quote(_ s: String) -> String { Theme.quote(s) }
        func inline(_ v: Any) -> String { Theme.inline(v) }
        func block(_ v: Any, _ pad: String) -> String {
            if let o = v as? [String: Any], !o.isEmpty, inline(o).count > 70 || pad.isEmpty {
                let keys = o.keys.sorted { (order.firstIndex(of: $0) ?? 99, $0) < (order.firstIndex(of: $1) ?? 99, $1) }
                return "{\n" + keys.map { pad + "  " + quote($0) + ": " + block(o[$0]!, pad + "  ") }.joined(separator: ",\n") + "\n" + pad + "}"
            }
            if let a = v as? [[Any]] { return "[\n" + a.map { pad + "  " + inline($0) }.joined(separator: ",\n") + "\n" + pad + "]" }
            return inline(v)
        }
        return block(d, "") + "\n"
    }
}
