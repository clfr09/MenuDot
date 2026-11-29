# MenuDot

A tiny menu bar organiser for macOS 27. One dot in the menu bar, three shelves behind it.

![MenuDot shelves](docs/shelf.png)

- **Shown**: always in the menu bar. On first launch every app found in the menu bar starts here, and so does any app that appears later.
- **Hidden behind the dot**: appear when you click the dot or scroll down on it, and hide again after 10 seconds (or when you scroll up).
- **Always hidden**: never in the menu bar.

On a new Mac, MenuDot may ask for access to the Control Center Preferences folder. Click **Use This Folder** in the preselected folder. MenuDot remembers the selection the next time it launches. Reopen MenuDot from Applications to bring the picker back if you dismissed it.

Right-click (or Option-click) the dot to open the shelves. No apps are built in: MenuDot lists whatever is actually in your menu bar. Drag an app icon from one shelf to another, or right-click it and pick a shelf. The change takes effect in the menu bar within a quarter of a second.

## How it works

macOS 27 no longer lets an app push other status items off screen with a wide spacer item, and it draws status items without per-item windows. What it does have is a per-app "Allow in the Menu Bar" switch, which MenuBarAgent keeps in the `trackedApplications` preference of the `group.com.apple.controlcenter` container. MenuDot flips that switch for each app according to its shelf, through CoreFoundation's container-aware preference calls (a plain file write is ignored until MenuBarAgent restarts).

Consequences:

- Hiding works per app, not per icon.
- System icons (Wi-Fi, battery, clock) are left to System Settings > Control Center.
- When MenuDot quits it switches every app it turned off back on, so nothing stays hidden.
- No Screen Recording or Accessibility permission is needed.

## Footprint

About 500 lines of Swift, a 178 KB binary and 13 MB of memory at idle (an empty AppKit menu bar app uses 12 MB on the same machine). No timers or polling while idle: it only wakes on a click, a scroll on the dot, or an app launch. The shelf panel and its icons are thrown away when it closes.

## Build

```sh
./build.sh
```

Runs the tests, builds `MenuDot.app` with `swiftc` (no Xcode project), signs it ad hoc and installs it to `~/Applications`. Requires macOS 27 and the Swift toolchain from the Command Line Tools.

`tools/screenshot-src` renders the shelf image above from the installed app's settings.

## Credits

The `trackedApplications` format and the container-aware preference calls come from the macOS 27 work in [Ice](https://github.com/jordanbaird/Ice) (pull request #995). MenuDot is therefore released under the GPL-3.0, like Ice.
