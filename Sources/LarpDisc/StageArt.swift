import SwiftUI

/// The big picture: colour fields, records and titles.
struct StageArt: View {
    let theme: Theme, decks: [Deck.View], levels: (a: Double, b: Double), fingers: [[Finger]], now: Date
    let scale: CGFloat          // design points to screen points

    var body: some View {
        Canvas { c, s in
            let split = theme.w("stage.split"), lean = theme.n("stage.angle") > 0 ? s.height * tan(theme.n("stage.angle") * .pi / 180) : 0
            // The louder deck takes over.
            let share = split == "fader" ? 0.5 + (levels.a - levels.b) * 0.22 : 0.5
            let seam = s.width * share
            func field(_ i: Int) -> Path {
                Path { p in
                    let top = seam + lean / 2, bottom = seam - lean / 2, edge = i == 0 ? -1 : s.width + 1
                    p.addLines([CGPoint(x: edge, y: 0), CGPoint(x: top, y: 0), CGPoint(x: bottom, y: s.height), CGPoint(x: edge, y: s.height)]); p.closeSubpath()
                }
            }
            let tilted = abs(theme.n("title.angle")) > 20
            let both = StageArt.titles(c, theme, decks, scale, rooms: [seam, s.width - seam].map { tilted ? s.height * 1.12 : $0 * 0.94 })
            for i in 0...1 {
                var d = c
                let box = i == 0 ? CGRect(x: 0, y: 0, width: seam, height: s.height) : CGRect(x: seam, y: 0, width: s.width - seam, height: s.height)
                if split != "none" {
                    d.clip(to: field(i))
                    d.fill(Path(CGRect(origin: .zero, size: s)), with: .color(theme.deck(i)))
                    if theme.f("stage.beats") { beats(d, i, box) }
                    if theme.n("stage.halftone") > 0 { halftone(d, i, s) }
                }
                let at = theme.at("record", i)
                let mid = CGPoint(x: box.minX + box.width * at.x, y: s.height * at.y), r = s.height * theme.n("record.size") / 2
                switch theme.w("record.style") {
                case "burst": burst(d, i, mid, r)
                case "cut": vinyl(d, i, mid, r, cut: true)
                case "vinyl": vinyl(d, i, mid, r, cut: false)
                default: disc(d, i, mid, r)
                }
                title(d, i, box, both, disc: theme.f("title.knockout") ? circle(mid, r) : nil)
                bpm(d, i, box, s)
                for f in fingers[i] {
                    let p = CGPoint(x: mid.x + CGFloat(f.x - 0.5) * r * 1.4, y: min(s.height - 30, mid.y - CGFloat(f.y - 0.5) * r * 1.4))
                    d.fill(circle(p, 22 * scale), with: .color(theme.color("needle")))
                    d.stroke(circle(p, 22 * scale), with: .color(theme.deck(i)), lineWidth: 5 * scale)
                }
            }
            if theme.n("stage.snow") > 0 { snow(c, s) }
            let grain = theme.n("stage.grain")
            if grain > 0 {
                var g = c; g.blendMode = .overlay; g.opacity = grain
                let tile = Grain.image
                // Jumps a few times a second, like film.
                let step = Int(now.timeIntervalSinceReferenceDate * 8), dx = CGFloat((step * 73) % 256), dy = CGFloat((step * 151) % 256)
                var y = -dy; while y < s.height { var x = -dx; while x < s.width { g.draw(tile, in: CGRect(x: x, y: y, width: 256, height: 256)); x += 256 }; y += 256 }
            }
        }
    }

