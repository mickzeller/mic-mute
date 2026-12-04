import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let emojiIconKey = "useEmojiIcon"
    private static let holdToTalkKey = "holdToTalk"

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

    private var holdToTalk: Bool {
        get { UserDefaults.standard.bool(forKey: AppDelegate.holdToTalkKey) }
        set { UserDefaults.standard.set(newValue, forKey: AppDelegate.holdToTalkKey) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: [AppDelegate.holdToTalkKey: true])

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        hotKey = HotKey(
            keyCode: Config.hotKeyCode,
            modifiers: Config.hotKeyModifiers,
            onPress: { [weak self] in self?.hotKeyPressed() },
            onRelease: { [weak self] in self?.hotKeyReleased() }
        )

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

    // MARK: - Hotkey: tap to toggle, hold to talk

    /// Uptime at which the hotkey went down; nil while it's up.
    private var hotKeyDownSince: TimeInterval?
    private var pressUnmuted = false
    private var releaseMonitor: Timer?

    private func hotKeyPressed() {
        guard hotKeyDownSince == nil else { return } // key repeat while held
        hotKeyDownSince = ProcessInfo.processInfo.systemUptime
        pressUnmuted = mic.isMuted
        mic.toggle()

        // Second opinion on the release. If the modifiers come up before the key, or the release
        // event never arrives, this still ends the hold, so push-to-talk can't get stuck on.
        let monitor = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            if !NSEvent.modifierFlags.contains(Config.menuModifiers) { self?.hotKeyReleased() }
        }
        RunLoop.main.add(monitor, forMode: .common)
        releaseMonitor = monitor
    }

    private func hotKeyReleased() {
        guard let downSince = hotKeyDownSince else { return }
        hotKeyDownSince = nil
        releaseMonitor?.invalidate()
        releaseMonitor = nil

        // A long hold only ever re-mutes. A slow press can err toward muted, never toward live.
        let held = ProcessInfo.processInfo.systemUptime - downSince
        if holdToTalk, pressUnmuted, held >= Config.holdToTalkThreshold, !mic.isMuted {
            mic.setMuted(true)
        }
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
            menu.addItem(infoItem("Hotkey couldn't be registered"))
        }

        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Microphones"))
        // Virtual devices aren't managed, so listing them is just noise.
        let mics = mic.devices.filter { !$0.isRelay }
        if mics.isEmpty {
            menu.addItem(infoItem("None found"))
        }
        for device in mics {
            menu.addItem(infoItem(device.name, badge: badge(for: device.status)))
        }
        if !mic.sawAllDevices {
            menu.addItem(infoItem("Couldn't read the full device list"))
        }

        menu.addItem(.separator())
        menu.addItem(checkItem(
            "Hold \(Config.hotKeyLabel) to Talk",
            isOn: holdToTalk,
            action: #selector(toggleHoldToTalk)
        ))
        menu.addItem(launchAtLoginItem())
        menu.addItem(checkItem("Emoji Icon", isOn: useEmojiIcon, action: #selector(toggleEmojiIcon)))

        menu.addItem(.separator())
        let quit = NSMenuItem(
            title: mic.isMuted ? "Quit and Unmute" : "Quit MicMute",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quit.target = self
        menu.addItem(quit)
    }

    private func badge(for status: InputDevice.Status) -> String {
        switch status {
        case .muted: return "Muted"
        case .live: return "Live"
        case .bestEffort: return "May still be live"
        case .unsupported: return "Can't mute"
        }
    }

    /// A row that only reports something. No action, so the system draws it dimmed.
    private func infoItem(_ title: String, badge: String? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        if let badge { item.badge = NSMenuItemBadge(string: badge) }
        return item
    }

    private func checkItem(_ title: String, isOn: Bool, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = isOn ? .on : .off
        return item
    }

    private func launchAtLoginItem() -> NSMenuItem {
        guard LoginItem.isInstalled else {
            return infoItem("Launch at Login", badge: "Install first")
        }
        let item = checkItem("Launch at Login", isOn: LoginItem.isEnabled, action: #selector(toggleLaunchAtLogin))
        if LoginItem.needsApproval {
            item.badge = NSMenuItemBadge(string: "Approve in Settings")
        }
        return item
    }

    @objc private func toggleMute() {
        mic.toggle()
    }

    @objc private func toggleHoldToTalk() {
        holdToTalk.toggle()
    }

    @objc private func toggleEmojiIcon() {
        useEmojiIcon.toggle()
        updateIcon()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            try LoginItem.setEnabled(!LoginItem.isEnabled)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Launch at Login"
            alert.informativeText = error.localizedDescription
            NSApp.activate()
            alert.runModal()
        }
    }

    /// The only exit that unmutes, because the menu item says so. Anything else that ends the
    /// app (kill, crash, logout, another process asking it to quit) leaves the mic muted.
    @objc private func quit() {
        mic.onChange = nil
        if mic.isMuted { mic.setMuted(false) }
        NSApp.terminate(nil)
    }
}
