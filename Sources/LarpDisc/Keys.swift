import SwiftUI

/// One control a theme can place: what it says, whether it's lit, and what it does.
struct KeyInfo {
    var title: String, hint = "", on = false
    var press: () -> Void = {}
    var hold: ((Bool) -> Void)?
    var extra: (String, () -> Void)?      // right-click
}

extension Booth {
    func key(_ name: String, deck i: Int, themes: ThemeStore) -> KeyInfo {
        let deck = decks[i], v = deck.view
        func h(_ a: String, _ b: String) -> String { i == 0 ? a : b }
        switch name {
        case "play": return KeyInfo(title: v.playing ? "Pause" : "Play", hint: h("Q", "P"), on: v.playing, press: { self.togglePlay(i) })
        case "cue": return KeyInfo(title: "Cue", hint: h("W", "O"), press: { deck.goToCue() }, extra: ("Set cue here", { deck.setCue() }))
        case "sync": return KeyInfo(title: "Sync", hint: h("E", "I"), on: follower == i && decks.allSatisfy { $0.view.sound?.beat != nil }, press: { self.toggleSync(i) })
        case "pad1", "pad2", "pad3", "pad4":
            let k = Int(name.suffix(1))! - 1
            var title = v.pads[k].map { t in String(format: "%d:%02d", Int(max(0, t)) / 60, Int(max(0, t)) % 60) } ?? "Set"      // a spot in the song says when it is
            if let at = v.pads[k], let s = v.sound, k < s.padNames.count, abs(s.cues[k] - at) < 0.001 { title = s.padNames[k] == s.padNames[k].uppercased() ? s.padNames[k].capitalized : s.padNames[k] }
            let near = v.pads[k].map { p in v.playing && v.position >= p - 0.05 && !v.pads.compactMap { $0 }.contains { $0 > p && $0 <= v.position } } ?? false
            return KeyInfo(title: title, hint: i == 0 ? "\(k + 1)" : ["7", "8", "9", "0"][k], on: near, press: { self.pad(i, k) }, extra: v.sound.map { !$0.parts.isEmpty } ?? false ? ("Put another sound here…", { self.choosePad(i, k) }) : ("Clear", { deck.clearPad(k) }))
        case "loop":
            let b = loopBeats[i], size = b == 0.25 ? "¼" : b == 0.5 ? "½" : "\(Int(b))"
            return KeyInfo(title: "Loop \(size)", hint: h("D", "K"), on: v.loop != nil, press: { self.toggleLoop(i) }, extra: ("Twice as long", { self.resizeLoop(i, by: 2) }))
        case "half": return KeyInfo(title: "Loop ÷2", hint: h("⇧D", "⇧K"), press: { self.resizeLoop(i, by: 0.5) })
        case "double": return KeyInfo(title: "Loop ×2", press: { self.resizeLoop(i, by: 2) })
        case "key": return KeyInfo(title: "Key", hint: h("G", "H"), on: v.keyLock, press: { deck.setKeyLock(!v.keyLock) })
        case "slip": return KeyInfo(title: "Slip", hint: h("T", "Y"), on: v.slip, press: { deck.setSlip(!v.slip) })
        case "cut": return KeyInfo(title: v.cut == .off ? "Cut" : v.cut.name.capitalized, hint: h("X", "."), on: v.cut != .off, press: { self.nextCut(i) })
        case "echo": return KeyInfo(title: "Echo", hint: h("C", "M"), on: v.echo, hold: { deck.setEcho($0) })
        case "mute": return KeyInfo(title: "Mute", hint: h("Z", "/"), on: v.muted, hold: { deck.setMuted($0) })
        case "faster": return KeyInfo(title: "Faster", hint: h("R", "U"), press: { self.setTempo(i, v.tempo + 0.005) })
        case "slower": return KeyInfo(title: "Slower", hint: h("F", "J"), press: { self.setTempo(i, v.tempo - 0.005) })
        case "next": return KeyInfo(title: "Next", hint: h("5", "6"), press: { self.nextRecord(i) })
        case "autosync": return KeyInfo(title: "Auto sync", hint: "B", on: follower != nil, press: { self.toggleAutoSync() })
        case "curve": return KeyInfo(title: sharp ? "Sharp" : "Smooth", hint: "V", on: sharp, press: { self.sharp.toggle() })
        case "record": return KeyInfo(title: recordingSince.map { let s = Int(-$0.timeIntervalSinceNow); return String(format: "%d:%02d", s / 60, s % 60) } ?? "Rec", hint: "⌘R", on: recordingSince != nil, press: { self.toggleRecording() })
        case "live": return KeyInfo(title: live ? "Live. Esc to stop" : "Go live", hint: live ? "" : "↩", on: live, press: { self.setLive(true) })
        case "pads": return KeyInfo(title: onePad ? "1 pad" : "2 pads", hint: "L", on: onePad, press: { self.usePads(one: !self.onePad) })
        case "swap": return KeyInfo(title: "Swap", hint: "S", on: swapped, press: { self.swapSides() })
        case "theme": return KeyInfo(title: themes.theme.name, hint: "N", press: { themes.next() })
        default: return KeyInfo(title: name)
        }
    }
}

