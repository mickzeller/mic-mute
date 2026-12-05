import AppKit

// `MicMute --status` prints what CoreAudio reports for each input device, and which apps
// are recording, then exits. Read-only: handy for checking how a new mic or app will be handled.
if CommandLine.arguments.contains("--status") {
    let defaultID = InputDevice.defaultInput()?.id
    let enumeration = InputDevice.enumerate()
    if enumeration.devices.isEmpty { print("No input devices found.") }
    for device in enumeration.devices {
        let state: String
        switch device.status {
        case _ where device.isRelay: state = "not a mic"
        case .muted: state = "muted"
        case .live: state = "live"
        case .bestEffort: state = "volume floored, may still be live"
        case .unsupported: state = "can't mute"
        }
        let marker = device.id == defaultID ? "*" : " "
        print("\(marker) \(device.name)  [\(state); \(device.controlDescription)]")
    }
    if !enumeration.complete { print("Warning: CoreAudio didn't return the full device list.") }

    // The names an auto-mute rule has to match. Command-line tools have no bundle ID.
    let recording = Set(AudioProcess.all().filter(\.isRecording).map { $0.bundleID ?? "(a command-line tool)" })
    print(recording.isEmpty ? "Nothing is recording." : "Recording now: \(recording.sorted().joined(separator: ", "))")
    exit(0)
}

// A second copy would fight the first over the hotkey.
if let bundleID = Bundle.main.bundleIdentifier,
   NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).count > 1 {
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
