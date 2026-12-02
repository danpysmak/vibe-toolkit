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

// A sheet to choose from: each candidate large, then at menu bar size on a light and a dark strip,
// numbered, with its name; six to a row. Names this macOS doesn't have are skipped.
func sheet(_ out: String, _ names: [String]) {
  let known = names.filter { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil }
  for n in names where !known.contains(n) { print("skipped \(n): not an SF Symbol on this macOS") }
  guard !known.isEmpty else { fatalError("none of those are SF Symbols") }
  let perRow = 6, rows = (known.count + perRow - 1) / perRow, cols = min(perRow, known.count)
  let cell = NSSize(width: 150, height: 150), pad: CGFloat = 12
  let size = NSSize(width: cell.width * CGFloat(cols) + 2 * pad, height: cell.height * CGFloat(rows) + 2 * pad)
  let rep = bitmap(Int(size.width * 2), Int(size.height * 2))
  rep.size = size
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  NSColor.white.setFill(); NSRect(origin: .zero, size: size).fill()
  func tinted(_ s: NSImage, _ color: NSColor) -> NSImage {
    NSImage(size: s.size, flipped: false) { r in s.draw(in: r); color.set(); r.fill(using: .sourceAtop); return true }
  }
  for (i, name) in known.enumerated() {
    let x = pad + CGFloat(i % perRow) * cell.width
    let y = pad + CGFloat(rows - 1 - i / perRow) * cell.height  // first row at the top
    // Large, to see the shape.
    if let big = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 34, weight: .regular)) {
      let t = tinted(big, .black)
      t.draw(in: NSRect(x: x + (cell.width - big.size.width) / 2, y: y + 92 + (48 - big.size.height) / 2,
                        width: big.size.width, height: big.size.height))
    }
    // Menu bar size, light and dark.
    for (j, dark) in [false, true].enumerated() {
      let strip = NSRect(x: x + 10, y: y + 34 + CGFloat(1 - j) * 26, width: cell.width - 20, height: 24)
      (dark ? NSColor(white: 0.15, alpha: 1) : NSColor(white: 0.93, alpha: 1)).setFill(); strip.fill()
      let s = symbol(name)
      tinted(s, dark ? .white : .black).draw(in: NSRect(x: strip.midX - s.size.width / 2, y: strip.midY - s.size.height / 2,
                                                         width: s.size.width, height: s.size.height))
    }
    ("\(i + 1). \(name)" as NSString).draw(at: NSPoint(x: x + 10, y: y + 10), withAttributes: [.font: NSFont.systemFont(ofSize: 11)])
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
