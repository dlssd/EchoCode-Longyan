import AppKit

let path = ".build/EchoCode.iconset"
try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
  for scale in 1...2 {
    let n = base * scale
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: CGFloat(n) / 1024, y: CGFloat(n) / 1024)
    let tile = NSBezierPath(
      roundedRect: NSRect(x: 66, y: 66, width: 892, height: 892), xRadius: 205, yRadius: 205)
    let baseColor = NSColor(srgbRed: 0.046, green: 0.11, blue: 0.2, alpha: 1)
    NSGradient(
      starting: baseColor, ending: NSColor(srgbRed: 0.03, green: 0.31, blue: 0.33, alpha: 1))!.draw(
        in: tile, angle: 65)
    for (i, h) in [160, 346, 565, 305, 450, 231, 116].enumerated() {
      let bar = NSBezierPath(
        roundedRect: NSRect(
          x: CGFloat(209 + i * 92), y: 512 - CGFloat(h) / 2, width: 54, height: CGFloat(h)),
        xRadius: 27, yRadius: 27)
      NSColor(srgbRed: 0.38 + Double(i) * 0.06, green: 0.94, blue: 0.8, alpha: 1).setFill()
      bar.fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(base)x\(base)" + (scale == 2 ? "@2x" : "") + ".png"
    try rep.representation(using: .png, properties: [:])!.write(
      to: URL(fileURLWithPath: path + "/" + name))
  }
}
