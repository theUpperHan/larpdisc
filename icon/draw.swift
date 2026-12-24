// Draws the LarpDisc icons. Run icon/make.sh to rebuild the .icns files.
import AppKit
import SwiftUI

func hex(_ v: Int) -> CGColor { CGColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
let field = hex(0x1f1fff), groove = hex(0x1515d8), title = hex(0xcdc4ff), accent = hex(0xff5a36)

// Everything is drawn on a 1024 canvas, y down. macOS wants an 824 square inside it.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)

func fill(_ c: CGContext, _ p: CGPath, _ k: CGColor) { c.setFillColor(k); c.addPath(p); c.fillPath() }
func within(_ c: CGContext, _ p: CGPath, _ draw: () -> Void) { c.saveGState(); c.addPath(p); c.clip(); draw(); c.restoreGState() }

func word(_ s: String, _ r: CGRect) -> CGPath {
  let font = NSFont.systemFont(ofSize: 800, weight: .black, width: .compressed)
  let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: font, .kern: -8]))
  let p = CGMutablePath()
  for run in CTLineGetGlyphRuns(line) as! [CTRun] {
    for i in 0..<CTRunGetGlyphCount(run) {
      var g = CGGlyph(), at = CGPoint()
      CTRunGetGlyphs(run, CFRange(location: i, length: 1), &g)
      CTRunGetPositions(run, CFRange(location: i, length: 1), &at)
      if let q = CTFontCreatePathForGlyph(font, g, nil) { p.addPath(q, transform: CGAffineTransform(translationX: at.x, y: at.y)) }
    }
  }
  let b = p.boundingBoxOfPath
  var t = CGAffineTransform(translationX: r.minX, y: r.minY).scaledBy(x: r.width / b.width, y: -r.height / b.height).translatedBy(x: -b.minX, y: -b.maxY)
  return p.copy(using: &t)!
}

/// n = 5 is a trackpad, n = 2 is a record.
func squircle(_ r: CGFloat, _ n: CGFloat) -> CGPath {
  let p = CGMutablePath()
  for i in 0..<720 {
    let a = CGFloat(i) * .pi / 360, c = cos(a), s = sin(a)
    let q = CGPoint(x: 512 + r * copysign(pow(abs(c), 2 / n), c), y: 512 + r * copysign(pow(abs(s), 2 / n), s))
    if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
  }
  p.closeSubpath(); return p
}

func art(_ c: CGContext) {
  for i in 0..<9 {
    let t = CGFloat(i) / 9
    fill(c, squircle(356 - 324 * t, 5 - 3 * min(1, t * 1.25)), i % 2 == 0 ? groove : field)
  }
  let disc = word("DISC", CGRect(x: 180, y: 488, width: 664, height: 366))
  let larp = word("LARP", CGRect(x: 180, y: 170, width: 664, height: 366))
  fill(c, disc, title); fill(c, larp, accent)
  within(c, disc) { fill(c, larp, field) }
}

/// Rows of text as pixels. Small sizes are drawn by hand so they stay sharp.
func pixels(_ c: CGContext, _ rows: [String], x: Int, y: Int, _ k: CGColor) {
  c.setFillColor(k)
  for (j, row) in rows.enumerated() { for (i, ch) in row.enumerated() where ch == "#" { c.fill(CGRect(x: x + i, y: y + j, width: 1, height: 1)) } }
}
let larp7 = ["##....###..####..####.",
             "##...##.##.##.##.##.##",
             "##...##.##.##.##.##.##",
             "##...#####.####..####.",
             "##...##.##.##.##.##...",
             "####.##.##.##.##.##...",
             "####.##.##.##.##.##..."]
let disc7 = ["#####..##..#####.#####",
             "##.##..##..##....##...",
             "##.##..##..##....##...",
             "##.##..##..#####.##...",
             "##.##..##.....##.##...",
             "##.##..##.....##.##...",
             "####...##..#####.#####"]
