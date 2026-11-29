import AppKit
import Combine
import SwiftUI

// MARK: - App


/// Borderless panel that can still take keyboard focus (Esc) and drags.
final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class App: NSObject, NSApplicationDelegate {
    private var dot: NSStatusItem!
    private var model: Model!
    private var timer: Timer?

    func applicationDidFinishLaunching(_ note: Notification) {
        // The old divider no longer exists; forget its saved slot.
        UserDefaults.standard.removeObject(forKey: "NSStatusItem Preferred Position divider")
        UserDefaults.standard.removeObject(forKey: "NSStatusItem Visible divider")
        model = Model()
        dot = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        dot.autosaveName = "dot"
        dot.behavior = []
        dot.button?.target = self
        dot.button?.action = #selector(dotClicked)
        dot.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        drawDot()
        // Scroll on the dot: down shows the hidden icons, up hides them. On macOS 27 the menu bar
        // host receives the scroll, not MenuDot, so watch scrolls globally and check the pointer.
        NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
            MainActor.assumeIsolated {
                guard let self, abs(e.scrollingDeltaY) > 0.5,
                      let f = self.dot.button?.window?.frame,
                      f.insetBy(dx: -4, dy: -4).contains(NSEvent.mouseLocation) else { return }
                let down = e.isDirectionInvertedFromDevice ? e.scrollingDeltaY > 0 : e.scrollingDeltaY < 0
                if down != self.model.expanded { self.setExpanded(down) }
            }
        }
        // New apps: give them a moment to create their icon, then put them on a shelf (Shown).
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            for delay in [2.0, 6.0] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { MainActor.assumeIsolated { self?.model.refresh() } }
            }
        }
    }

    func applicationWillTerminate(_ note: Notification) { model.releaseAll() }

    /// A 6 pt dot, filled when collapsed and a ring when the hidden shelf is out.
    /// Drawn by hand: SF Symbols would load the whole symbol catalogue into memory.
    private func drawDot() {
        let filled = !model.expanded
        let img = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { r in
            let circle = NSBezierPath(ovalIn: r.insetBy(dx: 2, dy: 2))
            NSColor.black.set()
            if filled { circle.fill() } else { circle.lineWidth = 1.2; circle.stroke() }
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "MenuDot"
        dot.button?.image = img
    }

    @objc private func dotClicked() {
        let e = NSApp.currentEvent
        if e?.type == .rightMouseUp || e?.modifierFlags.contains(.option) == true { showMenu(); return }
        setExpanded(!model.expanded)
    }

    private func setExpanded(_ on: Bool) {
        model.refresh()
        model.setExpanded(on)
        drawDot()
        timer?.invalidate()
        if on { armTimer() }
    }

    private func armTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.model.expanded else { return }
                if let s = self.dot.button?.window?.screen ?? NSScreen.main, s.frame.contains(NSEvent.mouseLocation),
                   NSEvent.mouseLocation.y > s.frame.maxY - 40 { self.armTimer() }
                else { self.setExpanded(false) }
            }
        }
        timer?.tolerance = 1
    }

    private var panel: NSPanel?
    private var outsideMonitor: Any?
    private var keyMonitor: Any?
    private var modelWatch: AnyCancellable?

    /// Right-click or Option-click: the shelves drop down below the dot, kept inside the screen.
    private func showMenu() {
        if panel?.isVisible == true { closePanel(); return }
        model.refresh()
        let p = panel ?? makePanel()
        panel = p
        guard fitPanel() else { return }
        p.makeKeyAndOrderFront(nil)
        // A shelf that gains a row while the panel is open needs a taller panel, or SwiftUI
        // squeezes the shelves and the extra row is drawn over the next one.
        modelWatch = model.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { _ = self?.fitPanel() } }
        }
        outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.closePanel() }
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            if e.keyCode == 53 { MainActor.assumeIsolated { self?.closePanel() }; return nil }   // Esc
            return e
        }
    }

    /// Sizes the panel to its content, below the dot and inside the screen.
    @discardableResult
    private func fitPanel() -> Bool {
        guard let p = panel, let dotFrame = dot.button?.window?.frame,
              let screen = dot.button?.window?.screen ?? NSScreen.main else { return false }
        let size = p.contentView?.fittingSize ?? NSSize(width: 560, height: 420)
        let vis = screen.visibleFrame                      // below the menu bar
        let x = min(max(dotFrame.midX - size.width / 2, vis.minX + 8), vis.maxX - size.width - 8)
        let y = vis.maxY - 6 - size.height
        p.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
        return true
    }

    /// Closing throws the panel away, so its views and icons do not sit in memory.
    private func closePanel() {
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        modelWatch = nil
        Model.iconCache.removeAll()
        if let m = outsideMonitor { NSEvent.removeMonitor(m) }
        if let m = keyMonitor { NSEvent.removeMonitor(m) }
        outsideMonitor = nil
        keyMonitor = nil
    }

    private func makePanel() -> NSPanel {
        let p = KeyPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .popUpMenu
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.isReleasedWhenClosed = false
        let blur = NSVisualEffectView()
        blur.material = .menu
        blur.state = .active
        blur.wantsLayer = true
        blur.layer?.cornerRadius = 10
        blur.layer?.masksToBounds = true
        let host = NSHostingView(rootView: ShelfView().environmentObject(model))
        host.translatesAutoresizingMaskIntoConstraints = false
        blur.addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: blur.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: blur.trailingAnchor),
            host.topAnchor.constraint(equalTo: blur.topAnchor),
            host.bottomAnchor.constraint(equalTo: blur.bottomAnchor),
        ])
        p.contentView = blur
        return p
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = App()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