    private func circle(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
    private func turn(_ i: Int) -> Angle { .degrees((decks[i].position * 200).truncatingRemainder(dividingBy: 360)) }   // 33 1/3 rpm

    private func beats(_ c: GraphicsContext, _ i: Int, _ box: CGRect) {
        let w = box.width / 4
        if let b = decks[i].sound?.beat {
            let n = Int(((decks[i].position - b.offset) * b.bpm / 60).rounded(.down)), k = ((n % 4) + 4) % 4
            c.fill(Path(CGRect(x: box.minX + CGFloat(k) * w, y: 0, width: w, height: box.height)), with: .color(theme.on(i).opacity(0.14)))
        }
        for k in 1...3 { c.fill(Path(CGRect(x: box.minX + CGFloat(k) * w, y: 0, width: 1, height: box.height)), with: .color(theme.on(i))) }
    }

    private func halftone(_ c: GraphicsContext, _ i: Int, _ s: CGSize) {
        var dots = Path(); let step = 9 * scale, reach = s.height * 0.62
        var row = 0, y = s.height
        while y > s.height - reach {
            let k = 1 - (s.height - y) / reach, r = step * 0.62 * k
            var x = row % 2 == 0 ? 0 : step / 2
            while x < s.width { dots.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)); x += step }
            y -= step * 0.866; row += 1
        }
        c.fill(dots, with: .color(theme.color("record").opacity(0.5 * theme.n("stage.halftone"))))
    }

    private func snow(_ c: GraphicsContext, _ s: CGSize) {
        // Rides on the playing records, so it swirls when you scratch.
        let push = decks.reduce(0) { $0 + $1.position }, t = now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
        var flakes = Path()
        for i in 0..<Int(170 * theme.n("stage.snow")) {
            let a = Double(i) * 0.61803398875, b = Double(i) * 0.7548776662, near = 0.35 + (Double(i) * 0.5698402910).truncatingRemainder(dividingBy: 1) * 0.65
            var x = (a + sin(t * 0.4 + b * 9) * 0.012 + push * 0.02 * near).truncatingRemainder(dividingBy: 1); if x < 0 { x += 1 }
            var y = (b + t * 0.05 * near + push * 0.10 * near).truncatingRemainder(dividingBy: 1); if y < 0 { y += 1 }
            let r = CGFloat(near * near) * 4.6 * scale
            flakes.addEllipse(in: CGRect(x: x * s.width - r, y: y * (s.height + 2 * r) - 2 * r, width: 2 * r, height: 2 * r))
        }
        c.fill(flakes, with: .color(.white.opacity(0.9)))
    }

    /// "on" prints the record in the same ink as the title, so each side is two colours and nothing else.
    private func recordInk(_ i: Int) -> Color { theme.w("record.ink") == "on" ? theme.on(i) : theme.color("record") }
    private func disc(_ c: GraphicsContext, _ i: Int, _ mid: CGPoint, _ r: CGFloat) {
        c.fill(circle(mid, r), with: .color(recordInk(i)))
        var n = c; n.clip(to: circle(mid, r)); n.translateBy(x: mid.x, y: mid.y); n.rotate(by: turn(i))
        n.fill(Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: -r * 0.07, y: -r)); $0.addLine(to: CGPoint(x: r * 0.07, y: -r)); $0.closeSubpath() }, with: .color(theme.color("needle")))
    }

    private func vinyl(_ c: GraphicsContext, _ i: Int, _ mid: CGPoint, _ r: CGFloat, cut: Bool) {
        let same = theme.w("record.ink") == "on", ink = recordInk(i), label = theme.deck(i), paper = same ? theme.deck(i) : theme.on(i)
        func face(_ c: GraphicsContext, _ mid: CGPoint, _ label: Color) {
            c.fill(circle(mid, r), with: .color(ink))
            for k in stride(from: 0.42, to: 0.97, by: 0.045) { c.stroke(circle(mid, r * k), with: .color(paper.opacity(k > 0.67 && k < 0.7 ? 0.5 : 0.16)), lineWidth: 1) }
            c.fill(circle(mid, r * 0.35), with: .color(label))
            var t = c; t.translateBy(x: mid.x, y: mid.y); t.rotate(by: turn(i))
            t.fill(Path(CGRect(x: -r * 0.012, y: -r * 0.97, width: r * 0.024, height: r * 0.56)), with: .color(theme.color("needle")))
            t.draw(theme.display.text("LARP", r * 0.17).foregroundStyle(paper), at: CGPoint(x: 0, y: -r * 0.17))
            t.draw(theme.body.text(i == 0 ? "Side A  33⅓" : "Side B  33⅓", r * 0.062).foregroundStyle(paper), at: CGPoint(x: 0, y: r * 0.16))
            c.fill(circle(mid, r * 0.03), with: .color(paper))
        }
        face(c, mid, label)
        guard cut else { return }
        // A strip sliced out along the angle and pasted back out of line.
        let a = max(1, theme.n("stage.angle")) * .pi / 180, along = CGSize(width: sin(a), height: -cos(a))
        let slip = r * 0.16 * (i == 0 ? 1 : -1), half = r * 0.21, off = r * 0.12 * (i == 0 ? 1 : -1)
        let normal = CGSize(width: cos(a), height: sin(a)), middle = CGPoint(x: mid.x + normal.width * off, y: mid.y + normal.height * off)
        func corner(_ n: CGFloat, _ l: CGFloat) -> CGPoint { CGPoint(x: middle.x + normal.width * n + along.width * l, y: middle.y + normal.height * n + along.height * l) }
        var strip = c
        strip.clip(to: Path { $0.addLines([corner(-half, -2_000), corner(half, -2_000), corner(half, 2_000), corner(-half, 2_000)]); $0.closeSubpath() })
        strip.fill(circle(mid, 4_000), with: .color(theme.color("accent")))
        face(strip, CGPoint(x: mid.x + along.width * slip, y: mid.y + along.height * slip), theme.color("accent"))
    }

    /// The record is drawn from the sound itself: every direction is a moment of the last turn, and loud moments fly out.
    private func burst(_ c: GraphicsContext, _ i: Int, _ mid: CGPoint, _ r: CGFloat) {
        guard let s = decks[i].sound else { return }
        let count = s.detail.count, turnTime = 1.8, position = decks[i].position
        func loud(_ t: Double) -> CGFloat {
            if s.oneShot, t < 0 || t >= s.seconds { return 0 }
            var k = Int((t * Sound.detailRate).rounded(.down)) % count; if k < 0 { k += count }
            return CGFloat(min(1, s.detail[k] * s.trim))
        }
        let kick = decks[i].playing || decks[i].held ? loud(position) : 0
        let inner = r * (0.40 + 0.05 * kick)
        var small = Path(), big = Path()
        for p in Specks.all {
            let t = p.angle * turnTime                        // -0.5...0.5 of a turn around the needle
            let l = loud(position + t)
            let far = p.reach * (0.07 + l) * r * 0.9 - p.inward * (0.03 + l * 0.18) * r
            let q = inner + far, x = mid.x + p.sin * q, y = mid.y - p.cos * q
            if p.big { big.addRect(CGRect(x: x, y: y, width: 2.1, height: 2.1)) } else { small.addRect(CGRect(x: x, y: y, width: 1.2, height: 1.2)) }
        }
        let ink = GraphicsContext.Shading.color(recordInk(i))
        c.fill(small, with: ink); c.fill(big, with: ink)
    }

    static func lines(_ name: String, _ most: Int) -> [String] {
        var words = name.split(whereSeparator: { " _-".contains($0) }).map(String.init)
        if words.isEmpty { words = [name] }
        let most = max(1, most)
        // Chinese has no spaces to break at: four characters or more fill two lines.
        if words.count == 1, most > 1, words[0].count >= 4, words[0].unicodeScalars.allSatisfy({ (0x4E00...0x9FFF).contains($0.value) }) {
            let w = words[0], half = w.index(w.startIndex, offsetBy: (w.count + 1) / 2)
            words = [String(w[..<half]), String(w[half...])]
        }
        while words.count > most {
            let k = (0..<words.count - 1).min { words[$0].count + words[$0 + 1].count < words[$1].count + words[$1 + 1].count }!
            words.replaceSubrange(k...k + 1, with: [words[k] + " " + words[k + 1]])
        }
        return words
    }

    /// Both titles in one size, whatever the two names are: the wider one decides. A very long name shrinks the pair
    /// to half at most, and is cut short after that, so it never makes its neighbour tiny.
    static func titles(_ names: [String?], lines most: Int, size: CGFloat, rooms: [CGFloat], width: (String, CGFloat) -> CGFloat) -> (size: CGFloat, words: [[String]]) {
        let words = names.map { $0.map { lines($0, most) } ?? [] }
        let fit = zip(words, rooms).flatMap { w, room in w.map { room / max(1, width($0, size)) } }.min() ?? 1
        let final = size * min(1, max(0.5, fit))
        return (final, zip(words, rooms).map { w, room in w.map { line in
            guard width(line, final) > room * 1.01 else { return line }
            var short = line; while !short.isEmpty, width(short + "…", final) > room { short.removeLast() }
            return short.trimmingCharacters(in: .whitespaces) + "…"
        } })
    }
    static func titles(_ c: GraphicsContext, _ theme: Theme, _ decks: [Deck.View], _ scale: CGFloat, rooms: [CGFloat]) -> (size: CGFloat, words: [[String]]) {
        titles(decks.map { $0.sound?.name }, lines: Int(theme.n("title.lines").rounded()), size: theme.n("title.size") * scale, rooms: rooms) {
            c.resolve(theme.display.text($0, $1)).measure(in: CGSize(width: 9_000, height: 9_000)).width
        }
    }

    private func title(_ c: GraphicsContext, _ i: Int, _ box: CGRect, _ both: (size: CGFloat, words: [[String]]), disc: Path?) {
        guard decks[i].sound != nil else { return }
        let words = both.words[i], final = both.size, line = final * 0.84
        let p = theme.at("title", i), centre = theme.w("title.align") == "center"
        func draw(_ c: GraphicsContext, _ color: Color, _ nudge: CGFloat = 0) {
            var t = c
            t.translateBy(x: box.minX + box.width * p.x + nudge, y: box.height * p.y + nudge)
            t.rotate(by: .degrees(theme.n("title.angle")))
            for (k, w) in words.enumerated() {
                let text = t.resolve(theme.display.text(w, final).foregroundStyle(color)), h = text.measure(in: CGSize(width: 9_000, height: 9_000)).height
                let y = centre ? (CGFloat(k) - CGFloat(words.count - 1) / 2) * line : CGFloat(k) * line + final * 0.42
                t.draw(text, at: CGPoint(x: 0, y: y + (h - h) / 2), anchor: centre ? .center : .leading)
            }
        }
        let choice = theme.w("title.color"), color = choice == "deck" ? theme.deck(i) : choice == "on" ? theme.on(i) : theme.color(choice)
        let off = theme.n("title.misprint") * scale
        if theme.f("title.flourish") {
            // A ribbon under the last word: thin, thick, thin, with a curl at the end.
            var t = c; t.translateBy(x: box.minX + box.width * p.x, y: box.height * p.y + CGFloat(words.count) * line + final * 0.02)
            let w = max(final * 1.6, min(box.width * 0.62, words.map { c.resolve(theme.display.text($0, final)).measure(in: CGSize(width: 9_000, height: 9_000)).width }.max() ?? 1)), h = final * 0.16
            let ribbon = Path { q in
                q.move(to: CGPoint(x: 0, y: h * 0.7))
                q.addCurve(to: CGPoint(x: w, y: h * 0.1), control1: CGPoint(x: w * 0.3, y: -h * 0.5), control2: CGPoint(x: w * 0.6, y: h * 1.3))
                q.addCurve(to: CGPoint(x: w * 0.93, y: -h * 0.75), control1: CGPoint(x: w * 1.1, y: -h * 0.35), control2: CGPoint(x: w * 1.03, y: -h * 1.05))
                q.addCurve(to: CGPoint(x: w * 0.95, y: -h * 0.35), control1: CGPoint(x: w * 0.89, y: -h * 0.6), control2: CGPoint(x: w * 0.91, y: -h * 0.36))
                q.addCurve(to: CGPoint(x: w * 0.985, y: h * 0.12), control1: CGPoint(x: w * 1.0, y: -h * 0.42), control2: CGPoint(x: w * 1.02, y: -h * 0.1))
                q.addCurve(to: CGPoint(x: 0, y: h * 0.7), control1: CGPoint(x: w * 0.62, y: h * 2.0), control2: CGPoint(x: w * 0.3, y: h * 0.05))
                q.closeSubpath()
            }
            t.fill(ribbon, with: .color(color))
            if let disc { var k = c; k.clip(to: disc); k.translateBy(x: box.minX + box.width * p.x, y: box.height * p.y + CGFloat(words.count) * line + final * 0.02); k.fill(ribbon, with: .color(theme.deck(i))) }
        }
        if off > 0 { draw(c, theme.color("accent"), off) }
        // Snow lies on whatever faces up: white letters first, then the same letters a little lower, kept inside the first.
        let snow = theme.n("title.snow") * scale
        func letters(_ c: GraphicsContext, _ color: Color, _ cap: Color) {
            guard snow > 0 else { return draw(c, color) }
            c.drawLayer { layer in
                draw(layer, cap)
                var inside = layer; inside.blendMode = .sourceAtop; inside.translateBy(x: 0, y: snow); draw(inside, color)
            }
        }
        letters(c, color, .white)
        if let disc { var k = c; k.clip(to: disc); letters(k, theme.deck(i), theme.color("accent")) }
    }

    private func bpm(_ c: GraphicsContext, _ i: Int, _ box: CGRect, _ s: CGSize) {
        var corner = theme.w("bpm.corner"); guard corner != "none", decks[i].sound?.beat != nil else { return }
        if corner == "inside" { corner = i == 0 ? "bottomRight" : "bottomLeft" }
        if corner == "outside" { corner = i == 0 ? "bottomLeft" : "bottomRight" }
        let d = decks[i], size = theme.n("bpm.size") * scale, pad = 16 * scale, right = corner.hasSuffix("Right"), bottom = corner.hasPrefix("bottom")
        let color = theme.w("stage.split") == "none" ? theme.deck(i) : theme.on(i)
        let x = right ? box.maxX - pad : box.minX + pad, y = bottom ? s.height - pad * 0.6 : pad * 0.6
        let big = c.resolve(theme.display.text(d.sound?.beat.map { String(format: "%.1f", $0.bpm * d.tempo) } ?? "", size).monospacedDigit().foregroundStyle(color))
        let tall = big.measure(in: CGSize(width: 999, height: 999)).height
        let note = theme.body.text(String(format: "%+.1f%%", (d.tempo - 1) * 100), max(11, 14 * scale)).monospacedDigit().foregroundStyle(color)
        let edge: UnitPoint = right ? (bottom ? .bottomTrailing : .topTrailing) : (bottom ? .bottomLeading : .topLeading)
        c.draw(big, at: CGPoint(x: x, y: y), anchor: edge)
        c.draw(note, at: CGPoint(x: x, y: bottom ? y - tall * 0.95 : y + tall * 0.95), anchor: edge)
    }
}

/// Where the dust goes. Rolled once, the same every time.
private enum Specks {
    struct Speck { let angle: Double, sin: CGFloat, cos: CGFloat, reach: CGFloat, inward: CGFloat, big: Bool }
    static let all: [Speck] = {
        var seed: UInt64 = 33
        func roll() -> Double { seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Double(seed >> 33) / Double(1 << 31) }
        return (0..<7_000).map { _ in
            let a = roll() - 0.5, u = roll()
            return Speck(angle: a, sin: CGFloat(Foundation.sin(a * 2 * .pi)), cos: CGFloat(Foundation.cos(a * 2 * .pi)), reach: CGFloat(u * u * (0.4 + 0.6 * roll())), inward: CGFloat(roll() * roll()), big: roll() > 0.7)
        }
    }()
}

private enum Grain {
    static let image: Image = {
        let n = 512; var px = [UInt8](repeating: 0, count: n * n), seed: UInt32 = 5
        for i in px.indices { seed = seed &* 1_664_525 &+ 1_013_904_223; px[i] = UInt8(clamping: 128 + (Int(seed >> 24) - 128) * 7 / 10) }
        let cg = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [],
                         provider: CGDataProvider(data: Data(px) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        return Image(decorative: cg, scale: 2)
    }()
}
