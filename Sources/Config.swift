import AppKit

/// Constants worth tweaking. The hotkey itself is a setting now; see Preferences and HotKeyCombo.
enum Config {
    /// Holding the hotkey at least this long while muted makes it push-to-talk: the mic re-mutes on release.
    static let holdToTalkThreshold: TimeInterval = 0.4

    /// Auto-mute ignores an app that starts recording again this soon after stopping. Apps reopen
    /// their stream when the mic changes mid-call, and that shouldn't re-mute you mid-sentence.
    static let recordingRestartGrace: TimeInterval = 3

    /// Input volume to restore on unmute when a volume-only device has no saved level.
    static let fallbackVolume: Float32 = 0.75

    /// Names from /System/Library/Sounds, played on each state change.
    static func soundName(for state: MicState) -> String {
        switch state {
        case .live: return "Pop"
        case .muted: return "Tink"
        case .mutedWithGaps: return "Basso"
        }
    }

    static let soundVolume: Float = 0.4
}
