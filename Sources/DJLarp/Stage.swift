import SwiftUI
import UniformTypeIdentifiers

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
        TimelineView(.animation(minimumInterval: 1.0 / 60)) { time in
            // Read outside GeometryReader: SwiftUI skips its closure when the captures look unchanged.
            let decks = booth.decks.map(\.view)
            GeometryReader { g in
                let column = (g.size.width - 56 - 220 - 48) / 2
                let record = min(column, g.size.height - 478)
                VStack(spacing: 0) {
                    header(decks[0].reversals + decks[1].reversals, time.date)
                    VStack(spacing: 4) {
                        CloseUp(view: decks[0], color: red, now: time.date)
                        CloseUp(view: decks[1], color: blue, now: time.date)
                    }
                    .frame(height: 92).padding(.top, 10)
                    Spacer(minLength: 10)
                    HStack(alignment: .bottom, spacing: 24) {
                        DeckView(booth: booth, index: 0, now: time.date, view: decks[0], color: red, size: record).frame(width: column)
                        Mixer(booth: booth, decks: decks, now: time.date).frame(width: 220)
                        DeckView(booth: booth, index: 1, now: time.date, view: decks[1], color: blue, size: record).frame(width: column)
                    }
                    Spacer(minLength: 10)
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

    private func header(_ scratches: Int, _ now: Date) -> some View {
        let rank = Rank.current(scratches)
        return HStack(alignment: .center) {
            Text("DJ LARP").font(poster(60)).padding(.vertical, -10)
            if let since = booth.recordingSince {
                let s = Int(now.timeIntervalSince(since))
                Text(String(format: "REC %d:%02d", s / 60, s % 60)).font(poster(24)).monospacedDigit()
                    .padding(.horizontal, 10).padding(.vertical, 2).foregroundStyle(paper).background(red).padding(.leading, 12)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(Rank.all[rank].1).font(poster(26))
                HStack(spacing: 4) {
                    Text("\(scratches) scratches").font(small(13)).monospacedDigit().padding(.trailing, 6)
                    ForEach(0..<Rank.all.count, id: \.self) { i in
                        Rectangle().fill(i <= rank ? red : ink.opacity(0.15)).frame(width: 26, height: 7)
                    }
                }
            }
        }
        .frame(height: 52)
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Button { booth.setLive(true) } label: {
                Text(booth.live ? "LIVE. ESC TO STOP" : "PRESS RETURN TO GO LIVE")
                    .font(poster(24)).padding(.horizontal, 16).padding(.vertical, 5)
                    .foregroundStyle(paper).background(booth.live ? red : ink)
            }
            .buttonStyle(.plain)
            if booth.live, booth.lesson < Booth.lessons.count {
                Text("\(booth.lesson + 1)/\(Booth.lessons.count)").font(small(16)).foregroundStyle(red)
                Text(Booth.lessons[booth.lesson]).font(poster(26))
                Spacer()
            } else {
                Text(booth.message ?? padText).font(small(14))
                Spacer()
                Text("1 finger: tap to play, slide to filter     2 fingers: scratch     3 finger tap: cue     S swap sides").font(small(13))
                if booth.lesson > 0, !booth.live {
                    Button("Teach me again") { booth.lesson = 0 }.buttonStyle(.plain).font(small(13)).underline()
                }
            }
        }
        .frame(height: 38)
    }

    private var padText: String {
        switch booth.padCount {
        case 0: "No trackpad found"
        case 1: "1 trackpad: left half, right half"
        default: "2 trackpads. Unreasonable. Perfect."
        }
    }
}

struct Mixer: View {
    @ObservedObject var booth: Booth
    let decks: [Deck.View], now: Date
    var body: some View {
        VStack(spacing: 8) {
            Key(title: booth.follower == nil ? "AUTO SYNC OFF" : "AUTO SYNC ON", hint: "B", on: booth.follower != nil, size: 16) { booth.toggleAutoSync() }
            Text(booth.syncStatus).font(small(12)).monospacedDigit().padding(.bottom, 4)
            HStack(spacing: 34) { strip(0, red); strip(1, blue) }
            HStack(spacing: 6) {
                Key(title: booth.sharp ? "SHARP" : "SMOOTH", hint: "V", on: booth.sharp, color: ink, size: 16) { booth.sharp.toggle() }
                Key(title: booth.recordingSince == nil ? "REC" : "STOP", hint: "⌘R", on: booth.recordingSince != nil, size: 16) { booth.toggleRecording() }
            }
            let level = Booth.levels(booth.fader, sharp: booth.sharp)
            HStack {
                Text("A \(Int((level.a * 100).rounded()))%").foregroundStyle(red)
                Spacer()
                Text("B \(Int((level.b * 100).rounded()))%").foregroundStyle(blue)
            }.font(poster(22)).monospacedDigit()
            Slide(value: booth.fader, color: ink) { booth.fader = $0 } reset: { booth.fader = 0.5 }.frame(height: 30)
            Text("CROSSFADER  ← →   ↓ CENTRE").font(small(11))
        }
    }

    private func strip(_ i: Int, _ color: Color) -> some View {
        let d = booth.decks[i]
        return VStack(spacing: 5) {
            // Down is a full kill, up is a gentle +6 dB.
            ForEach([(2, "HIGH"), (1, "MID"), (0, "LOW")], id: \.0) { band, name in
                Knob(title: name, value: decks[i].eq[band] < 0 ? decks[i].eq[band] / 36 : decks[i].eq[band] / 6, color: color) {
                    d.setEQ(band, $0 < 0 ? $0 * 36 : $0 * 6)
                }
            }
            Knob(title: "FILTER", value: decks[i].filter, color: color) { d.setFilter(abs($0) < 0.05 ? 0 : $0) }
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

    private func hint(_ a: String, _ b: String) -> String { index == 0 ? a : b }

    var body: some View {
        let deck = booth.decks[index]
        VStack(spacing: 7) {
            record.frame(width: size, height: size)
                .scaleEffect(dropping ? 1.04 : 1)
                .onDrop(of: [.fileURL], isTargeted: $dropping) { items in
                    guard let item = items.first else { return false }
                    _ = item.loadObject(ofClass: URL.self) { url, _ in
                        if let url { DispatchQueue.main.async { booth.load(url, deck: index) } }
                    }
                    return true
                }
            wave.frame(height: 26)
            HStack {
                Menu {
                    ForEach(Array(booth.crate.enumerated()), id: \.offset) { _, s in
                        Button(s.name) { booth.put(s, on: index) }
                    }
                    Divider()
                    Button("Choose a file…") { booth.pickFile(deck: index) }
                    if let s = view.sound, s.beat != nil {
                        Divider()
                        Button("Beat is off: shift half a beat") { s.fixBeat(shift: 0.5) }
                        Button("BPM is half: double it") { s.fixBeat(scale: 2) }
                        Button("BPM is double: halve it") { s.fixBeat(scale: 0.5) }
                    }
                } label: { Text(view.sound?.name ?? "EMPTY").font(small(16)).lineLimit(1) }
                .menuStyle(.button).buttonStyle(.plain)
                Text(hint("5 NEXT", "6 NEXT")).font(small(11)).opacity(0.65)
                Spacer()
                Text(view.sound?.beat.map { String(format: "%.1f BPM", $0.bpm * view.tempo) } ?? "NO BEAT")
                    .font(poster(22)).monospacedDigit()
            }
            HStack(spacing: 5) {
                Key(title: view.playing ? "PAUSE" : "PLAY", hint: hint("Q", "P"), on: view.playing, color: color, size: 20) { booth.togglePlay(index) }
                Key(title: "CUE", hint: hint("W", "O"), size: 20) { deck.goToCue() }
                    .contextMenu { Button("Set cue here") { deck.setCue() } }
                Key(title: "SYNC", hint: hint("E", "I"), on: synced, color: color, size: 20) { booth.toggleSync(index) }
                Slide(value: (view.tempo - 0.7) / 0.6, color: color) { booth.setTempo(index, 0.7 + $0 * 0.6) } reset: { booth.setTempo(index, 1) }
                    .frame(width: 92, height: 30)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(String(format: "%+.1f%%", (view.tempo - 1) * 100)).font(small(13)).monospacedDigit()
                    Text(hint("TEMPO R F", "TEMPO U J")).font(small(10))
                }.fixedSize().frame(width: 52, alignment: .trailing)
            }
            HStack(spacing: 5) {
                ForEach(0..<4, id: \.self) { i in
                    let set = view.pads[i] != nil
                    Key(title: name(i), hint: index == 0 ? "\(i + 1)" : ["7", "8", "9", "0"][i], on: set, color: color) { booth.pad(index, i) }
                        .contextMenu { Button("Clear") { deck.clearPad(i) } }
                }
            }
            HStack(spacing: 5) {
                HStack(spacing: 1) {
                    Key(title: "−", size: 16) { booth.resizeLoop(index, by: 0.5) }.frame(width: 22)
                    Key(title: "LOOP \(beats(booth.loopBeats[index]))", hint: hint("D", "K"), on: view.loop != nil, color: color, size: 16) { booth.toggleLoop(index) }
                    Key(title: "+", size: 16) { booth.resizeLoop(index, by: 2) }.frame(width: 22)
                }.frame(minWidth: 122)
                Key(title: "KEY", hint: hint("G", "H"), on: view.keyLock, color: color, size: 16) { deck.setKeyLock(!view.keyLock) }
                    .help("Key lock: tempo changes, pitch doesn't")
                Key(title: "SLIP", hint: hint("T", "Y"), on: view.slip, color: color, size: 16) { deck.setSlip(!view.slip) }
                Key(title: view.cut == .off ? "CUT" : view.cut.name, hint: hint("X", "."), on: view.cut != .off, color: color, size: 16) { booth.nextCut(index) }
                KeyFace(title: "ECHO", hint: hint("C", "M"), on: view.echo, color: color, size: 16)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { _ in deck.setEcho(true) }.onEnded { _ in deck.setEcho(false) })
            }
        }
    }

    private func name(_ i: Int) -> String {
        guard let at = view.pads[i], let s = view.sound else { return "SET" }
        return i < s.padNames.count && abs(s.cues[i] - at) < 0.001 ? s.padNames[i] : "PAD"
    }
    private func beats(_ b: Double) -> String { b == 0.25 ? "¼" : b == 0.5 ? "½" : "\(Int(b))" }
    private var synced: Bool { booth.follower == index && booth.decks.allSatisfy { $0.view.sound?.beat != nil } }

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

    /// Whole track with pads and playhead. Click to jump.
    private var wave: some View {
        GeometryReader { g in
            Canvas { c, s in
                guard let sound = view.sound else { return }
                let length = sound.seconds
                func x(_ t: Double) -> CGFloat {
                    let f = (t / length).truncatingRemainder(dividingBy: 1)
                    return (f < 0 ? f + 1 : f) * s.width
                }
                var bars = Path(); let step = s.width / CGFloat(sound.peaks.count)
                for (i, p) in sound.peaks.enumerated() {
                    let h = max(1.5, CGFloat(min(1, p * sound.trim)) * s.height)
                    bars.addRect(CGRect(x: CGFloat(i) * step, y: (s.height - h) / 2, width: step * 0.6, height: h))
                }
                c.fill(bars, with: .color(ink.opacity(0.45)))
                for t in view.pads.compactMap({ $0 }) {
                    let at = x(t)
                    c.fill(Path { $0.move(to: CGPoint(x: at, y: 0)); $0.addLine(to: CGPoint(x: at + 9, y: 0)); $0.addLine(to: CGPoint(x: at, y: 9)) }, with: .color(color))
                }
                c.fill(Path(CGRect(x: x(view.cue), y: s.height - 5, width: 8, height: 5)), with: .color(ink))
                c.fill(Path(CGRect(x: x(view.position) - 1.5, y: 0, width: 3, height: s.height)), with: .color(color))
            }
            .contentShape(Rectangle())
            .onTapGesture { at in
                if let s = view.sound { booth.decks[index].jump(to: at.x / g.size.width * s.seconds) }
            }
        }
    }
}
