// Core Audio property access helpers.
//
// Portions adapted from AudioCap (https://github.com/insidegui/AudioCap)
// Copyright (c) 2024 Guilherme Rambo — BSD 2-Clause License.
// See ThirdPartyLicenses.md at the repository root.

import Foundation
import AudioToolbox

extension String: @retroactive LocalizedError {
    public var errorDescription: String? { self }
}

public extension AudioObjectID {
    /// Convenience for `kAudioObjectSystemObject`.
    static let system = AudioObjectID(kAudioObjectSystemObject)
    /// Convenience for `kAudioObjectUnknown`.
    static let unknown = kAudioObjectUnknown

    var isUnknown: Bool { self == .unknown }
    var isValid: Bool { !isUnknown }
}

// MARK: - Concrete property helpers

public extension AudioObjectID {
    /// Reads `kAudioHardwarePropertyProcessObjectList` from the system object.
    static func readProcessList() throws -> [AudioObjectID] {
        try AudioObjectID.system.readArray(
            kAudioHardwarePropertyProcessObjectList,
            defaultElement: AudioObjectID.unknown
        )
    }

    /// Reads `kAudioHardwarePropertyDevices` from the system object.
    static func readDeviceList() throws -> [AudioObjectID] {
        try AudioObjectID.system.readArray(
            kAudioHardwarePropertyDevices,
            defaultElement: AudioObjectID.unknown
        )
    }

    func readProcessBundleID() -> String? {
        guard let result = try? readString(kAudioProcessPropertyBundleID), !result.isEmpty else { return nil }
        return result
    }

    func readProcessPID() -> pid_t? {
        try? read(kAudioProcessPropertyPID, defaultValue: pid_t(-1))
    }

    func readProcessIsRunning() -> Bool {
        (try? readBool(kAudioProcessPropertyIsRunning)) ?? false
    }

    /// `kAudioDevicePropertyDeviceUID` for a device.
    func readDeviceUID() throws -> String { try readString(kAudioDevicePropertyDeviceUID) }

    /// `kAudioObjectPropertyName` (works for devices and most audio objects).
    func readObjectName() -> String {
        (try? readString(kAudioObjectPropertyName)) ?? "Unknown"
    }

    func readTransportType() -> UInt32 {
        (try? read(kAudioDevicePropertyTransportType, defaultValue: UInt32(0))) ?? 0
    }

    func readNominalSampleRate() -> Float64? {
        try? read(kAudioDevicePropertyNominalSampleRate, defaultValue: Float64(0))
    }

    /// `kAudioTapPropertyFormat` for a process tap object.
    func readAudioTapStreamBasicDescription() throws -> AudioStreamBasicDescription {
        try read(kAudioTapPropertyFormat, defaultValue: AudioStreamBasicDescription())
    }

    /// Number of streams in the given scope (`kAudioDevicePropertyStreams`).
    func readStreamCount(scope: AudioObjectPropertyScope) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(self, &address, 0, nil, &dataSize) == noErr else { return 0 }
        return Int(dataSize) / MemoryLayout<AudioStreamID>.size
    }

    /// Total channel count in the given scope, summed across all streams
    /// (`kAudioDevicePropertyStreamConfiguration`).
    func readChannelCount(scope: AudioObjectPropertyScope) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(self, &address, 0, nil, &dataSize) == noErr, dataSize > 0 else { return 0 }

        let rawPointer = UnsafeMutableRawPointer.allocate(
            byteCount: Int(dataSize),
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { rawPointer.deallocate() }

        let listPointer = rawPointer.assumingMemoryBound(to: AudioBufferList.self)
        guard AudioObjectGetPropertyData(self, &address, 0, nil, &dataSize, listPointer) == noErr else { return 0 }

        return UnsafeMutableAudioBufferListPointer(listPointer).reduce(0) { $0 + Int($1.mNumberChannels) }
    }
}

// MARK: - Generic property access

public extension AudioObjectID {
    func read<T>(_ selector: AudioObjectPropertySelector,
                 scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                 element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain,
                 defaultValue: T) throws -> T {
        try read(
            AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element),
            defaultValue: defaultValue
        )
    }

    func readString(_ selector: AudioObjectPropertySelector) throws -> String {
        try read(
            AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            ),
            defaultValue: "" as CFString
        ) as String
    }

    func readBool(_ selector: AudioObjectPropertySelector) throws -> Bool {
        let value: Int = try read(selector, defaultValue: 0)
        return value == 1
    }

    func readArray<T>(_ selector: AudioObjectPropertySelector,
                      scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                      defaultElement: T) throws -> [T] {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        var err = AudioObjectGetPropertyDataSize(self, &address, 0, nil, &dataSize)
        guard err == noErr else { throw "Error reading data size for \(selector): \(err)" }

        var value = [T](repeating: defaultElement, count: Int(dataSize) / MemoryLayout<T>.size)
        guard !value.isEmpty else { return [] }
        err = value.withUnsafeMutableBufferPointer { buffer in
            AudioObjectGetPropertyData(self, &address, 0, nil, &dataSize, buffer.baseAddress!)
        }
        guard err == noErr else { throw "Error reading array for \(selector): \(err)" }

        return value
    }

    private func read<T>(_ inAddress: AudioObjectPropertyAddress, defaultValue: T) throws -> T {
        var address = inAddress
        var dataSize: UInt32 = 0

        var err = AudioObjectGetPropertyDataSize(self, &address, 0, nil, &dataSize)
        guard err == noErr else { throw "Error reading data size for \(inAddress.mSelector): \(err)" }

        var value: T = defaultValue
        err = withUnsafeMutablePointer(to: &value) { ptr in
            AudioObjectGetPropertyData(self, &address, 0, nil, &dataSize, ptr)
        }
        guard err == noErr else { throw "Error reading data for \(inAddress.mSelector): \(err)" }

        return value
    }
}

// MARK: - Property listeners

/// Wraps `AudioObjectAddPropertyListenerBlock` so the listener is removed on deinit.
public final class AudioPropertyListener {
    private let objectID: AudioObjectID
    private var address: AudioObjectPropertyAddress
    private let block: AudioObjectPropertyListenerBlock

    public init?(objectID: AudioObjectID,
                 selector: AudioObjectPropertySelector,
                 queue: DispatchQueue = .main,
                 handler: @escaping () -> Void) {
        self.objectID = objectID
        self.address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        self.block = { _, _ in handler() }

        guard AudioObjectAddPropertyListenerBlock(objectID, &address, queue, block) == noErr else { return nil }
    }

    deinit {
        AudioObjectRemovePropertyListenerBlock(objectID, &address, nil, block)
    }
}