let disc16 = ["...####...",
              ".######+#.",
              ".#####+++.",
              "#####++###",
              "####..####",
              "####..####",
              "##########",
              ".########.",
              ".########.",
              "...####..."]

func render(_ px: Int, document: Bool) -> CGImage {
  let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  c.translateBy(x: 0, y: CGFloat(px)); c.scaleBy(x: 1, y: -1)
  let k = CGFloat(px) / 1024, m: CGFloat = px <= 16 ? 1 : px <= 32 ? 3 : 100 * k
  let whole = CGRect(x: 0, y: 0, width: px, height: px)

  // The shape: a rounded square for the app, a page with a folded corner for documents.
  let shape: CGPath, box: CGRect
  let fold = document ? (px <= 16 ? 4 : px <= 32 ? 7 : 190 * k) : 0
  if document {
    let mx = px <= 16 ? 2 : px <= 32 ? 4 : 172 * k, my = px <= 16 ? 0 : px <= 32 ? 1 : 62 * k
    box = whole.insetBy(dx: mx, dy: my)
    let page = CGMutablePath(), r = px <= 16 ? 1 : 44 * k
    page.move(to: CGPoint(x: box.minX, y: box.midY))
    page.addArc(tangent1End: CGPoint(x: box.minX, y: box.minY), tangent2End: CGPoint(x: box.midX, y: box.minY), radius: r)
    page.addLine(to: CGPoint(x: box.maxX - fold, y: box.minY)); page.addLine(to: CGPoint(x: box.maxX, y: box.minY + fold))
    page.addArc(tangent1End: CGPoint(x: box.maxX, y: box.maxY), tangent2End: CGPoint(x: box.midX, y: box.maxY), radius: r)
    page.addArc(tangent1End: CGPoint(x: box.minX, y: box.maxY), tangent2End: CGPoint(x: box.minX, y: box.midY), radius: r)
    page.closeSubpath(); shape = page
  } else {
    box = whole.insetBy(dx: m, dy: m)
    shape = RoundedRectangle(cornerRadius: 0.225 * box.width, style: .continuous).path(in: box).cgPath
  }
  c.addPath(shape); c.clip(); fill(c, shape, field)

  if px <= 16 { // no room for words: just a disc and a needle
    let y = document ? 5 : 3
    pixels(c, disc16, x: 3, y: y, title)
    pixels(c, disc16.map { $0.replacingOccurrences(of: "#", with: ".").replacingOccurrences(of: "+", with: "#") }, x: 3, y: y, accent)
  } else if px <= 32 { // both words, stacked
    let y = document ? 13 : 8
    pixels(c, larp7, x: 5, y: y, accent)
    pixels(c, disc7, x: 5, y: y + 8, title)
  } else {
    c.saveGState(); c.scaleBy(x: k, y: k)
    if document { c.translateBy(x: 512, y: 560); c.scaleBy(x: 0.8, y: 0.8); c.translateBy(x: -512, y: -512) }
    art(c); c.restoreGState()
  }
  if document {
    let f = CGMutablePath(); f.move(to: CGPoint(x: box.maxX - fold, y: box.minY)); f.addLine(to: CGPoint(x: box.maxX - fold, y: box.minY + fold)); f.addLine(to: CGPoint(x: box.maxX, y: box.minY + fold)); f.closeSubpath()
    fill(c, f, title)
  }
  return c.makeImage()!
}

// Usage: draw <folder>. Writes AppIcon.iconset and Document.iconset there.
for (name, document) in [("AppIcon", false), ("Document", true)] {
  let set = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("\(name).iconset")
  try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
  for pt in [16, 32, 128, 256, 512] { for scale in [1, 2] {
    let png = NSBitmapImageRep(cgImage: render(pt * scale, document: document)).representation(using: .png, properties: [:])!
    try! png.write(to: set.appendingPathComponent("icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"))
  } }
}
