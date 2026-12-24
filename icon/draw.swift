// Draws the LarpDisc icons: one pad of the main panel, with an orange record running off the edge and a white tonearm. Run icon/make.sh to rebuild the .icns files.
import AppKit
import SwiftUI

func hex(_ v: Int) -> CGColor { CGColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
let field = hex(0x0f100f), record = hex(0xff4300), arm = hex(0xe8f2ea)

func fill(_ c: CGContext, _ p: CGPath, _ k: CGColor) { c.setFillColor(k); c.addPath(p); c.fillPath() }
func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath { RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: r).cgPath }
func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> CGPath { CGPath(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r), transform: nil) }

/// One stroke weight all the way: round pivot, straight drop, 45 degree bend, then a square-cut head after a thin gap.
func tonearm(small: Bool) -> CGPath {
  let x: CGFloat = 718, y: CGFloat = 270, bend: CGFloat = 506, w: CGFloat = small ? 84 : 72, d = CGFloat(0.5).squareRoot()
  func diagonal(_ from: CGFloat, _ to: CGFloat, _ width: CGFloat) -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: x - from * d, y: bend + from * d)); p.addLine(to: CGPoint(x: x - to * d, y: bend + to * d))
    return p.copy(strokingWithWidth: width, lineCap: .butt, lineJoin: .miter, miterLimit: 10)
  }
  let run: CGFloat = 128, gap: CGFloat = small ? 0 : 19
  let line = CGMutablePath()
  line.move(to: CGPoint(x: x, y: y)); line.addLine(to: CGPoint(x: x, y: bend)); line.addLine(to: CGPoint(x: x - run * d, y: bend + run * d))
  let p = line.copy(strokingWithWidth: w, lineCap: .butt, lineJoin: .miter, miterLimit: 10)
    .union(disc(x, y, 106)).union(diagonal(run + gap, run + gap + 180, w * 1.6))
  return small ? p : p.subtracting(disc(x, y, 32))
}

func render(_ px: Int, document: Bool) -> CGImage {
  let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  c.translateBy(x: 0, y: CGFloat(px)); c.scaleBy(x: 1, y: -1)
  let k = CGFloat(px) / 1024, whole = CGRect(x: 0, y: 0, width: px, height: px)

  // The shape: a rounded square for the app, a page with a folded corner for documents. Edges sit on whole pixels.
  let box: CGRect, shape: CGPath, fold: CGFloat = px <= 16 ? 3 : px <= 32 ? 6 : 170 * k
  if document {
    box = whole.insetBy(dx: px <= 16 ? 2 : px <= 32 ? 4 : 160 * k, dy: px <= 16 ? 0 : px <= 32 ? 1 : 62 * k)
    let page = CGMutablePath(), r = px <= 16 ? 1 : 44 * k
    page.move(to: CGPoint(x: box.minX, y: box.midY))
    page.addArc(tangent1End: CGPoint(x: box.minX, y: box.minY), tangent2End: CGPoint(x: box.midX, y: box.minY), radius: r)
    page.addLine(to: CGPoint(x: box.maxX - fold, y: box.minY)); page.addLine(to: CGPoint(x: box.maxX, y: box.minY + fold))
    page.addArc(tangent1End: CGPoint(x: box.maxX, y: box.maxY), tangent2End: CGPoint(x: box.midX, y: box.maxY), radius: r)
    page.addArc(tangent1End: CGPoint(x: box.minX, y: box.maxY), tangent2End: CGPoint(x: box.minX, y: box.midY), radius: r)
    page.closeSubpath(); shape = page
  } else {
    let m: CGFloat = px <= 16 ? 1 : px <= 32 ? 3 : 100 * k
    box = whole.insetBy(dx: m, dy: m); shape = rounded(box, 0.225 * box.width)
  }
  c.addPath(shape); c.clip(); fill(c, shape, field)

  if px <= 16 { // drawn pixel by pixel
    func block(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ k: CGColor) { c.setFillColor(k); c.fill(CGRect(x: x, y: y, width: w, height: h)) }
    let dx = document ? -1 : 0, dy = document ? 2 : 0
    fill(c, disc(document ? 5.5 : 6, document ? 10.5 : 9.5, 6), record); block(4, document ? 9 : 8, 2, 2, field)
    for (x, y, w, h) in [(10, 2, 3, 3), (11, 5, 1, 2), (10, 7, 2, 1), (9, 8, 2, 1), (7, 9, 3, 1), (6, 10, 3, 1), (6, 11, 2, 1)] { block(x + dx, y + dy, w, h, arm) }
  } else {
    let small = px <= 32
    c.saveGState()
    if document { c.translateBy(x: box.midX, y: box.midY + 0.115 * box.height); c.scaleBy(x: box.width / 824, y: box.width / 824) }
    else { c.translateBy(x: box.midX, y: box.midY); c.scaleBy(x: box.width / 824, y: box.width / 824) }
    c.translateBy(x: -512, y: -512)
    fill(c, disc(400, 624, 420), record); fill(c, disc(400, 624, 112), field)
    c.translateBy(x: 742, y: 282); c.scaleBy(x: 1.2, y: 1.2); c.translateBy(x: -718, y: -270)
    fill(c, tonearm(small: small), arm)
    if !small { fill(c, disc(718, 270, 32), field) }      // the pivot's hole is always black, even over the record
    c.restoreGState()
  }
  if document {
    let f = CGMutablePath(); f.move(to: CGPoint(x: box.maxX - fold, y: box.minY)); f.addLine(to: CGPoint(x: box.maxX - fold, y: box.minY + fold)); f.addLine(to: CGPoint(x: box.maxX, y: box.minY + fold)); f.closeSubpath()
    fill(c, f, arm)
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
