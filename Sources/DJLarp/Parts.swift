import SwiftUI

/// EQ and filter for one deck. Drag up or down, double-click to reset.
struct Meters: View {
    let theme: Theme, deck: Deck, view: Deck.View, tint: Color, size: CGSize, scale: CGFloat
    private static let names = ["High", "Mid", "Low", "Filter"]

    private func value(_ k: Int) -> Double { k == 3 ? view.filter : { $0 < 0 ? $0 / 36 : $0 / 6 }(view.eq[2 - k]) }
    private func set(_ k: Int, _ v: Double) {
        let v = max(-1, min(1, abs(v) < 0.04 ? 0 : v))
        k == 3 ? deck.setFilter(v) : deck.setEQ(2 - k, v < 0 ? v * 36 : v * 6)      // down is a full kill, up a gentle 6 dB
    }
    var body: some View {
        let style = theme.w("meters.style"), small = max(10, 12 * scale)
        if style == "text" {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0..<4) { k in
                    let v = value(k), h = size.height / 4, shown = k == 3 ? Int((v * 100).rounded()) : Int(view.eq[2 - k].rounded())
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        theme.body.text(Meters.names[k], min(h * 0.86, 30 * scale)); theme.body.text("\(shown)", small).monospacedDigit().baselineOffset(h * 0.26); Spacer(minLength: 0)
                    }
                    .foregroundStyle(v == 0 ? theme.color("keyText") : tint).frame(height: h).contentShape(Rectangle())
                    .modifier(Turn(value: v) { set(k, $0) })
                }
            }
        } else {
            HStack(spacing: 7 * scale) {
                ForEach(0..<4) { k in
                    VStack(spacing: 4) {
                        Group {
                            if style == "knobs" { knob(value(k)) } else {
                                GeometryReader { g in
                                    let v = value(k), mid = g.size.height / 2, y = mid - CGFloat(v) * mid
                                    ZStack(alignment: .top) {
                                        Rectangle().fill(theme.color("text").opacity(0.17))
                                        Rectangle().fill(tint).frame(height: g.size.height - y).offset(y: y)
                                        Rectangle().fill(theme.color("text")).frame(height: 1).offset(y: mid)
                                    }
                                }
                            }
                        }
                        .contentShape(Rectangle()).modifier(Turn(value: value(k)) { set(k, $0) })
                        theme.body.text(["Hi", "Mid", "Low", "Filt"][k], max(9.5, 11 * scale)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .accessibilityElement(children: .ignore).accessibilityLabel(Meters.names[k]).accessibilityValue("\(Int(value(k) * 100))%")
                }
            }.foregroundStyle(theme.color("text"))
        }
    }
    private func knob(_ v: Double) -> some View {
        Canvas { c, s in
            let mid = CGPoint(x: s.width / 2, y: s.height / 2), r = min(s.width, s.height) / 2 - 3
            func arc(_ a: Double, _ b: Double) -> Path { Path { $0.addArc(center: mid, radius: r, startAngle: .degrees(a - 90), endAngle: .degrees(b - 90), clockwise: false) } }
            c.stroke(arc(-135, 135), with: .color(theme.color("text").opacity(0.25)), lineWidth: 4)
            if abs(v) > 0.01 { c.stroke(arc(min(0, v * 135), max(0, v * 135)), with: .color(tint), lineWidth: 4) }
            c.translateBy(x: mid.x, y: mid.y); c.rotate(by: .degrees(v * 135))
            c.fill(Path(CGRect(x: -1.5, y: -r, width: 3, height: r * 0.7)), with: .color(theme.color("text")))
        }
    }
}

private struct Turn: ViewModifier {
    let value: Double, change: (Double) -> Void
    @State private var from: Double?
    func body(content: Content) -> some View {
        content.gesture(DragGesture(minimumDistance: 1).onChanged {
            if from == nil { from = value }
            change(from! - $0.translation.height / 70)
        }.onEnded { _ in from = nil }).onTapGesture(count: 2) { change(0) }
    }
}

/// Crossfader. Left is A, right is B.
struct Fader: View {
    @ObservedObject var booth: Booth
    let theme: Theme, scale: CGFloat
    var body: some View {
        let l = Booth.levels(booth.fader, sharp: booth.sharp), style = theme.w("fader.style")
        GeometryReader { g in
            let grip = style == "split" ? 10 * scale : style == "line" ? g.size.height * 0.9 : 26 * scale
            let x = booth.fader * (g.size.width - grip)
            ZStack(alignment: .leading) {
                if style == "split" {
                    HStack(spacing: 0) {
                        half("A \(Int((l.a * 100).rounded()))", 0, l.a, .leading); half("\(Int((l.b * 100).rounded())) B", 1, l.b, .trailing)
                    }
                    Rectangle().fill(theme.color("needle")).frame(width: grip).offset(x: x)
                } else {
                    Rectangle().fill(theme.color("text")).frame(height: 2)
                    if style == "line" { Circle().fill(theme.color("accent")).frame(width: grip, height: grip).offset(x: x) }
                    else {
                        Rectangle().fill(theme.color("text").opacity(0.5)).frame(width: 2, height: g.size.height * 0.5).offset(x: g.size.width / 2 - 1)
                        Rectangle().fill(theme.color("accent")).frame(width: grip, height: g.size.height * 0.9).offset(x: x)
                    }
                }
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 1).onChanged { booth.fader = min(1, max(0, ($0.location.x - grip / 2) / (g.size.width - grip))) })
            .onTapGesture(count: 2) { booth.fader = 0.5 }
        }
        .accessibilityElement().accessibilityLabel("Crossfader").accessibilityValue("A \(Int(l.a * 100))%, B \(Int(l.b * 100))%")
    }
    private func half(_ s: String, _ i: Int, _ level: Double, _ edge: Alignment) -> some View {
        ZStack(alignment: edge) {
            theme.deck(i).opacity(0.25 + 0.75 * level)
            theme.display.text(s, 44 * scale).monospacedDigit().lineLimit(1).minimumScaleFactor(0.4).foregroundStyle(level > 0.45 ? theme.on(i) : theme.color("text")).padding(.horizontal, 14 * scale)
        }
    }
}

