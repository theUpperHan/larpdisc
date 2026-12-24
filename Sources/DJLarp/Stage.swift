import SwiftUI
import UniformTypeIdentifiers

private let paper = Color(red: 0.95, green: 0.92, blue: 0.85)
private let ink = Color(red: 0.09, green: 0.08, blue: 0.08)
private let red = Color(red: 0.91, green: 0.24, blue: 0.13)
private let blue = Color(red: 0.12, green: 0.27, blue: 0.82)

private func poster(_ size: CGFloat) -> Font { .system(size: size, weight: .black).width(.compressed) }
private func small(_ size: CGFloat) -> Font { .system(size: size, weight: .bold).width(.condensed) }

enum Rank {
    static let all: [(Int, String)] = [
        (0, "HAS A SPOTIFY PLAYLIST"), (12, "OWNS ONE SLIPMAT"), (40, "OPENED FOR A FRIEND"),
        (100, "BIG IN THE GROUP CHAT"), (220, "IBIZA (LAYOVER)"), (450, "HEADLINER (IN MY HEAD)"),
    ]
    static func current(_ n: Int) -> Int { all.lastIndex { $0.0 <= n } ?? 0 }
}

struct Stage: View {
    @ObservedObject var booth: Booth
    var body: some View {
        TimelineView(.animation) { time in
            // Read outside GeometryReader: SwiftUI skips its closure when the captures look unchanged.
            let decks = booth.decks.map(\.view)
            GeometryReader { g in
                let size = min(g.size.width * 0.43, g.size.height * 0.5)
                VStack(spacing: 0) {
                    header(decks[0].reversals + decks[1].reversals)
                    Spacer(minLength: 8)
                    HStack(spacing: g.size.width * 0.04) {
                        DeckView(booth: booth, index: 0, now: time.date, view: decks[0], color: red, size: size)
                        DeckView(booth: booth, index: 1, now: time.date, view: decks[1], color: blue, size: size)
                    }
                    Spacer(minLength: 8)
                    footer
                }
                .padding(28)
                .frame(width: g.size.width, height: g.size.height)
            }
        }
        .background(paper)
        .foregroundStyle(ink)
        .allowsHitTesting(!booth.live)
    }

    private func header(_ scratches: Int) -> some View {
        let rank = Rank.current(scratches)
        return HStack(alignment: .top) {
            Text("DJ LARP").font(poster(76)).padding(.vertical, -10)
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(Rank.all[rank].1).font(poster(30))
                HStack(spacing: 4) {
                    ForEach(0..<Rank.all.count, id: \.self) { i in
                        Rectangle().fill(i <= rank ? red : ink.opacity(0.15)).frame(width: 30, height: 8)
                    }
                }
                Text("\(scratches) scratches").font(small(14)).monospacedDigit()
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                Text("A  \(Int((min(1, (1 - booth.fader) * 2) * 100).rounded()))%").foregroundStyle(red).lineLimit(1).fixedSize().frame(width: 110, alignment: .trailing)
                VStack(spacing: 2) {
                    Slide(value: booth.fader, color: ink) { booth.fader = $0 } reset: { booth.fader = 0.5 }
                        .frame(width: 340, height: 30)
                    Text("CROSSFADER  ← →   ↓ CENTRE").font(small(12)).foregroundStyle(ink.opacity(0.65))
                }
                Text("B  \(Int((min(1, booth.fader * 2) * 100).rounded()))%").foregroundStyle(blue).lineLimit(1).fixedSize().frame(width: 110, alignment: .leading)
            }
            .font(poster(26)).monospacedDigit()
            HStack {
                Button { booth.setLive(true) } label: {
                    Text(booth.live ? "LIVE. ESC TO STOP" : "PRESS RETURN TO GO LIVE")
                        .font(poster(24)).padding(.horizontal, 16).padding(.vertical, 5)
                        .foregroundStyle(paper).background(booth.live ? red : ink)
                }
                .buttonStyle(.plain)
                Text(booth.message ?? padText).font(small(14))
                Spacer()
                Text("1 finger tap: play    2 fingers: scratch    3 finger tap: cue    |    Z, / cut    1–0 records    S swap").font(small(14))
            }
        }
    }

    private var padText: String {
        switch booth.padCount {
        case 0: "No trackpad found"
        case 1: "1 trackpad: left half, right half"
        default: "2 trackpads. Unreasonable. Perfect."
        }
    }
}

