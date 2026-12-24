import SwiftUI

/// Two trackpads seen from above, where they are on your desk. Each one has a record on it, and the arm draws what your hand does.
/// Both lines run to the middle, so you can see one hand answer the other.
struct HandsArt: View {
    let theme: Theme, decks: [Deck.View], traces: [Trace], fingers: [[Finger]], now: Date, scale: CGFloat
    var one = false      // both hands on a single trackpad

    var body: some View {
        Canvas { c, s in
            let gap = 20 * scale, h = s.height - gap, between = one ? 0 : gap, w = (s.width - gap * 2 - between) / 2
            let both = StageArt.titles(c, theme, decks, scale, rooms: [0, 1].map { _ in room(CGSize(width: w, height: h)) })
            for i in 0...1 { pad(c, i, both, CGRect(x: i == 0 ? gap : gap + between + w, y: 0, width: w, height: h), s) }
        }
    }

    private func circle(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }

    /// How wide a name can be. It sits in the corner below the needle, where the record is already curving away.
    private func room(_ pad: CGSize) -> CGFloat {
        let r = radius(pad), top = pad.height - 30 * scale - theme.n("title.size") * scale * 1.02 * CGFloat(theme.n("title.lines").rounded()), down = top - pad.height / 2
        let edge = down >= r ? 0 : r + 26 * scale + (r * r - max(0, down) * max(0, down)).squareRoot()
        return pad.width - edge - (26 + 26) * scale
    }
    private func radius(_ pad: CGSize) -> CGFloat { min(pad.height * 0.40, pad.width * 0.325) }

