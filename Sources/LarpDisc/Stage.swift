import SwiftUI
import UniformTypeIdentifiers

enum Rank {
    static let all: [(Int, String)] = [
        (0, "Has a Spotify playlist"), (12, "Owns one slipmat"), (40, "Opened for a friend"),
        (100, "Big in the group chat"), (220, "Ibiza (layover)"), (450, "Headliner (in my head)"),
    ]
    static func current(_ n: Int) -> Int { all.lastIndex { $0.0 <= n } ?? 0 }
}

/// Puts every part where the theme says.
struct Stage: View {
    @ObservedObject var booth: Booth
    @ObservedObject var themes: ThemeStore
    @State private var dropping = false

    var body: some View {
        let theme = themes.theme
        TimelineView(.animation(minimumInterval: 1.0 / 60)) { time in
            // Read outside GeometryReader: SwiftUI skips its closure when the captures look unchanged.
            let decks = booth.decks.map(\.view), fingers = [booth.fingers(0), booth.fingers(1)]
            GeometryReader { g in
                let sx = g.size.width / Theme.sheet.width, sy = g.size.height / Theme.sheet.height
                ZStack(alignment: .topLeading) {
                    ForEach(Theme.parts, id: \.self) { part in
                        if let slot = theme.slots[part] {
                            let r = CGRect(x: slot.frame.minX * sx, y: slot.frame.minY * sy, width: slot.frame.width * sx, height: slot.frame.height * sy)
                            view(part, slot, r.size, min(sx, sy), theme, decks, fingers, time.date)
                                .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
                        }
                    }
                    if themes.arranging { Arrange(themes: themes, sx: sx, sy: sy) }
                }
                .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
                .contentShape(Rectangle())
                .onDrop(of: [.fileURL], delegate: Dropper(booth: booth, themes: themes, width: g.size.width, over: $dropping))
            }
        }
        .background(theme.color("background"))
        .foregroundStyle(theme.color("text"))
        .overlay { if dropping { Rectangle().stroke(theme.color("accent"), lineWidth: 8) } }
        .allowsHitTesting(!booth.live)
        .ignoresSafeArea()
    }

    @ViewBuilder private func view(_ part: String, _ slot: Slot, _ size: CGSize, _ scale: CGFloat, _ theme: Theme, _ decks: [Deck.View], _ fingers: [[Finger]], _ now: Date) -> some View {
        let i = part.hasSuffix("B") ? 1 : 0, tint = theme.lit(i)
        switch part {
        case "stage" where theme.w("stage.scene") == "hands": HandsArt(theme: theme, decks: decks, traces: booth.traces, fingers: fingers, now: now, scale: scale, one: booth.onePad)
        case "stage": StageArt(theme: theme, decks: decks, levels: Booth.levels(booth.fader, sharp: booth.sharp), fingers: fingers, now: now, scale: scale)
        case "wordmark": words(theme.w("wordmark.text"), slot, size, scale, theme, display: true)
        case "hint": words(hint, slot, size, scale, theme)
        case "rank":
            let n = decks[0].reversals + decks[1].reversals
            words("\(Rank.all[Rank.current(n)].1) · \(n)", slot, size, scale, theme)
        case "live": KeyLike(theme: theme, info: booth.key("live", deck: 0, themes: themes), slot: slot, size: size, scale: scale)
        case "pads": PadSwitch(booth: booth, theme: theme, scale: scale)
        case "closeupA", "closeupB": CloseUp(theme: theme, view: decks[i], color: tint, now: now)
        case "overviewA", "overviewB": Overview(theme: theme, deck: booth.decks[i], view: decks[i], tint: tint, now: now)
        case "crateA", "crateB": crate(i, decks[i], slot, size, scale, theme)
        case "tempoA", "tempoB": ends(["F", "J"][i], ["R", "U"][i], scale, theme) { TempoSlide(theme: theme, value: decks[i].tempo, tint: tint, scale: scale) { booth.setTempo(i, $0) } }
        case "keysA", "keysB", "keysMix": KeyGroup(booth: booth, themes: themes, group: part, size: size, scale: scale, now: now)
        case "eqA", "eqB": Meters(theme: theme, deck: booth.decks[i], view: decks[i], tint: tint, size: size, scale: scale)
        case "fader" where theme.w("fader.style") != "split": ends("←", "→", scale, theme) { Fader(booth: booth, theme: theme, scale: scale) }
        case "fader": Fader(booth: booth, theme: theme, scale: scale)
        default: EmptyView()
        }
    }