struct DeckView: View {
    @ObservedObject var booth: Booth
    let index: Int
    let now: Date      // changes every frame, so the finger dots redraw too
    let view: Deck.View
    let color: Color
    let size: CGFloat
    @State private var dropping = false

    var body: some View {
        VStack(spacing: 8) {
            record.frame(width: size, height: size)
                .scaleEffect(dropping ? 1.04 : 1)
                .onDrop(of: [.fileURL], isTargeted: $dropping) { items in
                    guard let item = items.first else { return false }
                    _ = item.loadObject(ofClass: URL.self) { url, _ in
                        if let url { DispatchQueue.main.async { booth.load(url, deck: index) } }
                    }
                    return true
                }
            wave.frame(height: 34)
            HStack {
                Menu {
                    ForEach(Array(booth.crate.enumerated()), id: \.offset) { _, s in
                        Button(s.name) { booth.decks[index].load(s) }
                    }
                    Divider()
                    Button("Choose a file…") { booth.pickFile(deck: index) }
                } label: { Text(view.sound?.name ?? "EMPTY").font(small(16)).lineLimit(1) }
                .menuStyle(.button).buttonStyle(.plain)
                Spacer()
                Text(view.sound?.beat.map { String(format: "%.1f BPM", $0.bpm * view.tempo) } ?? "NO BEAT")
                    .font(poster(22)).monospacedDigit()
            }
            HStack(spacing: 6) {
                key(view.playing ? "PAUSE" : "PLAY", index == 0 ? "Q" : "P", on: view.playing, width: 84) { booth.togglePlay(index) }
                key("CUE", index == 0 ? "W" : "O", on: false, width: 62) { booth.decks[index].goToCue() }
                    .contextMenu { Button("Set cue here") { booth.decks[index].setCue() } }
                key("SYNC", index == 0 ? "E" : "I", on: synced, width: 68) { booth.toggleSync(index) }
                Slide(value: (view.tempo - 0.7) / 0.6, color: color) { booth.setTempo(index, 0.7 + $0 * 0.6) } reset: { booth.setTempo(index, 1) }
                    .frame(height: 30).padding(.leading, 6)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(String(format: "%+.1f%%", (view.tempo - 1) * 100)).font(small(14)).monospacedDigit()
                    Text(index == 0 ? "TEMPO  R F" : "TEMPO  U J").font(small(10)).foregroundStyle(ink.opacity(0.65))
                }.frame(width: 58, alignment: .trailing)
            }
        }
        .frame(width: max(size, 400))
    }

    private var synced: Bool { booth.follower == index && booth.decks.allSatisfy { $0.view.sound?.beat != nil } }

    private func key(_ title: String, _ hint: String, on: Bool, width: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title).font(poster(20))
                Text(hint).font(small(12)).opacity(0.7)
            }
            .frame(width: width, height: 32)
            .foregroundStyle(paper).background(on ? color : ink)
        }.buttonStyle(.plain)
    }

    private var record: some View {
        Canvas { c, s in
            let r = s.width / 2, mid = CGPoint(x: r, y: r)
            func ring(_ radius: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: mid.x - radius, y: mid.y - radius, width: radius * 2, height: radius * 2))
            }
            c.fill(ring(r), with: .color(ink))
            for i in 0..<26 {
                let k = CGFloat(i) / 26
                c.stroke(ring(r * (0.4 + 0.56 * k)), with: .color(.white.opacity(i % 6 == 0 ? 0.16 : 0.06)), lineWidth: 1)
            }
            // 33 1/3 rpm
            let angle = Angle.degrees((view.position * 200).truncatingRemainder(dividingBy: 360))
            var spin = c
            spin.translateBy(x: mid.x, y: mid.y); spin.rotate(by: angle)
            for side in [0.0, 180.0] {
                var glare = Path(); glare.move(to: .zero)
                glare.addArc(center: .zero, radius: r * 0.97, startAngle: .degrees(side - 13), endAngle: .degrees(side + 13), clockwise: false)
                spin.fill(glare, with: .color(.white.opacity(0.09)))
            }
            let label = r * 0.36
            spin.fill(Path(ellipseIn: CGRect(x: -label, y: -label, width: label * 2, height: label * 2)), with: .color(color))
            spin.draw(Text("LARP").font(poster(label * 0.62)).foregroundStyle(paper), at: CGPoint(x: 0, y: -label * 0.45))
            spin.draw(Text(index == 0 ? "SIDE A" : "SIDE B").font(small(label * 0.24)).foregroundStyle(paper), at: CGPoint(x: 0, y: label * 0.5))
            // The marker DJs tape on to find the sound again.
            spin.fill(Path(CGRect(x: -3, y: -r * 0.97, width: 6, height: r * 0.58)), with: .color(paper))
            c.fill(ring(r * 0.025), with: .color(paper))
            for f in booth.fingers(index) {
                let p = CGPoint(x: mid.x + CGFloat(f.x - 0.5) * r * 1.5, y: mid.y - CGFloat(f.y - 0.5) * r * 1.5)
                let d = r * 0.17
                let dot = Path(ellipseIn: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d))
                c.fill(dot, with: .color(paper)); c.stroke(dot, with: .color(color), lineWidth: r * 0.03)
            }
        }
    }

    private var wave: some View {
        Canvas { c, s in
            guard let sound = view.sound else { return }
            let n = sound.peaks.count, step = s.width / CGFloat(n)
            for (i, p) in sound.peaks.enumerated() {
                let h = max(2, CGFloat(p) * s.height)
                c.fill(Path(CGRect(x: CGFloat(i) * step, y: (s.height - h) / 2, width: step * 0.6, height: h)), with: .color(ink.opacity(0.55)))
            }
            let length = Double(sound.left.count) / sampleRate
            let cue = view.cue.truncatingRemainder(dividingBy: length) / length
            var flag = Path(); let cx = (cue < 0 ? cue + 1 : cue) * s.width
            flag.move(to: CGPoint(x: cx, y: 0)); flag.addLine(to: CGPoint(x: cx + 10, y: 0)); flag.addLine(to: CGPoint(x: cx, y: 10))
            c.fill(flag, with: .color(ink))
            var at = view.position.truncatingRemainder(dividingBy: length) / length
            if at < 0 { at += 1 }
            c.fill(Path(CGRect(x: at * s.width - 1.5, y: 0, width: 3, height: s.height)), with: .color(color))
        }
    }
}

/// Flat horizontal fader. Double-click to reset.
struct Slide: View {
    let value: Double
    let color: Color
    let change: (Double) -> Void
    let reset: () -> Void
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(ink.opacity(0.25)).frame(height: 5)
                Rectangle().fill(ink.opacity(0.5)).frame(width: 2, height: 14).offset(x: g.size.width / 2 - 1)
                RoundedRectangle(cornerRadius: 4).fill(color)
                    .overlay(Rectangle().fill(paper).frame(width: 2, height: 16))
                    .frame(width: 30, height: 26)
                    .offset(x: min(1, max(0, value)) * (g.size.width - 30))
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 1).onChanged {
                change(min(1, max(0, ($0.location.x - 15) / (g.size.width - 30))))
            })
            .onTapGesture(count: 2, perform: reset)
        }
    }
}
