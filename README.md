# CalBar

A small macOS menu-bar calendar, inspired by the Windows 10 clock/calendar flyout.
Click the icon in the menu bar to see a live clock and the current month, to check
what day of the week a date falls on, or to get a quick sense of time. It doesn't
show appointments or events.

## Features

- **Menu-bar icon** that shows today's day number and updates at midnight and after sleep.
- **Whole-month grid.** The 1st is always in the top row and the last day in the bottom
  row. Days from the next or previous month fill the gaps, greyed out. A month never
  starts partway down the grid.
- **Zoom out** by clicking the title: days → months of the year → years of the decade →
  decades of the century. Click a cell to zoom back in.
- **Keyboard navigation** at every zoom level (see below).
- A footer shows the selected date, how far it is from today ("In 16 days") and the week number.
- Follows your system locale (first day of the week, 12/24-hour clock, month names) and
  light/dark mode.
- **Detach** the calendar by dragging it away from the menu bar (or pressing `D`). It
  becomes a small floating panel that stays open when you switch to other apps. Press `D`
  again, or drag it back up under the icon, to put it back. Close it with Esc or by clicking
  the menu-bar icon.
- Optional **Open at Login** (right-click the icon).

## Keyboard

| Key | Action |
|---|---|
| ← → ↑ ↓ | Move the highlight (↑↓ move a whole row) |
| `[` `]` or fn↑ / fn↓ | Previous / next page (month, year, decade or century) |
| ⇧ + page key | Jump further: a year in the day view, ten pages elsewhere |
| Return / Space / `=` | Zoom in |
| `-` or click the title | Zoom out |
| `T` or fn← | Go to today |
| Esc | Back to the day view, then close |
| `D` | Detach into a floating panel / reattach to the menu bar |

Right-click (or Control-click) the icon for **Open at Login**, the key list and **Quit**.

## Requirements

- macOS 14 (Sonoma) or later
- Xcode, or the Xcode Command Line Tools (Swift 5.10+)

## Install on a new machine

1. Install the Command Line Tools if you don't have Xcode:

   ```sh
   xcode-select --install
   ```

2. Clone and install:

   ```sh
   git clone git@github.com:richardruffct/calbar.git
   cd calbar
   make install
   ```

   This builds a release binary, wraps it in a signed (ad-hoc) `CalBar.app`, copies
   it to `/Applications` and launches it. The calendar icon appears in the menu bar.

3. Optional: right-click the icon and choose **Open at Login**.

Because the app is built locally, Gatekeeper doesn't quarantine it, so it opens without
an "unidentified developer" prompt. If you copy a built `CalBar.app` to another Mac
instead of building it there, you may need to right-click → **Open** the first time.

## Development

| Command | What it does |
|---|---|
| `make build` | `swift build -c release` |
| `make app` | Build and assemble `build/CalBar.app` |
| `make run` | Build and run from `./build` without installing |
| `make install` | Build, replace `/Applications/CalBar.app` and relaunch |
| `make clean` | Remove `.build` and `build` |
| `make icon` | Regenerate `Resources/AppIcon.icns` from `scripts/make-icon.swift` |

You can also open `Package.swift` in Xcode to edit and debug.

## Uninstall

Turn off **Open at Login** first if you enabled it, then quit CalBar and delete the app:

```sh
osascript -e 'tell application id "local.calbar.CalBar" to quit'
rm -rf /Applications/CalBar.app
```

## Project layout

```
Package.swift                 Swift package (executable target, macOS 14+)
Makefile                      Build, bundle, install
Resources/Info.plist          App bundle metadata (LSUIElement = menu-bar only)
Resources/AppIcon.icns        App icon (generated; see `make icon`)
scripts/make-icon.swift       Draws the app icon in code
Sources/CalBar/
  main.swift                  App entry point
  AppDelegate.swift           Status item, popover, keyboard handling, menu
  CalendarModel.swift         Dates, grids, zoom levels, navigation
  CalendarView.swift          SwiftUI views
```
