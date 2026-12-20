# gifmode

**Fast GIF and sticker search for macOS, from the menu bar or one keystroke.**

gifmode opens a Spotlight-style panel over whatever app you're in, searches GIPHY and KLIPY at once, and pastes the real animated GIF straight into your conversation. It's built to replace the built-in Messages `#images` search, which sets a low bar.

## Features

- **One shortcut, any app:** press **⌥⌘G** (changeable) or click the menu bar icon. The panel opens without taking focus from the app you were typing in.
- **Two sources, one grid:** GIPHY and KLIPY are searched in parallel, interleaved, and de-duplicated.
- **GIFs and stickers:** switch with **⌘S**. Stickers keep their transparent backgrounds.
- **A grid that respects the GIF:** masonry layout keeps each result's real shape, with animated previews.
- **Paste, copy or drag:** Return pastes the actual animated `.gif` file into the frontmost app, ⌘Return copies it, or drag it anywhere.
- **Trending, favorites, recents:** an empty search shows what's trending, and the tabs keep what you use.
- **Safe key handling:** API keys live in the Keychain, are tested before saving, can't be changed by a stray keystroke, and the previous key is one click away.
- **Stays out of the way:** menu-bar only, launches at login, content rating filter.

## Keyboard shortcuts

| Keys | Action |
| --- | --- |
| ⌥⌘G | Open or close gifmode (change it in Settings → General) |
| Return | Paste the selected result into the app you were in |
| ⌘Return | Copy the selected result |
| ↑ ↓ ← → | Browse the grid (↓ from the search field starts browsing) |
| ⌘S | Switch between GIFs and stickers |
| ⌘F | Add or remove the selected result from favorites |
| Esc | Close the panel |

## Requirements

- macOS 14 or later
- A free API key from [GIPHY](https://developers.giphy.com/dashboard/) and/or [KLIPY](https://klipy.com/docs). Both is best.
- To build the menu bar app: Swift 6 (the Xcode Command Line Tools are enough)
- To build the Messages extension: full Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen), and an Apple developer team (a free Apple ID works)

## Install

```bash
git clone https://github.com/JRW2252/gifmode.git
cd gifmode
scripts/build-app.sh --install
```

This builds a release, copies `gifmode.app` to `/Applications`, and launches it. Run `scripts/build-app.sh` without `--install` to build `build/gifmode.app` only.

### First run

1. Right-click the menu bar icon → **Settings…**
2. Under **Sources**, click **Add Key…** for GIPHY and/or KLIPY, paste the key, and **Save**. gifmode checks the key before keeping it. **Test sources** confirms GIFs and stickers work for each one.
3. To paste with Return, allow gifmode in **System Settings → Privacy & Security → Accessibility**. Without it, picked results are copied and you press ⌘V yourself.

Builds are ad-hoc signed, so macOS may forget the Accessibility permission after a rebuild. If pasting stops working, remove gifmode from that list and add it again.

## Messages extension (iPhone and iPad)

`Messages/` contains a Messages app extension with the same search, for use inside Messages on iPhone and iPad (it appears under the **+** menu's **More** section). It shares the search code with the Mac app.

```bash
cd Messages
xcodegen generate
open gifmodeMessages.xcodeproj
```

Set `DEVELOPMENT_TEAM` in `Messages/project.yml` to your own team ID before building.

On the Mac, Messages discovers the extension but only lists Apple's own apps in its **+** menu, so use the gifmode shortcut there instead.

## Project layout

```
Sources/gifmode/       Menu bar app (SwiftPM, AppKit + SwiftUI)
  AppDelegate.swift      Status item, floating search panel, key handling, paste
  Providers.swift        GIPHY and KLIPY clients and result merging (shared with Messages)
  SearchModel.swift      Search state, paging, favorites, recents, grid layout
  SearchView.swift       Search panel UI
  SettingsView.swift     Settings: keys, shortcut recorder, login item, paste access
  Settings.swift         Keychain storage, key backup, launch at login
  HotKey.swift           Global shortcut (Carbon) and shortcut model
  GIFStore.swift         Download cache, clipboard, drag and drop, paste
Tests/gifmodeTests/    Unit tests (Swift Testing) with JSON fixtures for provider parsing
Support/Info.plist     Menu bar app bundle settings
scripts/build-app.sh   Builds, signs (ad-hoc) and optionally installs the app
Messages/              Messages extension (XcodeGen project.yml, app and extension sources)
```

## Tests

```bash
swift test
```

Covers provider URL building and response parsing, result merging, cache file naming, grid layout and shortcuts. CI runs the tests and builds the Messages app on every push and pull request.

## Privacy

- Searches go directly from your Mac to GIPHY and KLIPY. There's no gifmode server.
- API keys are stored in your Keychain. API requests aren't written to the on-disk network cache.
- KLIPY asks for a per-user id. gifmode sends a random id generated on first run.
- Downloaded GIFs are cached in `~/Library/Caches/gifmode` so pasting and dragging work.

## Notes

- Tenor isn't a source: Google shut down the Tenor API in June 2026.
- GIPHY's free key allows about 100 searches an hour, KLIPY's test key about 100 a minute.
