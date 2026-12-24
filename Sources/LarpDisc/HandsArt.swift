import SwiftUI

/// Two trackpads seen from above, where they are on your desk. Each one has a record on it, and the arm draws what your hand does.
/// Both lines run to the middle, so you can see one hand answer the other.
struct HandsArt: View {
    let theme: Theme, decks: [Deck.View], traces: [Trace], fingers: [[Finger]], now: Date, scale: CGFloat

    var body: some View {
        Canvas { c, s in
            let gap = 20 * scale, h = s.height - gap, w = (s.width - gap * 3) / 2
            for i in 0...1 { pad(c, i, CGRect(x: i == 0 ? gap : gap * 2 + w, y: 0, width: w, height: h), s) }
        }
    }

    private func circle(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }

    private func pad(_ c: GraphicsContext, _ i: Int, _ box: CGRect, _ s: CGSize) {
        let inward: CGFloat = i == 0 ? 1 : -1, paper = theme.color("record"), ink = theme.color("needle"), deck = theme.deck(i), d = decks[i], trace = traces[i]
        let shape = Path(roundedRect: box, cornerRadius: 34 * scale)
        c.fill(shape, with: .color(paper))
        var p = c; p.clip(to: shape)

        // The record, on the outer side, with the pad showing all round it
        let r = box.height * 0.40, mid = CGPoint(x: (i == 0 ? box.minX : box.maxX) + inward * (r + 26 * scale), y: box.midY)
        p.fill(circle(mid, r), with: .color(deck))
        var t = p; t.translateBy(x: mid.x, y: mid.y); t.rotate(by: .degrees((d.position * 200).truncatingRemainder(dividingBy: 360)))
        for k in 0..<3 { var q = t; q.rotate(by: .degrees(Double(k) * 120)); q.fill(Path(CGRect(x: -r * 0.028, y: -r * 0.93, width: r * 0.056, height: r * (k == 0 ? 0.52 : 0.16))), with: .color(paper)) }
        p.fill(circle(mid, r * 0.27), with: .color(paper)); p.fill(circle(mid, r * 0.05), with: .color(deck))

        // The needle sits on the inner rim and rides up and down with the hand
        let middle = box.minY + box.height * 0.60, reach = box.height * 0.29, needleX = mid.x + inward * r * 0.93
        func height(_ y: Double) -> CGFloat { middle - reach * CGFloat(tanh(y / 0.17)) }
        let needle = CGPoint(x: needleX, y: height(trace.y))

        // Name and tempo. They leave when a hand arrives.
        let room = CGRect(x: i == 0 ? needleX + 56 * scale : box.minX + 26 * scale, y: box.minY, width: (i == 0 ? box.maxX - needleX : needleX - box.minX) - 82 * scale, height: box.height)
        if trace.calm > 0.01 { name(p, i, room, trace.calm) }

        // The line. Thick while the record sounds, thin while it's cut. A still hand is a flat stretch.
        let clock = ProcessInfo.processInfo.systemUptime, pace = 285 * scale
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
        c.stroke(whole, with: .color(ink), style: StrokeStyle(lineWidth: 3 * scale, lineJoin: .round))
        c.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: 15 * scale, lineCap: .butt, lineJoin: .round))

        arm(c, needle, CGPoint(x: needleX - inward * 78 * scale, y: box.minY + 44 * scale), inward, ink, paper)

        // Your fingers, where they are on the real trackpad
        for f in fingers[i] {
            let q = CGPoint(x: box.minX + CGFloat(f.x) * box.width, y: box.minY + CGFloat(1 - f.y) * box.height)
            p.fill(circle(q, 31 * scale), with: .color(paper)); p.fill(circle(q, 25 * scale), with: .color(ink))
        }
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

    private func name(_ c: GraphicsContext, _ i: Int, _ room: CGRect, _ calm: Double) {
        guard let s = decks[i].sound else { return }
        var c = c; c.opacity = calm
        let words = StageArt.lines(s.name, Int(theme.n("title.lines").rounded())), size = theme.n("title.size") * scale, big = CGSize(width: 9_000, height: 9_000)
        let widest = words.map { c.resolve(theme.display.text($0, size)).measure(in: big).width }.max() ?? 1
        let final = size * min(1, room.width / max(1, widest)), line = final * 1.02, right = i == 1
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
