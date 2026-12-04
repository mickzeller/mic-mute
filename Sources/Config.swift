import AppKit
import Carbon.HIToolbox

enum Config {
    // Global hotkey: ⌃⌥M. These five describe the same combo to different APIs, so change them together.
    static let hotKeyCode = UInt32(kVK_ANSI_M)
    static let hotKeyModifiers = UInt32(controlKey | optionKey)
    static let hotKeyLabel = "⌃⌥M"
    static let menuKey = "m"
    static let menuModifiers: NSEvent.ModifierFlags = [.control, .option]

    /// Holding the hotkey at least this long while muted makes it push-to-talk: the mic re-mutes on release.
    static let holdToTalkThreshold: TimeInterval = 0.4

    /// Input volume to restore on unmute when a volume-only device has no saved level.
    static let fallbackVolume: Float32 = 0.75
}