struct TempoSlide: View {
    let theme: Theme, value: Double, tint: Color, scale: CGFloat
    let change: (Double) -> Void
    var body: some View {
        GeometryReader { g in
            let w = 12 * scale, x = min(1, max(0, (value - 0.7) / 0.6)) * (g.size.width - w)
            ZStack(alignment: .leading) {
                Rectangle().fill(theme.color("text").opacity(0.5)).frame(height: 2)
                Rectangle().fill(theme.color("text")).frame(width: 2, height: 12 * scale).offset(x: g.size.width / 2 - 1)
                Rectangle().fill(tint).frame(width: w, height: 22 * scale).offset(x: x)
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 1).onChanged { change(0.7 + min(1, max(0, ($0.location.x - w / 2) / (g.size.width - w))) * 0.6) })
            .onTapGesture(count: 2) { change(1) }
        }
        .accessibilityElement().accessibilityLabel("Tempo").accessibilityValue(String(format: "%+.1f%%", (value - 1) * 100))
    }
}

/// Close-up of one track around the needle, in real time: when two decks are in sync, their beat lines meet.
struct CloseUp: View {
    let theme: Theme, view: Deck.View, color: Color, now: Date
    var body: some View {
        Canvas { c, s in
            guard let sound = view.sound else { return }
            let span = 6.0 * view.tempo, length = sound.seconds, perPoint = span / s.width, line = theme.color("text")
            func x(_ t: Double) -> CGFloat { s.width / 2 + (t - view.position) / perPoint }
            let from = view.position - span / 2, to = view.position + span / 2
            if let loop = view.loop { c.fill(Path(CGRect(x: x(loop.start), y: 0, width: loop.length / perPoint, height: s.height)), with: .color(color.opacity(0.3))) }
            var bars = Path()
            let bar = theme.n("closeup.bar"), step = bar + theme.n("closeup.space"), count = sound.detail.count
            let each = max(1, Int((Double(step) * perPoint * Sound.detailRate).rounded(.up)))
            // Bars are pinned to the track, not the screen, so they slide without shimmering.
            let size = Double(step) * perPoint
            var t = (from / size).rounded(.down) * size
            while t < to {
                defer { t += size }
                if sound.oneShot, t < 0 || t >= length { continue }
                var k = Int((t * Sound.detailRate).rounded(.down)) % count; if k < 0 { k += count }
                var p: Float = 0
                for j in k..<min(count, k + each) { p = max(p, sound.detail[j]) }
                let h = max(1.5, CGFloat(min(1, p * sound.trim)) * s.height * 0.94)
                bars.addRect(CGRect(x: x(t), y: (s.height - h) / 2, width: bar, height: h))
            }
            c.fill(bars, with: .color(color))
            if let b = sound.beat {
                let beat = 60 / b.bpm
                var n = ((from - b.offset) / beat).rounded(.up)
                while b.offset + n * beat < to {
                    let strong = Int(n) % 4 == 0
                    c.fill(Path(CGRect(x: x(b.offset + n * beat), y: 0, width: strong ? 2 : 1, height: s.height)), with: .color(line.opacity(strong ? 0.8 : 0.35)))
                    n += 1
                }
            }
            c.fill(Path(CGRect(x: s.width / 2 - 2, y: 0, width: 4, height: s.height)), with: .color(line))
        }
    }
}

/// Whole track with pads, cue and playhead. Click to jump.
struct Overview: View {
    let theme: Theme, deck: Deck, view: Deck.View, tint: Color, now: Date
    var body: some View {
        GeometryReader { g in
            Canvas { c, s in
                guard let sound = view.sound else { return }
                func x(_ t: Double) -> CGFloat { let f = (t / sound.seconds).truncatingRemainder(dividingBy: 1); return (f < 0 ? f + 1 : f) * s.width }
                var bars = Path(); let n = min(sound.peaks.count, Int(s.width / 2)), step = s.width / CGFloat(max(1, n))
                for i in 0..<n {
                    let h = max(1, CGFloat(min(1, sound.peaks[i * sound.peaks.count / n] * sound.trim)) * s.height)
                    bars.addRect(CGRect(x: CGFloat(i) * step, y: (s.height - h) / 2, width: step * 0.6, height: h))
                }
                c.fill(bars, with: .color(theme.color("text").opacity(0.55)))
                for t in view.pads.compactMap({ $0 }) { c.fill(Path(CGRect(x: x(t), y: 0, width: 4, height: 4)), with: .color(tint)) }
                c.fill(Path(CGRect(x: x(view.cue), y: s.height - 4, width: 6, height: 4)), with: .color(theme.color("text")))
                c.fill(Path(CGRect(x: x(view.position) - 1, y: 0, width: 3, height: s.height)), with: .color(tint))
            }
            .contentShape(Rectangle())
            .onTapGesture { at in if let s = view.sound { deck.jump(to: at.x / g.size.width * s.seconds) } }
        }
    }
}
