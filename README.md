# gifmode

A macOS menu bar GIF and sticker search built to beat the built-in Messages `#images` search.

## Use
- Click the menu bar icon, or press **⌥⌘G** anywhere, including inside Messages. You can change the shortcut in Settings → General.
- Type to search. **Return** pastes the selected (or first) result straight into the app you were in. **⌘Return** only copies it.
- **⌘S** switches between GIFs and stickers. Arrow keys browse the grid, **⌘F** adds a favorite, **Esc** closes.
- Drag any result into a conversation. Right-click for Copy, Favorite or Show in Finder.
- An empty search shows trending. The Favorites and Recent tabs keep the ones you use.

## Why it's better than the native search
- Two sources, GIPHY and KLIPY, searched in parallel and interleaved, with duplicates removed.
- A masonry grid that keeps each GIF's real shape, with animated previews.
- Keyboard-first, opens over any app, and pastes the real animated `.gif` file.
- Stickers as well as GIFs, a rating filter, recents and favorites.

## Setup
1. Build and install: `scripts/build-app.sh --install` (copies to /Applications and launches). Plain `scripts/build-app.sh` builds `build/gifmode.app` only.
2. Open Settings from the menu bar icon (right-click) and add a free API key for GIPHY and/or KLIPY.
   Keys are tested before saving, kept in the Keychain, and the previous key can be restored in one click.
3. For auto-paste, allow gifmode in System Settings → Privacy & Security → Accessibility.
   Builds are ad-hoc signed, so after a rebuild you may need to remove gifmode there and add it again.

gifmode opens at login by default (switch it off in Settings → General). Requires macOS 14+.
The menu bar app builds with the Command Line Tools alone.

## Messages extension (iPhone)
`Messages/` holds a Messages app extension that searches the same sources from inside Messages.
It's generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `Messages/project.yml` and needs full Xcode.

```bash
cd Messages && xcodegen generate
```

Set `DEVELOPMENT_TEAM` in `project.yml` to your own team before building.
Mac Messages finds the extension but only lists Apple's own apps in its + menu, so on the Mac use the shortcut instead.
On iPhone and iPad it appears under the + menu's More section.

## Notes
- Tenor's API shut down in June 2026, so it isn't a source.
- KLIPY asks for a per-user id. gifmode sends a random id generated on first run.
