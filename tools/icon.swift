// Desenha o ícone (vetorial, sem emoji do sistema). Uso: swift tools/icon.swift A|B|C saida.png
import AppKit
let kind = CommandLine.arguments[1], out = CommandLine.arguments[2]
let S = CGColorSpace(name: CGColorSpace.sRGB)!
let c = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: S,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func col(_ h: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: S, components: [CGFloat(h >> 16 & 255) / 255, CGFloat(h >> 8 & 255) / 255, CGFloat(h & 255) / 255, a])! }
func grad(_ a: CGColor, _ b: CGColor) -> CGGradient { CGGradient(colorsSpace: S, colors: [a, b] as CFArray, locations: [0, 1])! }
func circle(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat? = nil) -> CGPath {
    let r = ry ?? rx; return CGPath(ellipseIn: CGRect(x: x - rx, y: y - r, width: rx * 2, height: r * 2), transform: nil) }
func fill(_ p: CGPath, _ f: CGColor) { c.addPath(p); c.setFillColor(f); c.fillPath() }
func neon(_ p: CGPath, _ h: Int, _ w: CGFloat) {
    c.saveGState(); c.setLineCap(.round); c.setLineJoin(.round)
    for (blur, lw) in [(CGFloat(60), w), (24, w)] {
        c.setShadow(offset: .zero, blur: blur, color: col(h, 0.9)); c.setStrokeColor(col(h)); c.setLineWidth(lw); c.addPath(p); c.strokePath() }
    c.setShadow(offset: .zero, blur: 0, color: nil); c.setStrokeColor(col(0xFFFFFF, 0.75)); c.setLineWidth(w * 0.3); c.addPath(p); c.strokePath()
    c.restoreGState() }
func fork(_ x: CGFloat) -> CGPath {
    let p = CGMutablePath()
    for d in [CGFloat(-38), 0, 38] { p.move(to: CGPoint(x: x + d, y: 735)); p.addLine(to: CGPoint(x: x + d, y: 600)) }
    p.move(to: CGPoint(x: x - 38, y: 600)); p.addCurve(to: CGPoint(x: x + 38, y: 600), control1: CGPoint(x: x - 38, y: 525), control2: CGPoint(x: x + 38, y: 525))
    p.move(to: CGPoint(x: x, y: 545)); p.addLine(to: CGPoint(x: x, y: 290)); return p }
func knife(_ x: CGFloat) -> CGPath {
    let p = CGMutablePath(); p.move(to: CGPoint(x: x - 18, y: 290)); p.addLine(to: CGPoint(x: x - 18, y: 735))
    p.addCurve(to: CGPoint(x: x - 18, y: 490), control1: CGPoint(x: x + 62, y: 700), control2: CGPoint(x: x + 50, y: 540)); return p }
func creature(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
    c.saveGState(); c.setShadow(offset: .zero, blur: r * 0.45, color: col(0x19FFB0, 0.8)); fill(circle(x, y, r), col(0x12C98E)); c.restoreGState()
    c.saveGState(); c.addPath(circle(x, y, r)); c.clip()
    c.drawRadialGradient(grad(col(0xD8FFF0), col(0x0DA877)), startCenter: CGPoint(x: x - r * 0.3, y: y + r * 0.45), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: r * 1.15, options: .drawsAfterEndLocation)
    c.restoreGState()
    for s in [CGFloat(-1), 1] {
        fill(circle(x + s * r * 0.36, y + r * 0.28, r * 0.25, r * 0.3), col(0xFFFFFF))
        fill(circle(x + s * r * 0.33, y + r * 0.24, r * 0.13), col(0x021512))
        fill(circle(x + s * r * 0.33 + r * 0.05, y + r * 0.3, r * 0.045), col(0xFFFFFF)) }
    let m = CGMutablePath(); m.move(to: CGPoint(x: x - r * 0.52, y: y - r * 0.13)); m.addQuadCurve(to: CGPoint(x: x + r * 0.52, y: y - r * 0.13), control: CGPoint(x: x, y: y - r * 0.24))
    m.addCurve(to: CGPoint(x: x - r * 0.52, y: y - r * 0.13), control1: CGPoint(x: x + r * 0.48, y: y - r * 0.88), control2: CGPoint(x: x - r * 0.48, y: y - r * 0.88)); m.closeSubpath()
    fill(m, col(0x032A22)); c.saveGState(); c.addPath(m); c.clip(); fill(circle(x + r * 0.08, y - r * 0.72, r * 0.32, r * 0.24), col(0xFF4F8B)); c.restoreGState() }
let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: col(0, 0.4)); fill(tile, col(0x090B24)); c.restoreGState()
c.saveGState(); c.addPath(tile); c.clip()
c.drawRadialGradient(grad(col(0x2A1B66), col(0x070818)), startCenter: CGPoint(x: 512, y: 560), startRadius: 0, endCenter: CGPoint(x: 512, y: 512), endRadius: 560, options: .drawsAfterEndLocation)
switch kind {
case "A": neon(fork(205), 0xFF3DA5, 20); neon(knife(822), 0xFF3DA5, 20); neon(circle(512, 512, 225), 0x35D6FF, 20); creature(512, 512, 165)
case "B": neon(fork(205), 0x35D6FF, 22); neon(knife(822), 0x35D6FF, 22); neon(circle(512, 512, 225), 0xFF3DA5, 24); neon(circle(512, 512, 140), 0xFF3DA5, 12); fill(circle(512, 512, 45), col(0x7CFFD6))
default:
    c.saveGState(); c.translateBy(x: 512, y: 512); c.rotate(by: 0.7); c.translateBy(x: -512, y: -512); c.scaleBy(x: 1, y: 1.35); c.translateBy(x: 0, y: -133); neon(fork(512), 0xFF3DA5, 24); c.restoreGState()
    c.saveGState(); c.translateBy(x: 512, y: 512); c.rotate(by: -0.7); c.translateBy(x: -512, y: -512); c.scaleBy(x: 1, y: 1.35); c.translateBy(x: 0, y: -133); neon(knife(512), 0x35D6FF, 24); c.restoreGState()
    creature(512, 500, 225)
}
c.restoreGState()
try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
