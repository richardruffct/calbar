# AGENTS.md

Guidance for AI coding agents working on CalBar. See `README.md` for what the app does.

## Stack

- Swift 5 language mode, Swift Package Manager. There's no Xcode project; don't add one.
- AppKit for the shell: `NSStatusItem` + `NSPopover` (`.transient`), in `AppDelegate.swift`.
- SwiftUI for the popover content (`CalendarView.swift`), hosted in `NSHostingController`
  with `sizingOptions = .preferredContentSize`.
- No third-party dependencies. Keep it that way unless asked.
- Deployment target is macOS 14.

## Build and verify

```sh
swift build -c release   # must finish with no errors and no warnings
make run                 # run from ./build
make install             # replace /Applications/CalBar.app and relaunch
```

`make install` quits the running app and replaces `/Applications/CalBar.app`. Only run it
when the user wants the installed copy updated.

There's no test target. To check `CalendarModel` logic, compile it with a throwaway
`main.swift` outside the repo:

```sh
swiftc -o /tmp/t Sources/CalBar/CalendarModel.swift /path/to/main.swift && /tmp/t
```

## Design rules

These come from the owner. Don't change them without asking:

- **No appointments or events.** It's a date reference, not an agenda.
- **Whole months only.** The first row contains the 1st and the last row contains the
  last day. Spill-over days from adjacent months are shown greyed out. A month never
  starts partway down the grid. The row count varies (4–6) with the month.
- **Everything is keyboard navigable.** Any new control needs a key.
- Use the system locale and `Calendar.autoupdatingCurrent` (first weekday, formats).
  Never hard-code Sunday or Monday as the first day.
- Native macOS look (adapts to light/dark). Don't copy the Windows styling.

## Code notes

- `CalendarModel` (`@MainActor`, `ObservableObject`) owns all state. Views stay thin.
  - The selected day is always inside the displayed `month`.
  - `preferredDay` remembers the last day picked, so moving 31 Jan → Feb → Mar comes back to
    the 31st. Month-level moves go through `moveTo(monthContaining:)`.
  - `gridRows` updates only at day level, so the popover keeps its size while zoomed out.
  - Zoom levels: `.days`, `.months`, `.years`, `.decades`. Period grids are 4 columns × 3 rows.
- Keys are handled in `AppDelegate.handleKey` with an `NSEvent` local monitor that runs
  only while the popover is open. Return `true` to swallow a key. ⌘-shortcuts pass through.
- The popover reopens at today (`goToToday()` in `showPopover`).
- `lastClose` stops a click on the icon from closing the transient popover and then
  reopening it straight away.
- The menu-bar icon is drawn in code (`makeIcon(day:)`) as a template image.

## Git

- Commit messages are one line, in third-person singular present tense
  (e.g. "Adds year zoom level"). Don't add co-author trailers or "Generated with" footers.
- Commit or push only when the user asks.
