import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let emojiIconKey = "useEmojiIcon"

    private let mic = MicController()
    private let hud = HUD()
    private var statusItem: NSStatusItem!
    private var hotKey: HotKey?
    private var shownState: MicState?

    private var state: MicState {
        guard mic.isMuted else { return .live }
        return mic.isVerifiedMuted ? .muted : .mutedWithGaps
    }

    private var useEmojiIcon: Bool {
        get { UserDefaults.standard.bool(forKey: AppDelegate.emojiIconKey) }
        set { UserDefaults.standard.set(newValue, forKey: AppDelegate.emojiIconKey) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        hotKey = HotKey(keyCode: Config.hotKeyCode, modifiers: Config.hotKeyModifiers) { [weak self] in
            self?.mic.toggle()
        }

        mic.onChange = { [weak self] in self?.showCurrentState() }
        showCurrentState()
    }

    /// The icon and the HUD are driven by the same verified state, so they can't disagree.
    private func showCurrentState() {
        let state = self.state
        guard state != shownState else { return }
        let isLaunch = shownState == nil
        shownState = state
        updateIcon()
        if !isLaunch { hud.show(state) }
    }

    private func updateIcon() {
        guard let button = statusItem.button else { return }
        if useEmojiIcon {
            button.image = nil
            button.title = StatusIcon.emoji(for: state)
        } else {
            button.title = ""
            button.image = StatusIcon.image(for: state)
        }
        button.toolTip = StatusIcon.description(for: state)
        button.setAccessibilityLabel(StatusIcon.description(for: state))
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let toggle = NSMenuItem(
            title: mic.isMuted ? "Unmute Microphone" : "Mute Microphone",
            action: #selector(toggleMute),
            keyEquivalent: Config.menuKey
        )
        toggle.keyEquivalentModifierMask = Config.menuModifiers
        toggle.target = self
        menu.addItem(toggle)

        if hotKey == nil {
            menu.addItem(warningItem("Hotkey couldn't be registered"))
        }

        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Input Devices"))
        for device in mic.devices {
            menu.addItem(menuItem(for: device))
        }
        if !mic.sawAllDevices {
            menu.addItem(warningItem("Couldn't read the full device list"))
        }

        menu.addItem(.separator())
        let emoji = NSMenuItem(title: "Emoji Icon", action: #selector(toggleEmojiIcon), keyEquivalent: "")
        emoji.target = self
        emoji.state = useEmojiIcon ? .on : .off
        menu.addItem(emoji)

        menu.addItem(.separator())
        let quit = NSMenuItem(
            title: mic.isMuted ? "Quit and Unmute" : "Quit MicMute",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quit.target = self
        menu.addItem(quit)
    }

    private func menuItem(for device: InputDevice) -> NSMenuItem {
        let item = NSMenuItem(title: device.name, action: nil, keyEquivalent: "")
        if device.isRelay {
            item.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: nil)
            item.badge = NSMenuItemBadge(string: "Virtual")
            return item
        }
        let symbol: String
        switch device.status {
        case .muted:
            symbol = "mic.slash"
        case .live:
            symbol = "mic"
        case .bestEffort:
            symbol = "exclamationmark.triangle"
            item.badge = NSMenuItemBadge(string: "May still be live")
        case .unsupported:
            symbol = "exclamationmark.triangle"
            item.badge = NSMenuItemBadge(string: "Can't mute")
        }
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return item
    }

    private func warningItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
        return item
    }

    @objc private func toggleMute() {
        mic.toggle()
    }

    @objc private func toggleEmojiIcon() {
        useEmojiIcon.toggle()
        updateIcon()
    }

    /// The only exit that unmutes, because the menu item says so. Anything else that ends the
    /// app (kill, crash, logout, another process asking it to quit) leaves the mic muted.
    @objc private func quit() {
        mic.onChange = nil
        if mic.isMuted { mic.setMuted(false) }
        NSApp.terminate(nil)
    }
}
