import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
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

        let host = NSHostingController(rootView: CalendarView(model: model))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient
        popover.delegate = self

        // Keep "today" and the menu-bar icon right across midnight and sleep.
        let refresh: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.dayMayHaveChanged() }
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: .NSCalendarDayChanged, object: nil, queue: .main, using: refresh))
        observers.append(NotificationCenter.default.addObserver(
            forName: NSNotification.Name.NSSystemClockDidChange, object: nil, queue: .main, using: refresh))
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: refresh))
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
        if popover.isShown {
            popover.performClose(nil)
        } else if Date().timeIntervalSince(lastClose) > 0.25 {
            // The transient popover already closed itself on mouse-down of this
            // same click; don't immediately reopen it.
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        model.goToToday()
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        startKeyMonitor()
    }

    func popoverDidClose(_ notification: Notification) {
        lastClose = Date()
        stopKeyMonitor()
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
        let shift = modifiers.contains(.shift)
        switch keyCode {
        case 123: model.moveDays(-1)                       // ←
        case 124: model.moveDays(1)                        // →
        case 126: model.moveDays(-7)                       // ↑
        case 125: model.moveDays(7)                        // ↓
        case 116: model.moveMonths(shift ? -12 : -1)       // Page Up  (fn ↑)
        case 121: model.moveMonths(shift ? 12 : 1)         // Page Down (fn ↓)
        case 115: model.goToToday()                        // Home (fn ←)
        case 53:  popover.performClose(nil)                // Esc
        default:
            switch characters?.lowercased() {
            case "t": model.goToToday()
            case "[": model.moveMonths(shift ? -12 : -1)
            case "]": model.moveMonths(shift ? 12 : 1)
            default: return false
            }
        }
        return true
    }

    // MARK: Menu

    private func showMenu() {
        let menu = NSMenu()

        let login = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())

        let help = NSMenuItem(title: "Keys: arrows move · [ ] or fn↑↓ month · ⇧ for year · T today · Esc close",
                              action: nil, keyEquivalent: "")
        help.isEnabled = false
        menu.addItem(help)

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
