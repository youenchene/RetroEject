// Run with `swift scripts/render-icon.swift` from the repository root.
import AppKit

let space = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    let rgb = [16,8,0].map { CGFloat((hex >> $0) & 255) / 255 }
    return CGColor(colorSpace: space, components: rgb + [alpha])!
}

func render(_ pixels: Int, _ url: URL) throws {
    let scale = CGFloat(pixels * 3) / 1024
    func canvas(_ size: Int) -> CGContext {
        CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                  bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }
    let c = canvas(pixels * 3)
    c.translateBy(x: 0, y: CGFloat(pixels * 3))
    c.scaleBy(x: scale, y: -scale)
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h),
               cornerWidth: r, cornerHeight: r, transform: nil)
    }
    func fill(_ shape: CGPath, _ ink: CGColor) {
        c.addPath(shape); c.setFillColor(ink); c.fillPath()
    }
    func shade(_ shape: CGPath, _ top: Int, _ bottom: Int) {
        c.saveGState()
        c.addPath(shape); c.clip()
        let gradient = CGGradient(colorsSpace: space, colors: [color(top),color(bottom)] as CFArray, locations: nil)!
        let bounds = shape.boundingBox
        c.drawLinearGradient(gradient, start: CGPoint(x: 512, y: bounds.minY),
                             end: CGPoint(x: 512, y: bounds.maxY), options: [])
        c.restoreGState()
    }
    func shadow(_ shape: CGPath, _ dy: CGFloat, _ blur: CGFloat, _ opacity: CGFloat) {
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -dy * scale), blur: blur * scale,
                    color: color(0x141329, opacity))
        fill(shape, color(0x35384b))
        c.restoreGState()
    }
    let tile = box(100, 100, 824, 824, 188)
    shadow(tile, 16, 24, 0.32)
    shade(tile, 0xfffcf2, 0xbfb5ac)
    shade(box(104, 104, 816, 803, 184), 0xfffcf1, 0xe9decd)

    let card = CGMutablePath()
    card.move(to: CGPoint(x: 310, y: 198))
    card.addLine(to: CGPoint(x: 628, y: 198))
    card.addQuadCurve(to: CGPoint(x: 650, y: 207), control: CGPoint(x: 641, y: 198))
    card.addLine(to: CGPoint(x: 756, y: 313))
    card.addQuadCurve(to: CGPoint(x: 766, y: 337), control: CGPoint(x: 766, y: 323))
    card.addArc(tangent1End: CGPoint(x: 766, y: 806), tangent2End: CGPoint(x: 710, y: 806), radius: 48)
    card.addArc(tangent1End: CGPoint(x: 258, y: 806), tangent2End: CGPoint(x: 258, y: 750), radius: 48)
    card.addArc(tangent1End: CGPoint(x: 258, y: 198), tangent2End: CGPoint(x: 310, y: 198), radius: 48)
    card.closeSubpath()
    shadow(card, 18, 19, 0.43)
    c.saveGState()
    c.translateBy(x: 0, y: 14)
    fill(card, color(0x111528))
    c.restoreGState()
    shade(card, 0x394765, 0x171d36)
    c.saveGState()
    c.addPath(card); c.clip()
    if pixels >= 64 {
        c.addPath(card); c.setLineWidth(9); c.setStrokeColor(color(0xffffff, 0.16)); c.strokePath()
    }
    fill(box(258,678,508,68,0), color(0xf34c60))
    for (i, ink) in [0x30cec2,0xffcf55,0xff8745].enumerated() {
        let x = CGFloat(i) * 128 + 273
        let left = i == 0 ? 250 : x
        c.beginPath()
        c.addLines(between: [CGPoint(x:left,y:678),CGPoint(x:x+130,y:678),
                             CGPoint(x:x+95,y:746),CGPoint(x:left-35,y:746)])
        c.setFillColor(color(ink)); c.fillPath()
    }
    c.restoreGState()
    for i in 0..<6 {
        let x = CGFloat(i) * 54 + 311
        fill(box(x-5,198,43,86,9), color(0x141a31))
        shade(box(x,198,33,76,6), 0xf6b54d, 0xffdf83)
    }
    let arrow = CGMutablePath()
    arrow.addLines(between: [CGPoint(x: 358,y: 506),CGPoint(x: 512,y: 348),CGPoint(x: 666,y: 506)])
    arrow.closeSubpath()
    c.setLineJoin(.round); c.setLineWidth(26)
    c.addPath(arrow); c.replacePathWithStrokedPath()
    c.setFillColor(color(0xfff9e9)); c.fillPath()
    fill(arrow, color(0xfff9e9))
    fill(box(345,557,334,62,14), color(0xfff9e9))

    let output = canvas(pixels)
    output.interpolationQuality = .high
    output.draw(c.makeImage()!, in: CGRect(x:0,y:0,width:pixels,height:pixels))
    let bitmap = NSBitmapImageRep(cgImage: output.makeImage()!)
    try bitmap.representation(using: .png, properties: [:])!.write(to: url)
}

let folder = URL(fileURLWithPath: ".build/RetroEject.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16,32,128,256,512] {
    for factor in [1,2] {
        let suffix = factor == 1 ? "" : "@2x"
        try render(size*factor, folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c","icns",folder.path,"-o","RetroEject.icns"]
try tool.run()
tool.waitUntilExit()
exit(tool.terminationStatus)