/// A key's outline. The slant leans every edge the same way, so rows line up into long diagonals.
struct Slab: Shape {
    var lean: CGFloat, radius: CGFloat
    func path(in r: CGRect) -> Path {
        guard lean > 0 else { return Path(roundedRect: r, cornerRadius: min(radius, r.height / 2)) }
        return Path { p in
            p.addLines([CGPoint(x: r.minX + lean, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX - lean, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]); p.closeSubpath()
        }
    }
}

struct KeyGroup: View {
    @ObservedObject var booth: Booth
    @ObservedObject var themes: ThemeStore
    let group: String, size: CGSize, scale: CGFloat
    let now: Date      // decks change without telling SwiftUI, so keys redraw every frame
    private var theme: Theme { themes.theme }

    var body: some View {
        let lines = theme.rows[group] ?? [], columns = theme.w("keys.flow") == "columns", gap = theme.n("keys.gap") * scale
        let count = CGFloat(max(1, lines.count)), tan = Foundation.tan(theme.n("keys.slant") * .pi / 180)
        if columns {
            HStack(alignment: .top, spacing: gap) {
                ForEach(lines.indices, id: \.self) { l in
                    let h = size.height / CGFloat(group == "keysMix" ? lines[l].count : max(5, lines[l].count))
                    VStack(spacing: gap) {
                        ForEach(lines[l].indices, id: \.self) { k in key(lines[l][k].name, CGSize(width: (size.width - gap * (count - 1)) / count, height: h - gap), 0) }
                    }
                }
            }
        } else {
            let tall = lines.map { CGFloat($0.map(\.height).max() ?? 1) }, unit = (size.height - gap * (count - 1)) / max(0.1, tall.reduce(0, +)), total = size.height * tan
            VStack(spacing: gap) {
                ForEach(lines.indices, id: \.self) { l in
                    let line = lines[l], h = unit * tall[l], lean = h * tan, above = unit * tall[..<l].reduce(0, +) + gap * CGFloat(l), room = size.width - total - gap * CGFloat(line.count - 1), weight = line.reduce(0) { $0 + $1.width }
                    HStack(spacing: gap - lean) {
                        ForEach(line.indices, id: \.self) { k in key(line[k].name, CGSize(width: room * line[k].width / weight + lean, height: h), lean, tall[l], bare: theme.f("keys.quiet") && l == lines.count - 1) }
                    }
                    .frame(width: size.width, alignment: .leading)
                    .offset(x: total - lean - above * tan)
                }
            }
        }
    }

