import AppKit
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let mic = MicController()
    private let activity = AppActivityWatcher()
    private let hud = HUD()
    private let recorder = HotKeyRecorder()
    private var statusItem: NSStatusItem!
    private var hotKey: HotKey?
    private var shownState: MicState?

    private var state: MicState {
        guard mic.isMuted else { return .live }
        return mic.isVerifiedMuted ? .muted : .mutedWithGaps
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Preferences.registerDefaults()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        registerHotKey(Preferences.hotKey)

        if Preferences.startMuted, !mic.isMuted {
            mic.setMuted(true)
        }
        mic.onChange = { [weak self] in self?.showCurrentState() }
        showCurrentState()

        // A launch is matched to the app itself; recording may come from one of its helpers.
        activity.onLaunch = { [weak self] bundleID in
            self?.autoMute { $0.isApp(bundleID) }
        }
        activity.onRecordingStart = { [weak self] bundleID in
            self?.autoMute { $0.owns(process: bundleID) }
        }
    }

    /// A rule can only ever mute. Nothing an app does can turn the mic on.
    private func autoMute(ifAnyRule matches: (AutoMuteApp) -> Bool) {
        guard !mic.isMuted, Preferences.autoMuteApps.contains(where: matches) else { return }
        mic.setMuted(true)
    }

    /// The icon, HUD and sound are all driven by the same verified state, so they can't disagree.
    private func showCurrentState() {
        let state = self.state
        guard state != shownState else { return }
        let isLaunch = shownState == nil
        shownState = state
        updateIcon()
        guard !isLaunch else { return }
        hud.show(state)
        if Preferences.playSounds { playSound(for: state) }
    }

    private func updateIcon() {
        guard let button = statusItem.button else { return }
        if Preferences.useEmojiIcon {
            button.image = nil
            button.title = StatusIcon.emoji(for: state)
        } else {
            button.title = ""
            button.image = StatusIcon.image(for: state)
        }
        button.toolTip = StatusIcon.description(for: state)
        button.setAccessibilityLabel(StatusIcon.description(for: state))
    }

    private func playSound(for state: MicState) {
        guard let sound = NSSound(named: Config.soundName(for: state)) else { return }
        sound.stop() // named sounds are shared, and play() does nothing if one is mid-flight
        sound.volume = Config.soundVolume
        sound.play()
    }

    // MARK: - Hotkey: tap to toggle, hold to talk

    /// Uptime at which the hotkey went down; nil while it's up.
    private var hotKeyDownSince: TimeInterval?
    private var pressUnmuted = false
    private var releaseMonitor: Timer?

    @discardableResult
    private func registerHotKey(_ combo: HotKeyCombo) -> Bool {
        endHold()
        hotKey = nil // release the old registration before asking for the new one
        hotKey = HotKey(
            keyCode: combo.keyCode,
            modifiers: combo.carbonModifiers,
            onPress: { [weak self] in self?.hotKeyPressed() },
            onRelease: { [weak self] in self?.hotKeyReleased() }
        )
        return hotKey != nil
    }

    private func hotKeyPressed() {
        guard hotKeyDownSince == nil else { return } // key repeat while held
        hotKeyDownSince = ProcessInfo.processInfo.systemUptime
        pressUnmuted = mic.isMuted
        mic.toggle()

        // Second opinion on the release. If the modifiers come up before the key, or the release
        // event never arrives, this still ends the hold, so push-to-talk can't get stuck on.
        // (A hotkey with no modifiers, like a bare F-key, relies on the release event alone.)
        let modifiers = Preferences.hotKey.modifiers
        let monitor = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            if !NSEvent.modifierFlags.contains(modifiers) { self?.hotKeyReleased() }
        }
        RunLoop.main.add(monitor, forMode: .common)
        releaseMonitor = monitor
    }

    private func hotKeyReleased() {
        guard let downSince = hotKeyDownSince else { return }
        endHold()

        // A long hold only ever re-mutes. A slow press can err toward muted, never toward live.
        let held = ProcessInfo.processInfo.systemUptime - downSince
        if Preferences.holdToTalk, pressUnmuted, held >= Config.holdToTalkThreshold, !mic.isMuted {
            mic.setMuted(true)
        }
    }

    private func endHold() {
        hotKeyDownSince = nil
        releaseMonitor?.invalidate()
        releaseMonitor = nil
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let combo = Preferences.hotKey

        let toggle = NSMenuItem(
            title: mic.isMuted ? "Unmute Microphone" : "Mute Microphone",
            action: #selector(toggleMute),
            keyEquivalent: combo.keyEquivalent
        )
        toggle.keyEquivalentModifierMask = combo.modifiers
        toggle.target = self
        menu.addItem(toggle)

        if hotKey == nil {
            menu.addItem(infoItem("Hotkey \(combo.label) isn't active"))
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
        let settings = NSMenuItem(title: "Settings", action: nil, keyEquivalent: "")
        settings.submenu = settingsMenu(combo: combo)
        menu.addItem(settings)

        menu.addItem(.separator())
        // No ⌘Q on purpose: it would fire whenever this menu is open, and this app is meant to stay running.
        let quit = NSMenuItem(
            title: mic.isMuted ? "Quit and Unmute" : "Quit MicMute",
            action: #selector(quit),
            keyEquivalent: ""
        )
        quit.target = self
        menu.addItem(quit)
    }

    private func settingsMenu(combo: HotKeyCombo) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(checkItem(
            "Hold \(combo.label) to Talk",
            isOn: Preferences.holdToTalk,
            action: #selector(toggleHoldToTalk)
        ))
        let change = NSMenuItem(title: "Change Hotkey…", action: #selector(changeHotKey), keyEquivalent: "")
        change.target = self
        menu.addItem(change)

        menu.addItem(.separator())
        menu.addItem(checkItem("Start Muted", isOn: Preferences.startMuted, action: #selector(toggleStartMuted)))
        menu.addItem(autoMuteItem())
        menu.addItem(launchAtLoginItem())

        menu.addItem(.separator())
        menu.addItem(checkItem("Sound Effects", isOn: Preferences.playSounds, action: #selector(toggleSounds)))
        menu.addItem(checkItem("Emoji Icon", isOn: Preferences.useEmojiIcon, action: #selector(toggleEmojiIcon)))
        return menu
    }

    private func autoMuteItem() -> NSMenuItem {
        let rules = Preferences.autoMuteApps
        let suggestions = AutoMuteApp.suggestions.filter { suggestion in
            suggestion.installedURL != nil && !rules.contains { $0.isApp(suggestion.bundleID) }
        }

        let menu = NSMenu()
        menu.addItem(.sectionHeader(title: "Mute when these open or start recording"))
        for app in rules { menu.addItem(autoMuteRow(app, isOn: true)) }
        for app in suggestions { menu.addItem(autoMuteRow(app, isOn: false)) }
        if rules.isEmpty && suggestions.isEmpty {
            menu.addItem(infoItem("None yet"))
        }
        menu.addItem(.separator())
        let choose = NSMenuItem(title: "Choose App…", action: #selector(chooseAutoMuteApp), keyEquivalent: "")
        choose.target = self
        menu.addItem(choose)

        let item = NSMenuItem(title: "Auto-Mute", action: nil, keyEquivalent: "")
        item.submenu = menu
        if !rules.isEmpty { item.badge = NSMenuItemBadge(count: rules.count) }
        return item
    }

    private func autoMuteRow(_ app: AutoMuteApp, isOn: Bool) -> NSMenuItem {
        let item = checkItem(app.name, isOn: isOn, action: #selector(toggleAutoMuteApp(_:)))
        item.representedObject = app
        item.image = app.menuIcon
        return item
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

    // MARK: - Actions

    @objc private func toggleMute() {
        mic.toggle()
    }

    @objc private func toggleHoldToTalk() {
        Preferences.holdToTalk.toggle()
    }

    @objc private func toggleStartMuted() {
        Preferences.startMuted.toggle()
    }

    /// Unticking a rule removes it. A suggested app stays in the list unticked; a chosen one disappears.
    @objc private func toggleAutoMuteApp(_ sender: NSMenuItem) {
        guard let app = sender.representedObject as? AutoMuteApp else { return }
        var rules = Preferences.autoMuteApps
        if let index = rules.firstIndex(where: { $0.isApp(app.bundleID) }) {
            rules.remove(at: index)
        } else {
            rules.append(app)
        }
        Preferences.autoMuteApps = rules
    }

    @objc private func chooseAutoMuteApp() {
        let panel = NSOpenPanel()
        panel.message = "Choose an app. The mic will be muted whenever it opens or starts recording."
        panel.prompt = "Add"
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        NSApp.activate()
        panel.begin { response in
            guard response == .OK, let url = panel.url, let app = AutoMuteApp(appURL: url) else { return }
            var rules = Preferences.autoMuteApps
            guard !rules.contains(where: { $0.isApp(app.bundleID) }) else { return }
            rules.append(app)
            Preferences.autoMuteApps = rules
        }
    }

    @objc private func toggleSounds() {
        Preferences.playSounds.toggle()
    }

    @objc private func toggleEmojiIcon() {
        Preferences.useEmojiIcon.toggle()
        updateIcon()
    }

    @objc private func changeHotKey() {
        // Suspend the hotkey while recording, or pressing the current combo would toggle the mic.
        endHold()
        hotKey = nil
        recorder.begin(
            current: Preferences.hotKey,
            accept: { [weak self] combo in
                guard let self, self.registerHotKey(combo) else { return false }
                Preferences.hotKey = combo
                return true
            },
            onClose: { [weak self] in
                // Cancelled, or the last attempt failed: put the saved hotkey back.
                guard let self, self.hotKey == nil else { return }
                self.registerHotKey(Preferences.hotKey)
            }
        )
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
