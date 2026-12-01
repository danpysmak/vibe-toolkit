// Draws menu bar icons from Apple's SF Symbols. Hammerspoon can't load SF Symbols by name, so
// the hub and each tool ship them as PNGs: on.png, and off.png greyed out like a disabled menu
// bar item. Black on transparent, drawn at 4x so they stay sharp on Retina screens, and cropped
// to the glyph itself: SF Symbols carry blank padding that would widen the gap next to the icon.
// Hammerspoon shows them as template images, which follow the menu bar's light/dark colour.
// macOS only (needs AppKit).
//
//   swift lib/make_icons.swift <symbol> <output-dir>            e.g. music.mic tools/typing-nag/icons
//   swift lib/make_icons.swift --sheet <out.png> <symbol>...    candidates side by side, to pick one
import AppKit

let args = Array(CommandLine.arguments.dropFirst())
let cfg = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
let scale: CGFloat = 4

func symbol(_ name: String) -> NSImage {
  guard let s = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) else {
    fatalError("\(name) isn't an SF Symbol on this macOS")
  }
  return s
}

func bitmap(_ w: Int, _ h: Int) -> NSBitmapImageRep {
  NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
}

func draw(_ s: NSImage, _ alpha: CGFloat) -> NSBitmapImageRep {
  let rep = bitmap(Int(s.size.width * scale), Int(s.size.height * scale))
  rep.size = s.size
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  s.draw(in: NSRect(origin: .zero, size: s.size), from: .zero, operation: .sourceOver, fraction: alpha)
  NSGraphicsContext.restoreGraphicsState()
  return rep
}

func icons(_ name: String, _ out: String) {
  let s = symbol(name)
  // The glyph's bounding box (any pixel that isn't fully transparent), from the solid version.
  let full = draw(s, 1)
  var (minX, minY, maxX, maxY) = (Int.max, Int.max, -1, -1)
  for y in 0..<full.pixelsHigh { for x in 0..<full.pixelsWide where full.colorAt(x: x, y: y)!.alphaComponent > 0 {
    minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
  } }
  let crop = NSRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)  // pixels, top-left origin
  for (file, alpha) in [("on", 1.0), ("off", 0.35)] {
    let src = draw(s, alpha)
    let rep = bitmap(Int(crop.width), Int(crop.height))
    for y in 0..<Int(crop.height) { for x in 0..<Int(crop.width) {
      rep.setColor(src.colorAt(x: x + Int(crop.minX), y: y + Int(crop.minY))!, atX: x, y: y)
    } }
    rep.size = NSSize(width: crop.width / scale, height: crop.height / scale)  // 4x pixels = 288 dpi
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(file).png"))
    print("\(out)/\(file).png: \(rep.size.width) x \(rep.size.height) pt")
  }
}

// A sheet to choose from: each candidate at menu bar size on a light and a dark strip, numbered,
// with its name.
func sheet(_ out: String, _ names: [String]) {
  let cell = NSSize(width: 150, height: 96), pad: CGFloat = 12
  let size = NSSize(width: cell.width * CGFloat(names.count) + 2 * pad, height: cell.height + 2 * pad)
  let rep = bitmap(Int(size.width * 2), Int(size.height * 2))
  rep.size = size
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  NSColor.white.setFill(); NSRect(origin: .zero, size: size).fill()
  for (i, name) in names.enumerated() {
    let x = pad + CGFloat(i) * cell.width
    for (j, dark) in [false, true].enumerated() {
      let strip = NSRect(x: x + 10, y: pad + 40 + CGFloat(1 - j) * 26, width: cell.width - 20, height: 24)
      (dark ? NSColor(white: 0.15, alpha: 1) : NSColor(white: 0.93, alpha: 1)).setFill(); strip.fill()
      let s = symbol(name)
      let tinted = NSImage(size: s.size, flipped: false) { r in
        s.draw(in: r); (dark ? NSColor.white : NSColor.black).set(); r.fill(using: .sourceAtop); return true
      }
      tinted.draw(in: NSRect(x: strip.midX - s.size.width / 2, y: strip.midY - s.size.height / 2,
                             width: s.size.width, height: s.size.height))
    }
    let label = "\(i + 1). \(name)" as NSString
    label.draw(at: NSPoint(x: x + 10, y: pad + 12), withAttributes: [.font: NSFont.systemFont(ofSize: 12)])
  }
  NSGraphicsContext.restoreGraphicsState()
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
  print(out)
}

if args.first == "--sheet", args.count >= 3 {
  sheet(args[1], Array(args.dropFirst(2)))
} else if args.count == 2 {
  icons(args[0], args[1])
} else {
  print("Usage: swift make_icons.swift <symbol> <output-dir>\n       swift make_icons.swift --sheet <out.png> <symbol>...")
  exit(1)
}
