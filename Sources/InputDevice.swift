import CoreAudio
import Foundation

func propertyAddress(
    _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
    element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
}

func audioObjectString(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
    var address = propertyAddress(selector)
    var value: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr, let value else { return nil }
    // These strings come from drivers, hardware and other apps; keep control characters out of menus and terminals.
    let scalars = (value.takeRetainedValue() as String).unicodeScalars
        .filter { !CharacterSet.controlCharacters.contains($0) }
        .prefix(80)
    return String(String.UnicodeScalarView(scalars))
}

/// A CoreAudio device with input channels: a mic, or something presenting itself as one.
///
/// Everything here goes through device *properties*. We never open an audio stream,
/// which is why the app needs no microphone permission and can't hear anything.
struct InputDevice {
    enum Status {
        /// A mute switch covers every channel and is on. The only state we vouch for.
        case muted
        case live
        /// No full mute switch, so we dropped the gain to its floor. On some hardware
        /// that is quiet rather than silent, so it never counts as muted.
        case bestEffort
        /// No software control at all.
        case unsupported
    }

    struct Enumeration {
        let devices: [InputDevice]
        /// False when CoreAudio wouldn't tell us about every device, so there may be mics we can't see.
        let complete: Bool
    }

    let id: AudioDeviceID
    let name: String
    let uid: String
    /// Virtual and aggregate devices have no microphone of their own; they relay audio from
    /// somewhere else (Teams' "share computer sound", or the physical mics we already mute).
    /// We don't touch them: some accept a mute and instantly revert it, and muting them
    /// can break the feature they exist for.
    let isRelay: Bool
    private let channels: Int

    private init(id: AudioDeviceID, channels: Int) {
        self.id = id
        self.channels = channels
        var transportAddress = propertyAddress(kAudioDevicePropertyTransportType)
        var transport: UInt32 = 0
        var transportSize = UInt32(MemoryLayout<UInt32>.size)
        let known = AudioObjectGetPropertyData(id, &transportAddress, 0, nil, &transportSize, &transport) == noErr
        // Unknown transport is treated as a real mic: the cautious side to err on.
        self.isRelay = known
            && (transport == kAudioDeviceTransportTypeVirtual || transport == kAudioDeviceTransportTypeAggregate)
        self.name = audioObjectString(id, kAudioObjectPropertyName) ?? "Unknown Device"
        self.uid = audioObjectString(id, kAudioDevicePropertyDeviceUID) ?? "device-\(id)"
    }

