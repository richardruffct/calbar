import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private var popover = NSPopover()
    /// The calendar torn off the menu bar. Stays open until closed.
    private var panel: NSPanel?
    private var popoverWasDetached = false
    /// Polls the mouse while a detached calendar is being dragged.
    private var dockTimer: Timer?
    /// True during the slide back under the icon.
    private var docking = false
    private let model = CalendarModel()
    private var keyMonitor: Any?
    private var lastClose = Date.distantPast
    private var observers: [NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.setAccessibilityLabel("CalBar")
        }
        updateStatusIcon()

        popover = makePopover()

        // Keep "today" and the menu-bar icon right across midnight and sleep.
        let refresh: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.dayMayHaveChanged() }
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: .NSCalendarDayChanged, object: nil, queue: .main, using: refresh))
        observers.append(NotificationCenter.default.addObserver(
            forName: NSNotification.Name.NSSystemClockDidChange, object: nil, queue: .main, using: refresh))
        observers.append(NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification, object: nil, queue: .main) { [weak self] note in
                let window = note.object as? NSWindow
                MainActor.assumeIsolated { self?.windowMoved(window) }
            })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: refresh))
    }

    private func makePopover() -> NSPopover {
        let host = NSHostingController(rootView: CalendarView(model: model))
        host.sizingOptions = .preferredContentSize
        let popover = NSPopover()
        popover.contentViewController = host
        popover.behavior = .transient
        popover.delegate = self
        return popover
    }

    private func dayMayHaveChanged() {
        model.refreshToday()
        updateStatusIcon()
    }

    // MARK: Status item

    private func updateStatusIcon() {
        let day = Calendar.autoupdatingCurrent.component(.day, from: Date())
        statusItem.button?.image = Self.makeIcon(day: day)
        statusItem.button?.toolTip = Date().formatted(date: .complete, time: .omitted)
    }

    /// A small calendar glyph showing today's day number (template image so it
    /// follows the menu bar's light/dark appearance).
    private static func makeIcon(day: Int) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let body = NSRect(x: 1.5, y: 1.0, width: 15, height: 15)
            let outline = NSBezierPath(roundedRect: body, xRadius: 3, yRadius: 3)

            NSGraphicsContext.saveGraphicsState()
            outline.addClip()
            NSColor.black.setFill()
            NSRect(x: 0, y: 12.5, width: 18, height: 6).fill()
            NSGraphicsContext.restoreGraphicsState()

            NSColor.black.setStroke()
            outline.lineWidth = 1.2
            outline.stroke()

            let text = "\(day)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .semibold),
                .foregroundColor: NSColor.black,
            ]
            let size = text.size(withAttributes: attrs)
            let area = NSRect(x: 1.5, y: 1.0, width: 15, height: 11.5)
            text.draw(at: NSPoint(x: area.midX - size.width / 2,
                                  y: area.midY - size.height / 2 + 0.5),
                      withAttributes: attrs)
            return true
        }
        image.isTemplate = true
        return image
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
            return
        }
        if let window = detachedWindow {
            // Detached: bring it forward, or close it if it's already in front.
            if window.isKeyWindow && NSApp.isActive {
                closeCalendar()
            } else {
                NSApp.activate()
                window.makeKeyAndOrderFront(nil)
            }
        } else if popover.isShown {
            popover.performClose(nil)
        } else if Date().timeIntervalSince(lastClose) > 0.25 {
            // The transient popover already closed itself on mouse-down of this
            // same click; don't immediately reopen it.
            showPopover()
        }
    }

    private func showPopover(resetToToday: Bool = true) {
        guard let button = statusItem.button else { return }
        if popoverWasDetached {
            // A popover that has been detached doesn't show properly under the
            // icon again, so start with a fresh one.
            popover = makePopover()
            popoverWasDetached = false
        }
        if resetToToday { model.goToToday() }
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        startKeyMonitor()
    }

    func popoverDidClose(_ notification: Notification) {
        lastClose = Date()
        if panel?.isVisible != true { stopKeyMonitor() }
    }

    // MARK: Detaching

    /// Dragging the popover away from the menu bar detaches it in place.
    func popoverShouldDetach(_ popover: NSPopover) -> Bool { true }

    func popoverDidDetach(_ popover: NSPopover) {
        popoverWasDetached = true
        guard let window = popover.contentViewController?.view.window else { return }
        window.level = .floating
        window.hidesOnDeactivate = false   // stay open when another app is active
    }

    /// The calendar's window when it's off the menu bar, either a dragged-off
    /// popover or the panel the D key opens.
    private var detachedWindow: NSWindow? {
        if popover.isDetached, let window = popover.contentViewController?.view.window { return window }
        if let panel, panel.isVisible { return panel }
        return nil
    }

    /// The D key can't detach the popover itself (AppKit has no call for it),
    /// so it opens this panel in the same place instead.
    private func makePanel() -> NSPanel {
        if let panel { return panel }
        let host = NSHostingController(rootView: CalendarView(model: model))
        host.sizingOptions = [.minSize, .maxSize]
        let panel = NSPanel(contentViewController: host)
        panel.styleMask = [.titled, .closable, .utilityWindow]
        panel.title = "CalBar"
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false   // stay open when another app is active
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        self.panel = panel
        return panel
    }

    /// D key: move the open calendar between the menu bar and a floating window.
    private func toggleDetached() {
        if detachedWindow != nil {
            dock()
        } else if let view = popover.contentViewController?.view, let popoverWindow = view.window {
            let panel = makePanel()
            let content = popoverWindow.convertToScreen(view.convert(view.bounds, to: nil))
            panel.setFrame(panel.frameRect(forContentRect: content), display: false)
            popover.close()
            NSApp.activate()
            panel.makeKeyAndOrderFront(nil)
        }
    }

    // MARK: Docking by dragging back

    /// A detached calendar is moving. Watch until the mouse is released, then
    /// dock it if it was let go just under the menu-bar icon.
    private func windowMoved(_ window: NSWindow?) {
        guard let window, window === detachedWindow, dockTimer == nil, !docking else { return }
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.dockTick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        dockTimer = timer
        dockTick()
    }

    private func dockTick() {
        guard let window = detachedWindow else { return stopDockTimer() }
        let near = isUnderIcon(window)
        statusItem.button?.highlight(near)
        if NSEvent.pressedMouseButtons & 1 == 0 {
            stopDockTimer()
            if near { dock() }
        }
    }

    private func stopDockTimer() {
        dockTimer?.invalidate()
        dockTimer = nil
        statusItem.button?.highlight(false)
    }

    /// Puts a detached calendar back under the icon in one movement: a fresh
    /// popover is shown there invisibly, the floating window slides onto it,
    /// and then the two swap without any fade.
    private func dock() {
        guard !docking, let old = detachedWindow, let button = statusItem.button else { return }
        let oldPopover = popover
        let oldIsPanel = old === panel
        guard let oldView = oldIsPanel ? old.contentView : oldPopover.contentViewController?.view else { return }

        popover = makePopover()
        popoverWasDetached = false
        popover.animates = false
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        guard let newView = popover.contentViewController?.view, let newWindow = newView.window else {
            popover.animates = true
            return
        }
        newWindow.alphaValue = 0
        docking = true

        // Move the old window so its calendar lines up with the new popover's.
        let from = old.convertToScreen(oldView.convert(oldView.bounds, to: nil))
        let to = newWindow.convertToScreen(newView.convert(newView.bounds, to: nil))
        var target = old.frame
        target.origin.x += to.minX - from.minX
        target.origin.y += to.maxY - from.maxY

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            old.animator().setFrame(target, display: true)
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.docking = false
                newWindow.alphaValue = 1
                if oldIsPanel {
                    old.orderOut(nil)
                    old.close()
                } else {
                    oldPopover.animates = false
                    oldPopover.close()
                }
                self.popover.animates = true
                NSApp.activate()
                newWindow.makeKey()
                self.startKeyMonitor()
            }
        })
    }

    /// True when the window's top edge is against the menu bar and the icon
    /// is above it.
    private func isUnderIcon(_ window: NSWindow) -> Bool {
        guard let button = statusItem.button, let buttonWindow = button.window else { return false }
        let icon = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let frame = window.frame
        return icon.minY - frame.maxY < 40
            && icon.midX > frame.minX && icon.midX < frame.maxX
    }

    func windowDidBecomeKey(_ notification: Notification) {
        startKeyMonitor()
    }

    func windowWillClose(_ notification: Notification) {
        if !popover.isShown { stopKeyMonitor() }
    }

    private func closeCalendar() {
        if let panel, panel.isVisible {
            panel.close()
        } else if popover.isDetached {
            popover.close()
        } else {
            popover.performClose(nil)
        }
    }

    // MARK: Keyboard

    private func startKeyMonitor() {
        guard keyMonitor == nil else { return }
        // Local monitors are called on the main thread.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let handled = MainActor.assumeIsolated { [keyCode = event.keyCode,
                                                      flags = event.modifierFlags,
                                                      chars = event.charactersIgnoringModifiers] in
                self?.handleKey(keyCode: keyCode, modifiers: flags, characters: chars) ?? false
            }
            return handled ? nil : event
        }
    }

    private func stopKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    /// Returns true when the key was handled.
    private func handleKey(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, characters: String?) -> Bool {
        // Leave ⌘-shortcuts (e.g. ⌘Q) alone.
        if modifiers.contains(.command) { return false }
        // ⇧ with a page key jumps further: a year at day level, ten pages otherwise.
        let pageStep = modifiers.contains(.shift) ? (model.zoom == .days ? 12 : 10) : 1
        switch keyCode {
        case 123: model.move(cells: -1)                    // ←
        case 124: model.move(cells: 1)                     // →
        case 126: model.move(rows: -1)                     // ↑
        case 125: model.move(rows: 1)                      // ↓
        case 116: model.move(pages: -pageStep)             // Page Up  (fn ↑)
        case 121: model.move(pages: pageStep)              // Page Down (fn ↓)
        case 115: animated { self.model.goToToday() }      // Home (fn ←)
        case 36, 76, 49: animated { self.model.zoomIn() }  // Return, Enter, Space
        case 53:                                           // Esc
            if model.zoom == .days {
                closeCalendar()
            } else {
                animated { self.model.goToZoom(.days) }
            }
        default:
            switch characters?.lowercased() {
            case "t": animated { self.model.goToToday() }
            case "[", "{": model.move(pages: -pageStep)
            case "]", "}": model.move(pages: pageStep)
            case "d": toggleDetached()
            case "-", "_": animated { self.model.zoomOut() }
            case "=", "+": animated { self.model.zoomIn() }
            default: return false
            }
        }
        return true
    }

    private func animated(_ change: () -> Void) {
        withAnimation(.easeOut(duration: 0.15), change)
    }

    // MARK: Menu

    private func showMenu() {
        let menu = NSMenu()

        let login = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())

        for line in ["Arrows: move",
                     "[ ] or fn↑ fn↓: previous / next page (⇧ jumps further)",
                     "Click title or −: zoom out · Return or =: zoom in",
                     "T: today · Esc: back to days, then close",
                     "D or drag away: detach / reattach"] {
            let help = NSMenuItem(title: line, action: nil, keyEquivalent: "")
            help.isEnabled = false
            menu.addItem(help)
        }

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit CalBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Couldn't change the login setting"
            alert.runModal()
        }
    }
}
