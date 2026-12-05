import AppKit
import CoreAudio

/// A process CoreAudio is serving. This is its bookkeeping about who has streams open
/// (the same information behind the orange dot in the menu bar), never the audio in them.
struct AudioProcess {
    let id: AudioObjectID

    static func all() -> [AudioProcess] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = propertyAddress(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.filter { $0 != kAudioObjectUnknown }.map(AudioProcess.init)
    }

    /// Has an input stream open and running.
    var isRecording: Bool {
        var address = propertyAddress(kAudioProcessPropertyIsRunningInput)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr && value != 0
    }

    /// Nil for command-line tools, which have no bundle.
    var bundleID: String? {
        guard let bundleID = audioObjectString(id, kAudioProcessPropertyBundleID), !bundleID.isEmpty else { return nil }
        return bundleID
    }
}

/// Reports the two moments an app is about to want the microphone: it launches, or it starts recording.
final class AppActivityWatcher {
    /// Called with the bundle ID of an app that just launched.
    var onLaunch: ((String) -> Void)?
    /// Called with the bundle ID of a process that just started recording. May be an app's helper.
    var onRecordingStart: ((String) -> Void)?

    private var recording: Set<String> = []
    /// When each bundle ID last stopped recording, by system uptime.
    private var stoppedAt: [String: TimeInterval] = [:]
    private var watchedProcesses: Set<AudioObjectID> = []
    private var watchedMics: Set<AudioDeviceID> = []
    private var launchObserver: NSObjectProtocol?
    private lazy var changeListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.rescan()
    }
    private lazy var restartListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.audioServiceRestarted()
    }

    init() {
        launchObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if let bundleID = app?.bundleIdentifier { self?.onLaunch?(bundleID) }
        }

        var restarted = propertyAddress(kAudioHardwarePropertyServiceRestarted)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &restarted, .main, restartListener)
        watchSystem()
        // Whoever is already recording when we start isn't "starting".
        recording = scan()
    }

    private func rescan() {
        let now = scan()
        let uptime = ProcessInfo.processInfo.systemUptime
        stoppedAt = stoppedAt.filter { uptime - $0.value < Config.recordingRestartGrace }
        for bundleID in recording.subtracting(now) { stoppedAt[bundleID] = uptime }

        let started = now.subtracting(recording)
        recording = now
        // An app reopening its stream moments after closing it (switching to AirPods mid-call)
        // hasn't started anything new.
        for bundleID in started where stoppedAt.removeValue(forKey: bundleID) == nil {
            onRecordingStart?(bundleID)
        }
    }

    /// Reads who is recording, and makes sure we hear about the next change.
    private func scan() -> Set<String> {
        let processes = AudioProcess.all()
        watch(processes)
        watchMics()
        return Set(processes.filter(\.isRecording).compactMap(\.bundleID))
    }

    /// Per AudioHardware.h, listeners don't survive a coreaudiod restart, so set them all up again.
    private func audioServiceRestarted() {
        watchedProcesses.removeAll()
        watchedMics.removeAll()
        watchSystem()
        rescan()
    }

    // MARK: - Listeners
    // As in MicController, these are never removed: they die with the object they're on.

    private func watchSystem() {
        let system = AudioObjectID(kAudioObjectSystemObject)
        for selector in [kAudioHardwarePropertyProcessObjectList, kAudioHardwarePropertyDevices] {
            var address = propertyAddress(selector)
            AudioObjectAddPropertyListenerBlock(system, &address, .main, changeListener)
        }
    }

    /// CoreAudio announces when a process starts or stops audio and when its devices change, but
    /// (tested on macOS 27) never its is-recording flag. So listen for any change and re-read the flag.
    private func watch(_ processes: [AudioProcess]) {
        let current = Set(processes.map(\.id))
        watchedProcesses.formIntersection(current)
        for id in current.subtracting(watchedProcesses) {
            var address = propertyAddress(
                kAudioObjectPropertySelectorWildcard,
                scope: kAudioObjectPropertyScopeWildcard,
                element: kAudioObjectPropertyElementWildcard
            )
            if AudioObjectAddPropertyListenerBlock(id, &address, .main, changeListener) == noErr {
                watchedProcesses.insert(id)
            }
        }
    }

    /// A second signal for the same event: a mic going from idle to in use.
    private func watchMics() {
        let current = Set(InputDevice.enumerate().devices.map(\.id))
        watchedMics.formIntersection(current)
        for id in current.subtracting(watchedMics) {
            var address = propertyAddress(kAudioDevicePropertyDeviceIsRunningSomewhere)
            if AudioObjectAddPropertyListenerBlock(id, &address, .main, changeListener) == noErr {
                watchedMics.insert(id)
            }
        }
    }
}