    private func words(_ s: String, _ slot: Slot, _ size: CGSize, _ scale: CGFloat, _ theme: Theme, display: Bool = false) -> some View {
        let edge: Alignment = slot.align == "right" ? .trailing : slot.align == "center" ? .center : .leading
        return (display ? theme.wordmark : theme.body).text(s, CGFloat(slot.size ?? 16) * scale).lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(theme.color(slot.color ?? "text")).frame(width: size.width, height: size.height, alignment: edge)
    }

    /// A slider with the keys that move it at either end.
    @ViewBuilder private func ends(_ less: String, _ more: String, _ scale: CGFloat, _ theme: Theme, @ViewBuilder _ slider: () -> some View) -> some View {
        if theme.f("keys.hints") {
            HStack(spacing: 8 * scale) {
                KeyMark(text: theme.body.text(less, max(9.5, 12 * scale))); slider(); KeyMark(text: theme.body.text(more, max(9.5, 12 * scale)))
            }
        } else { slider() }
    }

    private var hint: String {
        if booth.live, booth.lesson < Booth.lessons.count { let say = booth.onePad && booth.lesson == 0 ? "Two fingers on the right half. Scratch it." : Booth.lessons[booth.lesson]
            return "\(booth.lesson + 1)/\(Booth.lessons.count)  \(say)" }
        if let m = booth.message { return m }
        return booth.padCount == 0 ? "No trackpad found" : booth.onePad && !booth.live ? "Left half, left hand. Right half, right hand." : booth.syncStatus
    }

    private func crate(_ i: Int, _ d: Deck.View, _ slot: Slot, _ size: CGSize, _ scale: CGFloat, _ theme: Theme) -> some View {
        Menu {
            ForEach(Array(booth.crate.enumerated()), id: \.offset) { _, s in Button(s.name) { booth.put(s, on: i) } }
            Divider()
            Button("Choose a file…") { booth.pickFile(deck: i) }
            if let s = d.sound, s.beat != nil {
                Divider()
                Button("Beat is off: shift half a beat") { s.fixBeat(shift: 0.5) }
                Button("BPM is half: double it") { s.fixBeat(scale: 2) }
                Button("BPM is double: halve it") { s.fixBeat(scale: 0.5) }
            }
        } label: {
            let name = (d.sound?.name ?? "Empty").capitalized, number = i == 0 ? "5" : "6", size = CGFloat(slot.size ?? 13) * scale, mark = KeyMark(text: theme.body.text(number, max(9.5, 12 * scale)))
            HStack(spacing: 7 * scale) {
                if theme.f("keys.hints"), theme.f("keys.quiet") {
                    // The key stays on the outside, so the two corners mirror each other.
                    if slot.align == "right" { theme.body.text(name, size); mark } else { mark; theme.body.text(name, size) }
                } else { theme.body.text(number + "  " + name, size) }
            }.foregroundStyle(theme.color(slot.color ?? "text"))
        }
        .menuStyle(.button).buttonStyle(.plain).lineLimit(1)
        .frame(width: size.width, height: size.height, alignment: slot.align == "right" ? .trailing : .leading)
    }
}

