import CoreAudio
import Foundation

/// Owns the "should the mic be muted" decision and keeps every real microphone in line with it.
final class MicController {
    /// How often we re-verify while muted, in case a change notification never arrives.
    private static let recheckInterval: TimeInterval = 1
    /// Some devices accept a mute and immediately revert it, announcing the change each time.
    /// Without a cap we'd chase our own notifications in a tight loop.
    private static let maxRemutesPerInterval = 5

    private(set) var isMuted: Bool
    /// Every input device, including virtual ones we only display.
    private(set) var devices: [InputDevice] = []
    /// Real mics we can't vouch for while muted: no full mute switch, or the mute didn't take.
    private(set) var uncovered: [InputDevice] = []
    /// False when CoreAudio wouldn't hand over the full device list.
    private(set) var sawAllDevices = true

    /// Muted, and every real mic was read back as muted. The only thing the red icon may claim.
    var isVerifiedMuted: Bool { isMuted && uncovered.isEmpty && sawAllDevices }

    var onChange: (() -> Void)?

    /// Device ID to UID. IDs can be reused, so the UID tells us when an ID now means a different device.
    private var watched: [AudioDeviceID: String] = [:]
    private var remutesThisInterval: [AudioDeviceID: Int] = [:]
    private var recheckTimer: Timer?
    private lazy var changeListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.somethingChanged()
    }
    private lazy var restartListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.audioServiceRestarted()
    }

    init() {
        isMuted = MicController.defaultMicIsSilenced()

        var restarted = propertyAddress(kAudioHardwarePropertyServiceRestarted)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &restarted, .main, restartListener)
        watchSystem()
        refresh()
    }

    func toggle() {
        setMuted(!isMuted)
    }

    func setMuted(_ muted: Bool) {
        isMuted = muted
        remutesThisInterval.removeAll()
        if !muted {
            InputDevice.enumerate().devices.filter { !$0.isRelay }.forEach { $0.setMuted(false) }
        }
        refresh()
    }

    /// Fires when any real mic's mute/volume changes, or devices come and go.
    private func somethingChanged() {
        if !isMuted, MicController.defaultMicIsSilenced() {
            // Muted from somewhere else: adopt it so the indicator never claims "live" on a dead mic.
            isMuted = true
        }
        refresh()
    }

    /// Per AudioHardware.h, listeners don't survive a coreaudiod restart, so set them all up again.
    private func audioServiceRestarted() {
        watched.removeAll()
        watchSystem()
        refresh()
    }

    /// Re-enumerate, re-assert the mute if we're muted, and read everything back.
    private func refresh() {
        let enumeration = InputDevice.enumerate()
        devices = enumeration.devices
        sawAllDevices = enumeration.complete

        let mics = devices.filter { !$0.isRelay }
        watch(mics)
        if isMuted {
            // Covers newly connected mics and anything that got unmuted behind our back.
            for mic in mics where !mic.isSilenced {
                let used = remutesThisInterval[mic.id, default: 0]
                guard used < MicController.maxRemutesPerInterval else { continue }
                remutesThisInterval[mic.id] = used + 1
                mic.setMuted(true)
            }
        }
        uncovered = isMuted ? mics.filter { $0.status != .muted } : []
        updateRecheckTimer()
        onChange?()
    }

    /// Notifications are the fast path, but a missed one would mean a live mic under a "muted" icon.
    /// While muted, poll as a backstop so that can't last longer than one interval.
    private func updateRecheckTimer() {
        if isMuted, recheckTimer == nil {
            let timer = Timer(timeInterval: MicController.recheckInterval, repeats: true) { [weak self] _ in
                self?.remutesThisInterval.removeAll()
                self?.refresh()
            }
            timer.tolerance = 0.2
            RunLoop.main.add(timer, forMode: .common)
            recheckTimer = timer
        } else if !isMuted {
            recheckTimer?.invalidate()
            recheckTimer = nil
        }
    }

    private static func defaultMicIsSilenced() -> Bool {
        guard let device = InputDevice.defaultInput() else { return false }
        guard device.isRelay else { return device.isSilenced }
        // A virtual default (Krisp, Teams Audio) has no mute of its own to read, so go by the real mics behind it.
        let mics = InputDevice.enumerate().devices.filter { !$0.isRelay }
        return !mics.isEmpty && mics.allSatisfy(\.isSilenced)
    }

    // MARK: - Listeners

    private func watchSystem() {
        let system = AudioObjectID(kAudioObjectSystemObject)
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice] {
            var address = propertyAddress(selector)
            AudioObjectAddPropertyListenerBlock(system, &address, .main, changeListener)
        }
    }

    /// Listeners are never removed: they die with their device, and a duplicate only causes a
    /// redundant (idempotent) refresh. A failed registration is retried on the next refresh.
    private func watch(_ mics: [InputDevice]) {
        watched = watched.filter { id, uid in mics.contains { $0.id == id && $0.uid == uid } }
        for mic in mics where watched[mic.id] == nil {
            if addListeners(to: mic.id) { watched[mic.id] = mic.uid }
        }
    }

    private func addListeners(to id: AudioDeviceID) -> Bool {
        var allAdded = true
        for selector in [kAudioDevicePropertyMute, kAudioDevicePropertyVolumeScalar] {
            var address = propertyAddress(
                selector,
                scope: kAudioObjectPropertyScopeInput,
                element: kAudioObjectPropertyElementWildcard
            )
            if AudioObjectAddPropertyListenerBlock(id, &address, .main, changeListener) != noErr {
                allAdded = false
            }
        }
        return allAdded
    }
}
