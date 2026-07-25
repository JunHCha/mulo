import Foundation
import AudioToolbox

/// A physical (or virtual) output device usable as a routing destination.
public struct OutputDevice: Identifiable, Hashable, Sendable {
    public let id: AudioDeviceID
    public let uid: String
    public let name: String
    public let outputChannels: Int
    public let transportType: UInt32

    public var isUSB: Bool { transportType == kAudioDeviceTransportTypeUSB }
    public var isBuiltIn: Bool { transportType == kAudioDeviceTransportTypeBuiltIn }

    /// Available stereo pairs, e.g. 4 channels → [0: "1-2", 1: "3-4"].
    public var stereoPairCount: Int { outputChannels / 2 }

    public static func pairLabel(_ index: Int) -> String {
        "\(index * 2 + 1)-\(index * 2 + 2)"
    }
}

/// Enumerates output-capable devices and notifies on hardware changes.
public final class AudioDeviceMonitor {
    public private(set) var outputDevices: [OutputDevice] = []
    public var onChange: (() -> Void)?

    private var listener: AudioPropertyListener?

    public init() {
        refresh()
        listener = AudioPropertyListener(
            objectID: .system,
            selector: kAudioHardwarePropertyDevices
        ) { [weak self] in
            self?.refresh()
            self?.onChange?()
        }
    }

    public func refresh() {
        let deviceIDs = (try? AudioObjectID.readDeviceList()) ?? []
        outputDevices = deviceIDs.compactMap { id in
            let channels = id.readChannelCount(scope: kAudioObjectPropertyScopeOutput)
            guard channels > 0, let uid = try? id.readDeviceUID() else { return nil }
            return OutputDevice(
                id: id,
                uid: uid,
                name: id.readObjectName(),
                outputChannels: channels,
                transportType: id.readTransportType()
            )
        }
    }

    public func device(uid: String) -> OutputDevice? {
        outputDevices.first { $0.uid == uid }
    }

    /// Reasonable default destination: multichannel USB interface first,
    /// then any USB device, then any non-built-in device.
    public func suggestedDevice() -> OutputDevice? {
        outputDevices.first { $0.isUSB && $0.outputChannels > 2 }
            ?? outputDevices.first { $0.isUSB }
            ?? outputDevices.first { !$0.isBuiltIn }
    }
}