    @ViewBuilder private func key(_ name: String, _ size: CGSize, _ lean: CGFloat, _ tall: CGFloat = 1, bare: Bool = false) -> some View {
        let deck = group == "keysB" ? 1 : 0, info = booth.key(name, deck: deck, themes: themes)
        let face = KeyCap(theme: theme, name: name, info: info, tint: group == "keysMix" ? theme.color("accent") : theme.lit(deck),
                          onTint: group == "keysMix" ? theme.color("background") : theme.onLit(deck), size: size, lean: lean, scale: scale * tall, bare: bare)
        if let hold = info.hold {
            face.gesture(DragGesture(minimumDistance: 0).onChanged { _ in if !info.on { hold(true) } }.onEnded { _ in hold(false) })
                .accessibilityAddTraits(.isButton)
        } else {
            Button(action: info.press) { face }.buttonStyle(.plain)
                .contextMenu { if let e = info.extra { Button(e.0, action: e.1) } }
        }
    }
}

/// The key to press on the keyboard, drawn as one.
struct KeyMark: View {
    let text: Text
    var body: some View {
        text.fixedSize().opacity(0.8).padding(.horizontal, 5).padding(.vertical, 1).frame(minWidth: 18)
            .background(RoundedRectangle(cornerRadius: 4.5).opacity(0.17))
    }
}

/// What a control does, in one line. Shows when the pointer rests on it.
let explained = [
    "play": "Start or stop this record", "cue": "Back to the start point, stopped", "sync": "Follow the other record's beat",
    "pad1": "Play this sound, or jump to this spot", "pad2": "Play this sound, or jump to this spot", "pad3": "Play this sound, or jump to this spot", "pad4": "Play this sound, or jump to this spot",
    "loop": "Repeat the last few beats. Shift halves it", "key": "Change the speed without changing the pitch", "slip": "The song keeps running underneath while you scratch",
    "cut": "Cuts the sound for you while you scratch: Stab, then Chop", "echo": "Hold for echo", "mute": "Hold for silence",
    "pads": "One trackpad for both hands, or one for each", "autosync": "Whichever record joins second matches the first", "curve": "How the fader moves from one record to the other", "record": "Record your set to Music > LarpDisc",
]

struct KeyCap: View {
    let theme: Theme, name: String, info: KeyInfo, tint: Color, onTint: Color, size: CGSize, lean: CGFloat, scale: CGFloat
    var bare = false
    var body: some View {
        let style = theme.w("keys.style"), own = theme.keyColors[name], title = theme.labels[name] ?? info.title
        let shape = Slab(lean: lean, radius: theme.n("keys.radius") * scale), lit = own ?? tint
        let plain = style == "text", outline = style == "outline"
        let ink = info.on ? (plain ? lit : onTint) : (own ?? theme.color(bare ? "text" : "keyText"))
        let centered = theme.w("keys.align") == "center" && lean == 0, stacked = centered && size.height > 45 * scale      // room for the keyboard key under the name
        let big = min(size.height * (plain ? 0.86 : centered && !stacked ? 0.54 : bare ? 0.6 : 0.36), (size.width - lean) * 0.26, 30 * scale) * theme.n("keys.scale")
        let symbol = name == "play" && theme.f("keys.icons") && theme.labels[name] == nil
        let label = symbol ? Text(Image(systemName: info.title == "Pause" ? "pause.fill" : "play.fill")).font(.system(size: max(10, big))) : theme.body.text(title, max(10, big)), hints = theme.f("keys.hints") && !info.hint.isEmpty
        let hint = theme.body.text(info.hint, max(9.5, min(13 * scale, big * 0.62)))
        ZStack {
            if !plain {
                if info.on { shape.fill(lit) } else if !outline, !bare { shape.fill(theme.color("key")) }
                if outline { shape.stroke(info.on ? lit : theme.color("line"), lineWidth: 1.5) }
                if style == "cell", !bare { Rectangle().stroke(theme.color("line"), lineWidth: 0.5) }
            }
            if plain {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    label
                    if hints { hint.baselineOffset(big * 0.32).opacity(0.8) }
                    Spacer(minLength: 0)
                }
            } else if theme.w("keys.align") == "center" {
                Group {
                    if hints, stacked { VStack(spacing: 3 * scale) { label; KeyMark(text: hint) } }
                    else if centered { HStack(spacing: 6 * scale) { label; if hints { KeyMark(text: hint) } } }
                    else { HStack(alignment: .firstTextBaseline, spacing: 5) { label; if hints { hint } } }
                }
                .padding(.horizontal, lean * 0.62 + 2 + min(9 * scale, theme.n("keys.radius") * scale / 2))
            } else {
                HStack(alignment: .top, spacing: 2) { label; Spacer(minLength: 0); if hints { hint } }
                    .padding(.horizontal, 9 * scale).padding(.top, 8 * scale).frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.55)
        .foregroundStyle(ink)
        .frame(width: max(1, size.width), height: max(1, size.height))
        .contentShape(shape)
        .help(explained[name] ?? "").accessibilityLabel(title)
    }
}
