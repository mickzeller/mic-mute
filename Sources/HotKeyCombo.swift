import AppKit
import Carbon.HIToolbox

/// A key plus modifiers, in the forms the different APIs want it.
struct HotKeyCombo: Codable, Equatable {
    /// Virtual key code, as both Carbon and NSEvent report it.
    let keyCode: UInt32
    /// NSEvent.ModifierFlags raw bits. Only ⌘⌥⌃⇧ are ever used.
    let modifierBits: UInt
    /// What NSMenuItem needs to draw the shortcut.
    let keyEquivalent: String
    /// The key's display name, like "M" or "F5".
    let keyName: String

    static let standard = HotKeyCombo(
        keyCode: UInt32(kVK_ANSI_M),
        modifierBits: NSEvent.ModifierFlags([.control, .option]).rawValue,
        keyEquivalent: "m",
        keyName: "M"
    )

    private static let usableModifiers: NSEvent.ModifierFlags = [.command, .option, .control, .shift]

    var modifiers: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags(rawValue: modifierBits).intersection(HotKeyCombo.usableModifiers)
    }

    var carbonModifiers: UInt32 {
        var result = 0
        if modifiers.contains(.command) { result |= cmdKey }
        if modifiers.contains(.option) { result |= optionKey }
        if modifiers.contains(.control) { result |= controlKey }
        if modifiers.contains(.shift) { result |= shiftKey }
        return UInt32(result)
    }

    /// Modifiers in the order macOS menus draw them.
    var label: String {
        var symbols = ""
        if modifiers.contains(.control) { symbols += "⌃" }
        if modifiers.contains(.option) { symbols += "⌥" }
        if modifiers.contains(.shift) { symbols += "⇧" }
        if modifiers.contains(.command) { symbols += "⌘" }
        return symbols + keyName
    }

    /// A hotkey is swallowed system-wide, so a bare letter would make that letter untypeable.
    /// Require a real modifier unless it's a function key. Also guards values read back from
    /// preferences, which anything running as the user could have edited.
    var isValid: Bool {
        guard keyCode <= 0x7F, !keyName.isEmpty, keyName.count <= 12, keyEquivalent.count <= 1 else { return false }
        if HotKeyCombo.functionKeyNames[Int(keyCode)] != nil { return true }
        return !modifiers.isDisjoint(with: [.command, .option, .control])
    }

    /// Stricter than `isValid`, for combos being newly recorded. ⌘ and ⌘⇧ shortcuts belong to
    /// apps (⌘Q, ⌘W, ⌘C), and a global hotkey would take that shortcut away from every one of them.
    var isSafeToRecord: Bool {
        guard isValid else { return false }
        if HotKeyCombo.functionKeyNames[Int(keyCode)] != nil { return true }
        return !modifiers.isDisjoint(with: [.control, .option])
    }

    private static let functionKeyNames: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17",
        kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]

    private static let otherKeyNames: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
    ]
}

extension HotKeyCombo {
    /// The combo a key-down event represents. May not be valid; check `isValid`.
    init(event: NSEvent) {
        let code = Int(event.keyCode)
        let characters = event.charactersIgnoringModifiers ?? ""
        let typed = characters.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let name = HotKeyCombo.functionKeyNames[code]
            ?? HotKeyCombo.otherKeyNames[code]
            ?? (typed.isEmpty ? "Key \(code)" : typed)

        self.init(
            keyCode: UInt32(code),
            modifierBits: event.modifierFlags.intersection(HotKeyCombo.usableModifiers).rawValue,
            keyEquivalent: characters.lowercased(),
            keyName: name
        )
    }
}
