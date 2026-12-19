import AppKit
import SwiftUI
import Carbon

/// A Spotlight-style panel that takes keyboard focus without activating gifmode,
/// so the app you were typing in (e.g. Messages) stays frontmost and can receive the paste.
final class SearchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private var panel: SearchPanel!
    private var settingsWindow: NSWindow?
    private var keyMonitor: Any?
    private let model = SearchModel()

    func applicationDidFinishLaunching(_ note: Notification) {
        setUpMainMenu()
        AppSettings.shared.enableLaunchAtLoginOnFirstRun()
        setUpStatusItem()
        setUpPanel()
        HotKey.shared.action = { [weak self] in self?.togglePanel() }
        if !HotKey.shared.register(AppSettings.shared.shortcut) {
            HotKey.shared.register(.default)
        }
        model.onPick = { [weak self] gif in self?.send(gif, paste: true) }
        if model.hasProviders { model.scheduleSearch(immediately: true) } else { openSettings() }
    }

    /// Menu bar apps have no visible main menu, but text fields still need Edit
    /// key equivalents (⌘V, ⌘C, ⌘X, ⌘A, ⌘Z) to come from one.
    private func setUpMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        appMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(withTitle: "Quit gifmode", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
    }

    // MARK: Status item

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let b = statusItem.button {
            b.image = NSImage(systemSymbolName: "sparkle.magnifyingglass", accessibilityDescription: "gifmode")
            b.image?.isTemplate = true
            b.target = self
            b.action = #selector(statusClicked)
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    @objc private func statusClicked() {
        let e = NSApp.currentEvent
        if e?.type == .rightMouseUp || e?.modifierFlags.contains(.control) == true {
            let menu = NSMenu()
            menu.addItem(withTitle: "Search GIFs  \(AppSettings.shared.shortcut.display)", action: #selector(showPanelFromMenu), keyEquivalent: "").target = self
            menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: "Quit gifmode", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else {
            togglePanel()
        }
    }

    @objc private func showPanelFromMenu() { showPanel() }

    // MARK: Panel

    private func setUpPanel() {
        panel = SearchPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 540),
                            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
                            backing: .buffered, defer: true)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: SearchView(model: model, openSettings: { [weak self] in
            self?.openSettings()
        }))
    }

    private func togglePanel() {
        panel.isVisible ? hidePanel() : showPanel()
    }

    private func showPanel() {
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        if let f = screen?.visibleFrame {
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(x: f.midX - size.width / 2, y: f.minY + f.height * 0.62 - size.height / 2))
        }
        panel.makeKeyAndOrderFront(nil)
        if model.tab == .results, model.items.isEmpty, model.hasProviders { model.scheduleSearch(immediately: true) }
        installKeyMonitor()
    }

    private func hidePanel() {
        model.selected = nil
        panel.orderOut(nil)
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    func windowDidResignKey(_ notification: Notification) {
        if (notification.object as? NSWindow) === panel { hidePanel() }
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, e.window === self.panel else { return e }
            switch Int(e.keyCode) {
            case kVK_Escape: self.hidePanel(); return nil
            case kVK_Return, kVK_ANSI_KeypadEnter:
                let items = self.model.items
                guard !items.isEmpty else { return nil }
                let gif = items[min(self.model.selected ?? 0, items.count - 1)]
                if e.modifierFlags.contains(.command) {
                    self.send(gif, paste: false)
                } else {
                    self.model.pick(gif)
                }
                return nil
            case kVK_DownArrow: return self.model.move(.down) ? nil : e
            case kVK_UpArrow: return self.model.move(.up) ? nil : e
            case kVK_LeftArrow: return self.model.move(.left) ? nil : e
            case kVK_RightArrow: return self.model.move(.right) ? nil : e
            case kVK_ANSI_S where e.modifierFlags.contains(.command):
                self.model.tab = .results
                self.model.kind = self.model.kind == .gifs ? .stickers : .gifs
                return nil
            case kVK_ANSI_F where e.modifierFlags.contains(.command):
                if let s = self.model.selected, self.model.items.indices.contains(s) {
                    self.model.toggleFavorite(self.model.items[s])
                }
                return nil
            default:
                // Typing while browsing the grid goes back to the search field.
                if self.model.selected != nil, e.modifierFlags.intersection([.command, .control]).isEmpty,
                   e.characters?.isEmpty == false {
                    self.model.selected = nil
                }
                return e
            }
        }
    }

    // MARK: Sending

    private func send(_ gif: GIF, paste: Bool) {
        let settings = AppSettings.shared
        Task { @MainActor in
            do {
                try await GIFStore.copy(gif)
            } catch {
                model.showToast("Couldn't download that GIF")
                return
            }
            if paste, settings.autoPaste, settings.accessibilityTrusted {
                hidePanel()
                try? await Task.sleep(for: .milliseconds(120))
                GIFStore.pasteIntoFrontApp()
            } else {
                model.showToast(paste && settings.autoPaste ? "Copied: press ⌘V (grant paste access in Settings)" : "Copied")
                try? await Task.sleep(for: .milliseconds(paste ? 900 : 500))
                hidePanel()
            }
        }
    }

    // MARK: Settings

    @objc func openSettings() {
        hidePanel()
        if settingsWindow == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(onChange: { [weak self] in
                self?.model.scheduleSearch()
            })))
            w.title = "gifmode Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            settingsWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
