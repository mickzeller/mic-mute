import Foundation

/// User settings. They live in the app's preferences file, which anything running as the
/// user can edit, so nothing read from here is trusted without a check.
enum Preferences {
    private enum Key {
        static let useEmojiIcon = "useEmojiIcon"
        static let holdToTalk = "holdToTalk"
        static let playSounds = "playSounds"
        static let startMuted = "startMuted"
        static let hotKey = "hotKey"
    }

    private static let store = UserDefaults.standard

    static func registerDefaults() {
        store.register(defaults: [Key.holdToTalk: true, Key.playSounds: true])
    }

    static var useEmojiIcon: Bool {
        get { store.bool(forKey: Key.useEmojiIcon) }
        set { store.set(newValue, forKey: Key.useEmojiIcon) }
    }

    static var holdToTalk: Bool {
        get { store.bool(forKey: Key.holdToTalk) }
        set { store.set(newValue, forKey: Key.holdToTalk) }
    }

    static var playSounds: Bool {
        get { store.bool(forKey: Key.playSounds) }
        set { store.set(newValue, forKey: Key.playSounds) }
    }

    static var startMuted: Bool {
        get { store.bool(forKey: Key.startMuted) }
        set { store.set(newValue, forKey: Key.startMuted) }
    }

    static var hotKey: HotKeyCombo {
        get {
            guard let data = store.data(forKey: Key.hotKey),
                  let combo = try? JSONDecoder().decode(HotKeyCombo.self, from: data),
                  combo.isValid else { return .standard }
            return combo
        }
        set { store.set(try? JSONEncoder().encode(newValue), forKey: Key.hotKey) }
    }
}
