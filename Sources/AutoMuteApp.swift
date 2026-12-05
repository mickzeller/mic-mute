import AppKit

/// An app the mic should be muted for. Launching it mutes, and so does it starting to record.
struct AutoMuteApp: Codable, Equatable {
    static let limit = 20

    let bundleID: String
    let name: String

    /// Apps with calls in them, offered in the menu when they're installed.
    static let suggestions = [
        AutoMuteApp(bundleID: "us.zoom.xos", name: "Zoom"),
        AutoMuteApp(bundleID: "com.microsoft.teams2", name: "Microsoft Teams"),
        AutoMuteApp(bundleID: "com.microsoft.teams", name: "Microsoft Teams (classic)"),
        AutoMuteApp(bundleID: "Cisco-Systems.Spark", name: "Webex"),
        AutoMuteApp(bundleID: "com.tinyspeck.slackmacgap", name: "Slack"),
        AutoMuteApp(bundleID: "com.hnc.Discord", name: "Discord"),
        AutoMuteApp(bundleID: "com.apple.FaceTime", name: "FaceTime"),
    ]

    var installedURL: URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
    }

    var menuIcon: NSImage? {
        guard let url = installedURL else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 16, height: 16)
        return icon
    }

    /// Guards values read back from preferences, which anything running as the user could have edited.
    /// The worst a forged rule can do is mute, but it still ends up in a menu.
    var isValid: Bool {
        let idIsPlain = bundleID.unicodeScalars.allSatisfy {
            $0.isASCII && (CharacterSet.alphanumerics.contains($0) || ".-_".unicodeScalars.contains($0))
        }
        let nameIsPlain = !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        return idIsPlain && nameIsPlain
            && (1...155).contains(bundleID.count)
            && (1...60).contains(name.count)
    }

    func isApp(_ otherBundleID: String) -> Bool {
        bundleID.caseInsensitiveCompare(otherBundleID) == .orderedSame
    }

    /// Some apps record from a helper process (Chrome, Teams) whose bundle ID extends the app's.
    func owns(process processBundleID: String) -> Bool {
        isApp(processBundleID) || processBundleID.lowercased().hasPrefix(bundleID.lowercased() + ".")
    }
}

extension AutoMuteApp {
    /// The app at a path the user picked. Nil if it isn't an app we can identify.
    init?(appURL: URL) {
        guard let bundleID = Bundle(url: appURL)?.bundleIdentifier else { return nil }
        var name = FileManager.default.displayName(atPath: appURL.path)
        if name.hasSuffix(".app") { name.removeLast(4) }
        let scalars = name.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }.prefix(60)
        self.init(bundleID: bundleID, name: String(String.UnicodeScalarView(scalars)))
        guard isValid else { return nil }
    }
}