/// Two trackpads or one, drawn as what they are. The lit one is in use.
private struct PadSwitch: View {
    @ObservedObject var booth: Booth
    let theme: Theme, scale: CGFloat
    var body: some View {
        HStack(spacing: 6 * scale) {
            HStack(spacing: 0) { side(one: false); side(one: true) }
                .padding(2 * scale).background(RoundedRectangle(cornerRadius: 9 * scale).fill(theme.color("text").opacity(0.12)))
            if theme.f("keys.hints") { KeyMark(text: theme.body.text("L", max(9.5, 12 * scale))) }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func side(one: Bool) -> some View {
        let on = booth.onePad == one, ink = on ? theme.color("background") : theme.color("text")
        return Button { booth.usePads(one: one) } label: {
            Canvas { c, s in
                let h = 11 * scale, w = 15 * scale, gap = one ? 0 : 3 * scale, y = (s.height - h) / 2, x = s.width / 2, line = StrokeStyle(lineWidth: 1.6 * scale)
                if one {
                    c.stroke(Path(roundedRect: CGRect(x: x - w * 0.8, y: y, width: w * 1.6, height: h), cornerRadius: 2.5 * scale), with: .color(ink), style: line)
                    c.stroke(Path { $0.move(to: CGPoint(x: x, y: y)); $0.addLine(to: CGPoint(x: x, y: y + h)) }, with: .color(ink), style: StrokeStyle(lineWidth: 1.4 * scale, dash: [2.2 * scale, 1.8 * scale]))
                } else {
                    for k in [x - gap / 2 - w, x + gap / 2] { c.stroke(Path(roundedRect: CGRect(x: k, y: y, width: w, height: h), cornerRadius: 2.5 * scale), with: .color(ink), style: line) }
                }
            }
            .frame(width: 50 * scale, height: 24 * scale)
            .background(RoundedRectangle(cornerRadius: 7 * scale).fill(on ? theme.color("text") : .clear)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(one ? "One trackpad for both hands" : "One trackpad for each hand").accessibilityLabel(one ? "One trackpad" : "Two trackpads").accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The live button uses the theme's key look on its own.
private struct KeyLike: View {
    let theme: Theme, info: KeyInfo, slot: Slot, size: CGSize, scale: CGFloat
    var body: some View {
        let plain = theme.w("keys.style") == "text", lean = size.height * tan(theme.n("keys.slant") * .pi / 180)
        Button(action: info.press) {
            theme.body.text(info.title + (info.hint.isEmpty ? "" : "  " + info.hint), CGFloat(slot.size ?? 15) * scale).lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(plain ? theme.color(info.on ? "accent" : "text") : info.on ? theme.on(0) : theme.color("background"))
                .padding(.horizontal, plain ? 0 : 6 + lean / 2)
                .frame(width: size.width, height: size.height, alignment: plain ? .trailing : .center)
                .background { if !plain { Slab(lean: lean, radius: theme.n("keys.radius") * scale).fill(info.on ? theme.color("a") : theme.color("text")) } }
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

/// Songs go to the side they're dropped on. Themes go on.
private struct Dropper: DropDelegate {
    let booth: Booth, themes: ThemeStore, width: CGFloat
    @Binding var over: Bool
    func dropEntered(info: DropInfo) { over = true }
    func dropExited(info: DropInfo) { over = false }
    func performDrop(info: DropInfo) -> Bool {
        over = false
        let side = info.location.x < width / 2 ? 0 : 1
        for (n, item) in info.itemProviders(for: [.fileURL]).prefix(2).enumerated() {
            _ = item.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                DispatchQueue.main.async { booth.open(url, deck: (side + n) % 2, themes: themes) }
            }
        }
        return true
    }
}

/// Move and resize anything, right on the stage.
private struct Arrange: View {
    @ObservedObject var themes: ThemeStore
    let sx: CGFloat, sy: CGFloat
    @State private var from: CGRect?
    var body: some View {
        ForEach(Theme.parts.filter { themes.theme.slots[$0] != nil }, id: \.self) { part in
            let f = themes.theme.slots[part]!.frame
            ZStack(alignment: .topLeading) {
                Rectangle().fill(.white.opacity(part == "stage" ? 0.02 : 0.14)).overlay(Rectangle().stroke(.white, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3])))
                Text(part).font(.system(size: 11, weight: .semibold)).foregroundStyle(.black).padding(.horizontal, 5).padding(.vertical, 1).background(.white)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global).onChanged { move(part, $0.translation, resize: false) }.onEnded { _ in from = nil })
            .overlay(alignment: .bottomTrailing) {
                Rectangle().fill(.white).frame(width: 14, height: 14).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global).onChanged { move(part, $0.translation, resize: true) }.onEnded { _ in from = nil })
            }
            .frame(width: f.width * sx, height: f.height * sy).offset(x: f.minX * sx, y: f.minY * sy)
        }
    }
    private func move(_ part: String, _ t: CGSize, resize: Bool) {
        let first = from == nil; if first { from = themes.theme.slots[part]!.frame }
        var r = from!
        func snap(_ v: CGFloat) -> CGFloat { (v / 4).rounded() * 4 }
        if resize { r.size = CGSize(width: max(24, snap(r.width + t.width / sx)), height: max(12, snap(r.height + t.height / sy))) }
        else { r.origin = CGPoint(x: snap(r.minX + t.width / sx), y: snap(r.minY + t.height / sy)) }
        themes.place(part, r, keepUndo: first)
    }
}
