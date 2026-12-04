import AppKit
import Carbon.HIToolbox

enum Config {
    // Global hotkey: ⌃⌥M. The menu* values only control how it's drawn in the menu, so change all four together.
    static let hotKeyCode = UInt32(kVK_ANSI_M)
    static let hotKeyModifiers = UInt32(controlKey | optionKey)
    static let menuKey = "m"
    static let menuModifiers: NSEvent.ModifierFlags = [.control, .option]

    /// Input volume to restore on unmute when a volume-only device has no saved level.
    static let fallbackVolume: Float32 = 0.75
}
