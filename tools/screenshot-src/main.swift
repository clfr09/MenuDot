import AppKit
import SwiftUI

// Renders the shelf dropdown with the installed MenuDot's shelves to a PNG, without
// screen recording: the real SwiftUI view is drawn offscreen in dark appearance.
// Usage: tools/screenshot out.png
MainActor.assumeIsolated {
    _ = NSApplication.shared
    NSApp.appearance = NSAppearance(named: .darkAqua)
    let model = Model(defaults: UserDefaults(suiteName: "com.glebo.MenuDot")!, readOnly: true)
    let host = NSHostingView(rootView: ShelfView().environmentObject(model))
    let size = host.fittingSize
    let pad: CGFloat = 24
    let frame = NSRect(x: 0, y: 0, width: size.width + 2 * pad, height: size.height + 2 * pad)
    let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: .darkAqua)
    let root = NSView(frame: frame)
    root.wantsLayer = true
    root.layer?.backgroundColor = NSColor(white: 0.12, alpha: 1).cgColor
    let card = NSView(frame: NSRect(x: pad, y: pad, width: size.width, height: size.height))
    card.wantsLayer = true
    card.layer?.backgroundColor = NSColor(white: 0.2, alpha: 1).cgColor
    card.layer?.cornerRadius = 10
    host.frame = card.bounds
    card.addSubview(host)
    root.addSubview(card)
    window.contentView = root
    root.layoutSubtreeIfNeeded()
    let rep = root.bitmapImageRepForCachingDisplay(in: root.bounds)!
    root.cacheDisplay(in: root.bounds, to: rep)
    let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "shelf.png"
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
    print("wrote \(out) \(Int(frame.width))x\(Int(frame.height)) pt")
}
