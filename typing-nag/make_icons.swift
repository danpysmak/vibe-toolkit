// Draws typing nag's menu bar icons from Apple's "music.mic" symbol (a handheld mic).
// Hammerspoon can't load SF Symbols by name, so the installer ships these two PNGs.
// Black on transparent, drawn at 4x so they stay sharp on Retina screens, and cropped to the
// glyph itself: SF Symbols carry blank padding that would widen the gap next to the icon.
// Hammerspoon shows them as template images, which follow the menu bar's light/dark colour.
// Usage: swift make_icons.swift <output-dir>
import AppKit
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let cfg = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
guard let symbol = NSImage(systemSymbolName: "music.mic", accessibilityDescription: nil)?.withSymbolConfiguration(cfg) else {
  fatalError("music.mic isn't available on this macOS")
}
let points = symbol.size, scale: CGFloat = 4
func draw(_ alpha: CGFloat) -> NSBitmapImageRep {
  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(points.width * scale), pixelsHigh: Int(points.height * scale),
                             bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                             colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  rep.size = points
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  symbol.draw(in: NSRect(origin: .zero, size: points), from: .zero, operation: .sourceOver, fraction: alpha)
  NSGraphicsContext.restoreGraphicsState()
  return rep
}
// The glyph's bounding box (any pixel that isn't fully transparent), from the solid version.
let full = draw(1)
var (minX, minY, maxX, maxY) = (Int.max, Int.max, -1, -1)
for y in 0..<full.pixelsHigh { for x in 0..<full.pixelsWide where full.colorAt(x: x, y: y)!.alphaComponent > 0 {
  minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
} }
let crop = NSRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)  // in pixels, top-left origin
for (name, alpha) in [("on", 1.0), ("paused", 0.35)] {  // paused = greyed out, like a disabled menu bar item
  let src = draw(alpha)
  let out1 = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(crop.width), pixelsHigh: Int(crop.height),
                              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                              colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  for y in 0..<Int(crop.height) { for x in 0..<Int(crop.width) {
    out1.setColor(src.colorAt(x: x + Int(crop.minX), y: y + Int(crop.minY))!, atX: x, y: y)
  } }
  out1.size = NSSize(width: crop.width / scale, height: crop.height / scale)  // 4x pixels = 288 dpi
  try! out1.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
  print("\(name).png: \(out1.size.width) x \(out1.size.height) pt")
}
