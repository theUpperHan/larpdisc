import SwiftUI

let paper = Color(red: 0.95, green: 0.92, blue: 0.85)
let ink = Color(red: 0.09, green: 0.08, blue: 0.08)
let red = Color(red: 0.91, green: 0.24, blue: 0.13)
let blue = Color(red: 0.12, green: 0.27, blue: 0.82)

func poster(_ size: CGFloat) -> Font { .system(size: size, weight: .black).width(.compressed) }
func small(_ size: CGFloat) -> Font { .system(size: size, weight: .bold).width(.condensed) }

/// A flat key with its keyboard shortcut.
struct Key: View {
    var title: String, hint = "", on = false, color = red, size: CGFloat = 18
    let action: () -> Void
    var body: some View {
        Button(action: action) { KeyFace(title: title, hint: hint, on: on, color: color, size: size) }.buttonStyle(.plain)
    }
}

struct KeyFace: View {
    var title: String, hint = "", on = false, color = red, size: CGFloat = 18
    var body: some View {
        HStack(spacing: 5) {
            Text(title).font(poster(size)).minimumScaleFactor(0.6)
            if !hint.isEmpty { Text(hint).font(small(11)).opacity(0.75) }
        }
        .lineLimit(1).padding(.horizontal, 3)
        .frame(maxWidth: .infinity).frame(height: size + 12)
        .foregroundStyle(paper).background(on ? color : ink)
        .contentShape(Rectangle())
    }
}

/// Drag up or down. Double-click to reset.
struct Knob: View {
    let title: String, value: Double, color: Color      // -1...1
    let change: (Double) -> Void
    @State private var from: Double?
    var body: some View {
        VStack(spacing: 2) {
            Canvas { c, s in
                let mid = CGPoint(x: s.width / 2, y: s.height / 2), r = s.width / 2 - 3
                func arc(_ a: Double, _ b: Double) -> Path {
                    Path { $0.addArc(center: mid, radius: r, startAngle: .degrees(a - 90), endAngle: .degrees(b - 90), clockwise: false) }
                }
                c.stroke(arc(-135, 135), with: .color(ink.opacity(0.2)), lineWidth: 5)
                let v = max(-1, min(1, value)) * 135
                if abs(v) > 1 { c.stroke(arc(min(0, v), max(0, v)), with: .color(color), lineWidth: 5) }
                c.fill(Path(ellipseIn: CGRect(x: mid.x - r + 5, y: mid.y - r + 5, width: 2 * r - 10, height: 2 * r - 10)), with: .color(ink))
                c.translateBy(x: mid.x, y: mid.y); c.rotate(by: .degrees(v))
                c.fill(Path(CGRect(x: -1.5, y: -r + 6, width: 3, height: r * 0.45)), with: .color(paper))
            }
            .frame(width: 46, height: 46)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 1).onChanged {
                if from == nil { from = value }
                change(max(-1, min(1, from! - $0.translation.height / 90)))
            }.onEnded { _ in from = nil })
            .onTapGesture(count: 2) { change(0) }
            .accessibilityLabel(title).accessibilityValue("\(Int(value * 100))%")
            Text(title).font(small(11))
        }
    }
}

/// Flat horizontal fader. Double-click to reset.
struct Slide: View {
    let value: Double, color: Color
    let change: (Double) -> Void
    let reset: () -> Void
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(ink.opacity(0.25)).frame(height: 5)
                Rectangle().fill(ink.opacity(0.5)).frame(width: 2, height: 14).offset(x: g.size.width / 2 - 1)
                RoundedRectangle(cornerRadius: 4).fill(color)
                    .overlay(Rectangle().fill(paper).frame(width: 2, height: 16))
                    .frame(width: 28, height: 26)
                    .offset(x: min(1, max(0, value)) * (g.size.width - 28))
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 1).onChanged {
                change(min(1, max(0, ($0.location.x - 14) / (g.size.width - 28))))
            })
            .onTapGesture(count: 2, perform: reset)
        }
    }
}

/// Close-up of one track around the needle, in real time: when two decks are in sync, their beat lines meet.
struct CloseUp: View {
    let view: Deck.View, color: Color, now: Date
    var body: some View {
        Canvas { c, s in
            guard let sound = view.sound else { return }
            let span = 6.0 * view.tempo, length = sound.seconds, perPoint = span / s.width
            func x(_ t: Double) -> CGFloat { s.width / 2 + (t - view.position) / perPoint }
            let from = view.position - span / 2, to = view.position + span / 2
            if let loop = view.loop {
                c.fill(Path(CGRect(x: x(loop.start), y: 0, width: loop.length / perPoint, height: s.height)), with: .color(color.opacity(0.2)))
            }
            if let b = sound.beat {
                let beat = 60 / b.bpm
                var n = ((from - b.offset) / beat).rounded(.up)
                while b.offset + n * beat < to {
                    let strong = Int(n) % 4 == 0
                    c.fill(Path(CGRect(x: x(b.offset + n * beat), y: 0, width: strong ? 2 : 1, height: s.height)), with: .color(ink.opacity(strong ? 0.5 : 0.22)))
                    n += 1
                }
            }
            var bars = Path()
            let step: CGFloat = 3, count = sound.detail.count, each = max(1, Int((Double(step) * perPoint * Sound.detailRate).rounded(.up)))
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
                bars.addRect(CGRect(x: x(t), y: (s.height - h) / 2, width: 2, height: h))
            }
            c.fill(bars, with: .color(color))
            c.fill(Path(CGRect(x: s.width / 2 - 1.5, y: 0, width: 3, height: s.height)), with: .color(ink))
        }
        .background(ink.opacity(0.06))
    }
}
