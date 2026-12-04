import Foundation
import ServiceManagement

/// "Launch at Login" through the system's own login item service, so it's listed (and can be
/// switched off) under System Settings > General > Login Items. No LaunchAgent files of our own.
enum LoginItem {
    /// Registering from the build folder would point the login item at a path the next build deletes.
    static var isInstalled: Bool {
        Bundle.main.bundlePath.hasPrefix("/Applications/")
    }

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static var needsApproval: Bool {
        SMAppService.mainApp.status == .requiresApproval
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