    private func pad(_ c: GraphicsContext, _ i: Int, _ both: (size: CGFloat, words: [[String]]), _ box: CGRect, _ s: CGSize) {
        let inward: CGFloat = i == 0 ? 1 : -1, paper = theme.color("record"), ink = theme.color("needle"), deck = theme.deck(i), d = decks[i], trace = traces[i]
        // One pad is the two halves with nothing between them but a dashed line.
        let round = 34 * scale, left = one && i == 1 ? 0 : round, right = one && i == 0 ? 0 : round
        let shape = UnevenRoundedRectangle(topLeadingRadius: left, bottomLeadingRadius: left, bottomTrailingRadius: right, topTrailingRadius: right).path(in: one ? box.insetBy(dx: -0.5, dy: 0) : box)
        c.fill(shape, with: .color(paper))
        if one, i == 1 { c.stroke(Path { $0.move(to: CGPoint(x: box.minX, y: box.minY + 14 * scale)); $0.addLine(to: CGPoint(x: box.minX, y: box.maxY - 14 * scale)) }, with: .color(ink.opacity(0.4)), style: StrokeStyle(lineWidth: 2 * scale, lineCap: .round, dash: [9 * scale, 11 * scale])) }
        var p = c; p.clip(to: shape)

        // The record, on the outer side, with the pad showing all round it
        let r = radius(box.size), mid = CGPoint(x: (i == 0 ? box.minX : box.maxX) + inward * (r + 26 * scale), y: box.midY)
        p.fill(circle(mid, r), with: .color(deck))
        var t = p; t.translateBy(x: mid.x, y: mid.y); t.rotate(by: .degrees((d.position * 200).truncatingRemainder(dividingBy: 360)))
        for k in 0..<3 { var q = t; q.rotate(by: .degrees(Double(k) * 120)); q.fill(Path(CGRect(x: -r * 0.028, y: -r * 0.93, width: r * 0.056, height: r * (k == 0 ? 0.52 : 0.16))), with: .color(paper)) }
        p.fill(circle(mid, r * 0.27), with: .color(paper)); p.fill(circle(mid, r * 0.05), with: .color(deck))

        // The needle sits on the inner rim and rides up and down with the hand
        let middle = box.minY + box.height * 0.60, reach = Trace.reach * scale, needleX = mid.x + inward * r * 0.93
        func height(_ y: Double) -> CGFloat { middle - reach * CGFloat(Trace.swing(y)) }
        let needle = CGPoint(x: needleX, y: height(trace.y))

        // Name and tempo. They leave when a hand arrives.
        let corner = CGRect(x: i == 0 ? box.maxX - 26 * scale - room(box.size) : box.minX + 26 * scale, y: box.minY, width: room(box.size), height: box.height)
        if trace.calm > 0.01 { name(p, i, both, corner, trace.calm) }

        // The line. Thick while the record sounds, thin while it's cut. A still hand is a flat stretch.
        let clock = ProcessInfo.processInfo.systemUptime, pace = Trace.pace * scale, lights = theme.w("stage.line") == "lights"
        var line = Path(), whole = Path(), open = false, drawn = false, stroke = -1
        let dots = trace.dots
        for (k, dot) in dots.enumerated() where dot.n % 2 == 0 {
            // The touch frames come unevenly, so each point leans on its neighbours.
            let near = dots[max(0, k - 3)...min(dots.count - 1, k + 3)].filter { $0.stroke == dot.stroke }, y = near.reduce(0) { $0 + $1.y } / Double(near.count)
            let x = needleX + inward * CGFloat(clock - dot.time) * pace
            guard inward * (s.width / 2 - x) > 0 else { open = false; drawn = false; continue }
            let q = CGPoint(x: x, y: height(y))
            if drawn, stroke == dot.stroke { whole.addLine(to: q) } else { whole.move(to: q); open = false }
            drawn = true; stroke = dot.stroke
            if dot.shut { open = false; continue }
            if open { line.addLine(to: q) } else { line.move(to: q) }
            open = true
        }
        // Drawn on the table, not on the pad: it runs over the edge until it meets the other hand's.
        if lights {
            if trace.calm > 0.01 { garland(c, i, from: needle, inward, s, box, trace.calm) }
            c.stroke(whole, with: .color(wire), style: StrokeStyle(lineWidth: 4 * scale, lineJoin: .round))
            // Bulbs are fixed to the wire, so they travel with it. Each keeps the sound it was drawn with.
            for (a, b) in zip(dots, dots.dropFirst()) where a.stroke == b.stroke {
                let k = (b.along / HandsArt.spacing).rounded(.down); guard k > (a.along / HandsArt.spacing).rounded(.down) else { continue }
                let x = needleX + inward * CGFloat(clock - b.time) * pace; guard inward * (s.width / 2 - x) > 0 else { continue }
                bulb(c, CGPoint(x: x, y: height(b.y)), Int(k), b.loud > 0.02 ? 0.3 + 0.7 * b.loud.squareRoot() : 0)
            }
        } else {
            c.stroke(whole, with: .color(ink), style: StrokeStyle(lineWidth: 3 * scale, lineJoin: .round))
            c.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: 15 * scale, lineCap: .butt, lineJoin: .round))
        }

        arm(c, needle, CGPoint(x: needleX - inward * 78 * scale, y: box.minY + 44 * scale), inward, ink, paper)

        // Your fingers, where they are on the real trackpad
        for f in fingers[i] {
            let q = CGPoint(x: box.minX + CGFloat(f.x) * box.width, y: box.minY + CGFloat(1 - f.y) * box.height)
            p.fill(circle(q, 31 * scale), with: .color(paper)); p.fill(circle(q, 25 * scale), with: .color(ink))
        }
    }

    // MARK: Lights

    private static let spacing = 50.0
    private var wire: Color { theme.color("key") }
    private var bulbs: [Color] {
        let named = theme.w("stage.bulbs").split(whereSeparator: { " ,".contains($0) }).compactMap { Theme.hex(String($0)) }
        return named.isEmpty ? [theme.color("accent")] : named
    }

    /// Nobody scratching: the string hangs from one arm to the other, and the song runs along it.
    private func garland(_ c: GraphicsContext, _ i: Int, from a: CGPoint, _ inward: CGFloat, _ s: CGSize, _ box: CGRect, _ calm: Double) {
        var c = c; c.opacity = calm
        let end = CGPoint(x: s.width / 2, y: box.minY + 118 * scale), steps = 160
        func at(_ u: CGFloat) -> CGPoint { CGPoint(x: a.x + (end.x - a.x) * u, y: a.y + (end.y - a.y) * u * u + 34 * scale * sin(u * .pi)) }
        var rope = Path(); rope.move(to: a); for k in 1...steps { rope.addLine(to: at(CGFloat(k) / CGFloat(steps))) }
        c.stroke(rope, with: .color(wire), style: StrokeStyle(lineWidth: 4 * scale, lineJoin: .round))
        let d = decks[i], t = now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1_000)
        var length = 0.0, last = a, k = 0
        for step in 1...steps {
            let p = at(CGFloat(step) / CGFloat(steps)); length += hypot(p.x - last.x, p.y - last.y) / scale; last = p
            guard length >= (Double(k) + 0.9) * HandsArt.spacing, abs(end.x - p.x) > 20 * scale else { continue }
            let level = d.playing ? 0.15 + 0.85 * Trace.loud(d, at: d.position - Double(k) * 0.055) : 0.75 + 0.22 * sin(t * 1.4 + Double(k * 5 + i * 3))
            bulb(c, p, k + i, level); k += 1
        }
    }

    /// A bulb hanging off the wire. Off, it's dark glass; on, it lights the pad around it.
    private func bulb(_ c: GraphicsContext, _ p: CGPoint, _ k: Int, _ level: Double) {
        let u = scale, colors = bulbs, color = colors[((k % colors.count) + colors.count) % colors.count], level = min(1, max(0, level)), mid = CGPoint(x: p.x, y: p.y + 19 * u)
        if level > 0.03 {
            var g = c; g.blendMode = .plusLighter
            g.fill(circle(mid, 58 * u), with: .radialGradient(Gradient(colors: [color.opacity(0.55 * level), color.opacity(0.14 * level), color.opacity(0)]), center: mid, startRadius: 0, endRadius: 58 * u))
        }
        let glass = Path { q in
            q.move(to: CGPoint(x: p.x - 7 * u, y: p.y + 6 * u))
            q.addCurve(to: CGPoint(x: p.x, y: p.y + 36 * u), control1: CGPoint(x: p.x - 17 * u, y: p.y + 20 * u), control2: CGPoint(x: p.x - 8 * u, y: p.y + 32 * u))
            q.addCurve(to: CGPoint(x: p.x + 7 * u, y: p.y + 6 * u), control1: CGPoint(x: p.x + 8 * u, y: p.y + 32 * u), control2: CGPoint(x: p.x + 17 * u, y: p.y + 20 * u))
            q.closeSubpath()
        }
        c.fill(glass, with: .color(theme.color("record"))); c.fill(glass, with: .color(color.opacity(0.28 + 0.72 * level)))
        c.fill(Path(CGRect(x: p.x - 7 * u, y: p.y - 4 * u, width: 14 * u, height: 11 * u)), with: .color(wire))
    }

    /// The arm from the icon: ring, stem, elbow, head.
    private func arm(_ c: GraphicsContext, _ needle: CGPoint, _ ring: CGPoint, _ inward: CGFloat, _ ink: Color, _ paper: Color) {
        let u = scale, bend = CGPoint(x: ring.x, y: needle.y - (needle.x - ring.x) * inward)
        let stem = Path { $0.move(to: ring); $0.addLine(to: bend); $0.addLine(to: needle) }
        c.stroke(stem, with: .color(ink), style: StrokeStyle(lineWidth: 26 * u, lineJoin: .miter))
        var h = c; h.translateBy(x: needle.x, y: needle.y); h.rotate(by: .degrees(inward * -45))
        let head = CGRect(x: -25 * u, y: -52 * u, width: 50 * u, height: 70 * u)
        h.fill(Path(head.insetBy(dx: -6 * u, dy: -6 * u)), with: .color(paper)); h.fill(Path(head), with: .color(ink))
        c.fill(circle(ring, 34 * u), with: .color(ink)); c.fill(circle(ring, 12 * u), with: .color(paper))
    }

    private func name(_ c: GraphicsContext, _ i: Int, _ both: (size: CGFloat, words: [[String]]), _ room: CGRect, _ calm: Double) {
        guard let s = decks[i].sound else { return }
        var c = c; c.opacity = calm
        let words = both.words[i], final = both.size, big = CGSize(width: 9_000, height: 9_000), line = final * 1.02, right = i == 1
        let edge = right ? room.minX : room.maxX, bottom = room.maxY - 30 * scale
        for (k, w) in words.enumerated() {
            let t = c.resolve(theme.display.text(w, final).foregroundStyle(theme.color("needle"))), wide = t.measure(in: big).width
            c.draw(t, at: CGPoint(x: right ? edge : edge - wide, y: bottom - CGFloat(words.count - 1 - k) * line - final * 0.5), anchor: .leading)
        }
        guard let b = s.beat else { return }
        let tempo = c.resolve(theme.body.text(String(format: "%.1f", b.bpm * decks[i].tempo), theme.n("bpm.size") * scale).monospacedDigit().foregroundStyle(theme.color("needle")))
        let tall = tempo.measure(in: big).height, at = CGPoint(x: edge, y: room.minY + 18 * scale)
        c.draw(tempo, at: at, anchor: right ? .topLeading : .topTrailing)
        guard abs(decks[i].tempo - 1) > 0.0005 else { return }
        c.draw(theme.body.text(String(format: "%+.1f%%", (decks[i].tempo - 1) * 100), 13 * scale).monospacedDigit().foregroundStyle(theme.color("needle").opacity(0.6)), at: CGPoint(x: edge, y: at.y + tall * 0.95), anchor: right ? .topLeading : .topTrailing)
    }
}
