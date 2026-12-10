// Generates the AppIcon iconset PNGs: swift scripts/make-icon.swift Resources/AppIcon.iconset
// A conference-camera dome with a lens, on the NoiX blue gradient.
import AppKit
import CoreGraphics

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func render(px: Int) -> Data {
    let s = CGFloat(px)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high

    let body = CGRect(x: 0, y: 0, width: s, height: s).insetBy(dx: s * 0.1, dy: s * 0.1)
    let shape = CGPath(roundedRect: body, cornerWidth: body.width * 0.224, cornerHeight: body.width * 0.224, transform: nil)
    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: space, colors: [color(0x1E3A8A), color(0x0F172A)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.minY), options: [])

    // Base plate.
    let baseW = body.width * 0.56, baseH = body.height * 0.09
    let base = CGRect(x: body.midX - baseW / 2, y: body.minY + body.height * 0.14, width: baseW, height: baseH)
    ctx.setFillColor(color(0x94A3B8))
    ctx.addPath(CGPath(roundedRect: base, cornerWidth: baseH / 2, cornerHeight: baseH / 2, transform: nil))
    ctx.fillPath()

    // Dome.
    let r = body.width * 0.27
    let center = CGPoint(x: body.midX, y: body.midY + body.height * 0.06)
    ctx.setFillColor(color(0xE2E8F0))
    ctx.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r))

    // Lens.
    let lr = r * 0.55
    ctx.setFillColor(color(0x0F172A))
    ctx.fillEllipse(in: CGRect(x: center.x - lr, y: center.y - lr, width: 2 * lr, height: 2 * lr))
    let ir = lr * 0.5
    ctx.setFillColor(color(0x3B82F6))
    ctx.fillEllipse(in: CGRect(x: center.x - ir, y: center.y - ir, width: 2 * ir, height: 2 * ir))
    if px >= 32 {
        let hr = ir * 0.35
        ctx.setFillColor(color(0xFFFFFF, 0.8))
        ctx.fillEllipse(in: CGRect(x: center.x - ir * 0.2 - hr, y: center.y + ir * 0.25 - hr, width: 2 * hr, height: 2 * hr))
    }
    ctx.restoreGState()

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    rep.size = NSSize(width: px, height: px)
    return rep.representation(using: .png, properties: [:])!
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: make-icon.swift <output.iconset>\n".utf8))
    exit(2)
}
let outDir = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try render(px: base).write(to: outDir.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(px: base * 2).write(to: outDir.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