    static func enumerate() -> Enumeration {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = propertyAddress(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else {
            return Enumeration(devices: [], complete: false)
        }
        guard size > 0 else { return Enumeration(devices: [], complete: true) }

        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else {
            return Enumeration(devices: [], complete: false)
        }

        var devices: [InputDevice] = []
        var complete = true
        for id in ids where id != kAudioObjectUnknown {
            switch inputChannelCount(of: id) {
            case nil: complete = false // can't tell whether this one is a mic
            case 0?: continue
            case let channels?: devices.append(InputDevice(id: id, channels: channels))
            }
        }
        return Enumeration(devices: devices, complete: complete)
    }

    static func defaultInput() -> InputDevice? {
        var address = propertyAddress(kAudioHardwarePropertyDefaultInputDevice)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        guard status == noErr, let channels = inputChannelCount(of: id), channels > 0 else { return nil }
        return InputDevice(id: id, channels: channels)
    }

    var status: Status {
        let mute = controls(kAudioDevicePropertyMute)
        if mute.coversAllChannels {
            return mute.elements.allSatisfy(muteIsOn) ? .muted : .live
        }
        let volume = controls(kAudioDevicePropertyVolumeScalar)
        if mute.elements.isEmpty && volume.elements.isEmpty { return .unsupported }
        let floored = mute.elements.allSatisfy(muteIsOn) && volume.elements.allSatisfy { self.volume($0) == 0 }
        return floored ? .bestEffort : .live
    }

    /// Quiet as far as software can make it, verified or not.
    var isSilenced: Bool {
        let status = self.status
        return status == .muted || status == .bestEffort
    }

    var controlDescription: String {
        if isRelay { return "virtual, left alone" }
        if controls(kAudioDevicePropertyMute).coversAllChannels { return "mute switch" }
        return status == .unsupported ? "no software control" : "volume floor only"
    }

    /// Idempotent: only writes when the device isn't already in the requested state,
    /// so the watchdog can call this from a change listener without looping.
    func setMuted(_ muted: Bool) {
        let mute = controls(kAudioDevicePropertyMute)
        let target: UInt32 = muted ? 1 : 0
        for element in mute.elements where (read(kAudioDevicePropertyMute, element: element) as UInt32?) != target {
            write(kAudioDevicePropertyMute, element: element, value: target)
        }
        guard !mute.coversAllChannels else { return }

        // The mute switch doesn't cover everything: also floor the input volume, remembering the old level.
        for element in controls(kAudioDevicePropertyVolumeScalar).elements {
            let current = volume(element) ?? 0
            let key = "\(uid)#\(element)"
            if muted {
                guard current > 0 else { continue }
                // If something (hi, Zoom auto-gain) raised the volume while muted, keep the original level.
                SavedVolumes.rememberIfAbsent(current, for: key)
                write(kAudioDevicePropertyVolumeScalar, element: element, value: Float32(0))
            } else if let saved = SavedVolumes.take(key) {
                write(kAudioDevicePropertyVolumeScalar, element: element, value: saved)
            } else if current == 0 {
                write(kAudioDevicePropertyVolumeScalar, element: element, value: Config.fallbackVolume)
            }
        }
    }

    // MARK: - Property plumbing

    private struct Controls {
        let elements: [AudioObjectPropertyElement]
        let coversAllChannels: Bool
    }

    /// The main element controls every channel at once. Without it we need one control per channel,
    /// and a device that only offers some of them can't be fully silenced.
    private func controls(_ selector: AudioObjectPropertySelector) -> Controls {
        if isSettable(selector, element: kAudioObjectPropertyElementMain) {
            return Controls(elements: [kAudioObjectPropertyElementMain], coversAllChannels: true)
        }
        let perChannel = (1...UInt32(channels)).filter { isSettable(selector, element: $0) }
        return Controls(elements: perChannel, coversAllChannels: perChannel.count == channels)
    }

    private func muteIsOn(_ element: AudioObjectPropertyElement) -> Bool {
        (read(kAudioDevicePropertyMute, element: element) as UInt32?) == 1
    }

    private func volume(_ element: AudioObjectPropertyElement) -> Float32? {
        read(kAudioDevicePropertyVolumeScalar, element: element)
    }

    private func isSettable(_ selector: AudioObjectPropertySelector, element: AudioObjectPropertyElement) -> Bool {
        var address = propertyAddress(selector, scope: kAudioObjectPropertyScopeInput, element: element)
        guard AudioObjectHasProperty(id, &address) else { return false }
        var settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(id, &address, &settable) == noErr && settable.boolValue
    }

    // Only ever used with UInt32 and Float32. The explicit pointers keep this building on
    // Swift 5 toolchains, which don't have the BitwiseCopyable constraint newer compilers want.
    private func read<T: ExpressibleByIntegerLiteral>(
        _ selector: AudioObjectPropertySelector,
        element: AudioObjectPropertyElement
    ) -> T? {
        var address = propertyAddress(selector, scope: kAudioObjectPropertyScopeInput, element: element)
        var value: T = 0
        var size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(id, &address, 0, nil, &size, $0)
        }
        return status == noErr ? value : nil
    }

    @discardableResult
    private func write<T>(
        _ selector: AudioObjectPropertySelector,
        element: AudioObjectPropertyElement,
        value: T
    ) -> Bool {
        var address = propertyAddress(selector, scope: kAudioObjectPropertyScopeInput, element: element)
        let size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafePointer(to: value) {
            AudioObjectSetPropertyData(id, &address, 0, nil, size, $0)
        }
        return status == noErr
    }

    /// nil means the query failed, which is different from "has no input channels".
    private static func inputChannelCount(of id: AudioDeviceID) -> Int? {
        var address = propertyAddress(kAudioDevicePropertyStreamConfiguration, scope: kAudioObjectPropertyScopeInput)
        guard AudioObjectHasProperty(id, &address) else { return 0 }
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr else { return nil }

        let byteCount = max(Int(size), MemoryLayout<AudioBufferList>.size)
        let raw = UnsafeMutableRawPointer.allocate(
            byteCount: byteCount,
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { raw.deallocate() }
        raw.initializeMemory(as: UInt8.self, repeating: 0, count: byteCount)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, raw) == noErr else { return nil }

        let buffers = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        // Output-only devices have no input buffers. (sizeInBytes traps on a count of zero.)
        guard buffers.count > 0 else { return 0 }
        // Don't trust the buffer count further than the memory we actually own.
        guard AudioBufferList.sizeInBytes(maximumBuffers: buffers.count) <= byteCount else { return nil }
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

}

/// Input volumes we zeroed, persisted so a crash while muted can't lose the original level.
enum SavedVolumes {
    private static let defaultsKey = "savedInputVolumes"

    private static var stored: [String: Double] {
        get { UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: Double] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: defaultsKey) }
    }

    static func rememberIfAbsent(_ volume: Float32, for key: String) {
        guard stored[key] == nil else { return }
        stored[key] = Double(volume)
    }

    static func take(_ key: String) -> Float32? {
        // The plist is editable by anything running as the user, so don't pass it to the hardware unchecked.
        guard let volume = stored.removeValue(forKey: key), volume.isFinite else { return nil }
        return Float32(min(max(volume, 0), 1))
    }
}
