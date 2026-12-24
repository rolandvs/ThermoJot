<img src="ThermoJot/Assets.xcassets/AppIcon.appiconset/AppIcon1024x1024.png" width="96" align="right" alt="ThermoJot icon">

# ThermoJot

**Quick notes to your ticket printer.**

ThermoJot is a small iPhone app that prints text on a pocket thermal receipt printer over Bluetooth. Copy a shopping list, a to-do or a memo, paste it into ThermoJot, tap Print and tear it off.

## Features

- Three text sizes: Normal, Tall and Large
- Left, center or right alignment, and bold
- **Image mode** renders the text as a picture, so emoji and characters outside the printer's own font print too
- Feed paper with one tap
- Remembers your printer and reconnects automatically
- English, Dutch, German and French
- No account, no tracking, no internet connection

## Printers

ThermoJot talks to **58 mm Bluetooth Low Energy receipt printers that understand ESC/POS** commands. Most compact "58 mm" Bluetooth printers do; they often have "58" in their Bluetooth name.

Text is sent in code page Windows-1252 (so €, é, ë and friends work). Image mode prints a 384-dot-wide raster image with `GS v 0`.

Not supported: Bluetooth Classic-only printers, and the "cat"-style mini printers that use their own protocol instead of ESC/POS.

![mp](img/MobilePrinter.png)


## Requirements

- iPhone with iOS 26 or later
- Xcode 27 or later on a Mac to build it

## Build and run on your own iPhone

1. Clone the repository and open `ThermoJot.xcodeproj` in Xcode.
2. Select the **ThermoJot** target → **Signing & Capabilities** and change two things:
   - **Team:** pick your own Apple ID (a free one works).
   - **Bundle Identifier:** change `com.somebody.ThermoJot` to something of your own, for example `com.yourname.ThermoJot`. Bundle IDs are unique, so the original can't be used by anyone else.
3. Connect your iPhone, select it as the run destination and press **⌘R**.
4. First time only: turn on **Developer Mode** on the iPhone (Settings → Privacy & Security, at the bottom; it appears after Xcode has seen the phone). With a free Apple ID, also trust your developer profile under Settings → General → VPN & Device Management.

With a free Apple ID the app keeps working for 7 days; run it from Xcode again to renew.

## Project layout

| File | What it does |
|---|---|
| `ThermoJot/ContentView.swift` | Main screen: text editor, print settings, printer picker |
| `ThermoJot/PrinterManager.swift` | Bluetooth: scanning, connecting, sending data in chunks |
| `ThermoJot/ESCPOS.swift` | Builds the ESC/POS bytes for text mode and image mode |
| `ThermoJot/AboutView.swift` | About sheet |
| `ThermoJot/*.xcstrings` | Translations |

## Privacy

ThermoJot collects no data. Your text stays on your iPhone and is only sent to your own printer.

![mp](img/ThermoJot.png)


## Feedback

Open an issue if you found a bug or have an idea!

## License

MIT Copyright ©2026 by Roland van Straten. See [LICENSE](LICENSE).

ESC/POS is a trademark of Seiko Epson Corporation.
