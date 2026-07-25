// Process tap → output channel router.
//
// Tap/aggregate lifecycle adapted from AudioCap (https://github.com/insidegui/AudioCap)
// Copyright (c) 2024 Guilherme Rambo — BSD 2-Clause License.
// See ThirdPartyLicenses.md at the repository root.

import Foundation
import CoreAudio
import AudioToolbox
import OSLog

/// Captures the audio of a set of processes with a Core Audio process tap and
/// plays it on a chosen stereo channel pair of an output device, through a
/// private aggregate device wrapping that output.
public final class ProcessTapRouter {
    private let logger = Logger(subsystem: "com.junhyeong.mulo", category: "ProcessTapRouter")
    private let queue = DispatchQueue(label: "com.junhyeong.mulo.io", qos: .userInitiated)

    public let processObjectIDs: [AudioObjectID]
    public let device: OutputDevice
    public let channelPairIndex: Int
    public let muteOriginal: Bool

    private var tapID: AudioObjectID = .unknown
    private var aggregateDeviceID: AudioObjectID = .unknown
    private var deviceProcID: AudioDeviceIOProcID?
    private(set) public var isActive = false

    public var leftChannel: Int { channelPairIndex * 2 }
    public var rightChannel: Int { channelPairIndex * 2 + 1 }

    public init(processObjectIDs: [AudioObjectID],
                device: OutputDevice,
                channelPairIndex: Int,
                muteOriginal: Bool) {
        self.processObjectIDs = processObjectIDs
        self.device = device
        self.channelPairIndex = channelPairIndex
        self.muteOriginal = muteOriginal
    }

    public func activate() throws {
        guard !isActive else { return }
        guard !processObjectIDs.isEmpty else { throw "No processes to tap" }
        guard rightChannel < device.outputChannels else {
            throw "채널 \(OutputDevice.pairLabel(channelPairIndex))이(가) \(device.name)의 출력 채널 수(\(device.outputChannels))를 벗어납니다"
        }

        do {
            try createTap()
            try createAggregate()
            try startIO()
        } catch {
            invalidate()
            throw error
        }

        isActive = true
        logger.info("Routing \(self.processObjectIDs.count) process(es) → \(self.device.name) ch \(self.leftChannel + 1)-\(self.rightChannel + 1)")
    }

    public func invalidate() {
        if aggregateDeviceID.isValid {
            if let deviceProcID {
                var err = AudioDeviceStop(aggregateDeviceID, deviceProcID)
                if err != noErr { logger.warning("AudioDeviceStop failed: \(err)") }
                err = AudioDeviceDestroyIOProcID(aggregateDeviceID, deviceProcID)
                if err != noErr { logger.warning("AudioDeviceDestroyIOProcID failed: \(err)") }
                self.deviceProcID = nil
            }
            let err = AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
            if err != noErr { logger.warning("AudioHardwareDestroyAggregateDevice failed: \(err)") }
            aggregateDeviceID = .unknown
        }

        if tapID.isValid {
            let err = AudioHardwareDestroyProcessTap(tapID)
            if err != noErr { logger.warning("AudioHardwareDestroyProcessTap failed: \(err)") }
            tapID = .unknown
        }

        isActive = false
    }

    deinit { invalidate() }

    // MARK: - Setup steps

    private let tapUUID = UUID()

    private func createTap() throws {
        let description = CATapDescription(stereoMixdownOfProcesses: processObjectIDs)
        description.uuid = tapUUID
        description.muteBehavior = muteOriginal ? .mutedWhenTapped : .unmuted
        description.isPrivate = true

        var newTapID: AUAudioObjectID = .unknown
        let err = AudioHardwareCreateProcessTap(description, &newTapID)
        guard err == noErr else {
            throw "Process tap 생성 실패 (OSStatus \(err)). 시스템 설정 > 개인정보 보호 및 보안 > 화면 및 시스템 오디오 녹음에서 Mulo를 허용했는지 확인하세요."
        }
        tapID = newTapID
    }

    private func createAggregate() throws {
        // Non-stacked keeps every output channel addressable (stacked would collapse
        // a multichannel interface to one stereo pair). Drift compensation resamples
        // the tap into the device clock; disabled for Bluetooth where both sides
        // already follow the same link clock.
        let transport = device.transportType
        let isBluetooth = transport == kAudioDeviceTransportTypeBluetooth
            || transport == kAudioDeviceTransportTypeBluetoothLE

        let description: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Mulo-\(tapUUID.uuidString.prefix(8))",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: device.uid,
            kAudioAggregateDeviceClockDeviceKey: device.uid,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [
                [kAudioSubDeviceUIDKey: device.uid]
            ],
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapDriftCompensationKey: !isBluetooth,
                    kAudioSubTapUIDKey: tapUUID.uuidString,
                ]
            ],
        ]

        var newAggregateID = AudioObjectID.unknown
        let err = AudioHardwareCreateAggregateDevice(description as CFDictionary, &newAggregateID)
        guard err == noErr else { throw "Aggregate device 생성 실패 (OSStatus \(err))" }
        aggregateDeviceID = newAggregateID
    }

    private func startIO() throws {
        let leftChannel = self.leftChannel
        let rightChannel = self.rightChannel

        var err = AudioDeviceCreateIOProcIDWithBlock(&deviceProcID, aggregateDeviceID, queue) { _, inInputData, _, outOutputData, _ in
            // Real-time HAL thread: no allocation, locks, or logging here.
            ProcessTapRouter.render(
                input: inInputData,
                output: outOutputData,
                leftChannel: leftChannel,
                rightChannel: rightChannel
            )
        }
        guard err == noErr else { throw "IOProc 생성 실패 (OSStatus \(err))" }

        disableHardwareInputStreams()

        err = AudioDeviceStart(aggregateDeviceID, deviceProcID)
        guard err == noErr else { throw "Aggregate device 시작 실패 (OSStatus \(err))" }
    }

    /// The IO callback: the process tap arrives as the trailing input buffer;
    /// its stereo frames are copied onto the selected output channel pair,
    /// all other output channels stay silent.
    static func render(input: UnsafePointer<AudioBufferList>,
                       output: UnsafeMutablePointer<AudioBufferList>,
                       leftChannel: Int,
                       rightChannel: Int) {
        let outputs = UnsafeMutableAudioBufferListPointer(output)
        for buffer in outputs {
            if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
        }

        let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        var tapBuffer: AudioBuffer?
        for buffer in inputs where buffer.mData != nil && buffer.mDataByteSize > 0 && buffer.mNumberChannels > 0 {
            tapBuffer = buffer
        }
        guard let tap = tapBuffer, let tapData = tap.mData else { return }

        let tapChannels = Int(tap.mNumberChannels)
        let tapFrames = Int(tap.mDataByteSize) / (tapChannels * MemoryLayout<Float32>.size)
        let tapPointer = tapData.assumingMemoryBound(to: Float32.self)

        var channelBase = 0
        for buffer in outputs {
            let outputChannels = Int(buffer.mNumberChannels)
            guard outputChannels > 0 else { continue }
            if let outputData = buffer.mData {
                let outputFrames = Int(buffer.mDataByteSize) / (outputChannels * MemoryLayout<Float32>.size)
                ChannelMixer.render(
                    tap: tapPointer,
                    tapChannels: tapChannels,
                    tapFrames: tapFrames,
                    output: outputData.assumingMemoryBound(to: Float32.self),
                    outputChannels: outputChannels,
                    outputFrames: outputFrames,
                    outputChannelBase: channelBase,
                    leftChannel: leftChannel,
                    rightChannel: rightChannel
                )
            }
            channelBase += outputChannels
        }
    }

    /// Marks the aggregate's hardware input streams as unused so a duplex
    /// interface's mic inputs stay off (no microphone permission prompt).
    /// Only the trailing tap stream is kept. Failure is non-fatal.
    private func disableHardwareInputStreams() {
        guard let deviceProcID else { return }
        let inputStreamCount = aggregateDeviceID.readStreamCount(scope: kAudioObjectPropertyScopeInput)
        guard let flags = ChannelMixer.inputStreamUsage(inputStreamCount: inputStreamCount) else { return }

        // AudioHardwareIOProcStreamUsage is a variable-length C struct:
        // { void* mIOProc; UInt32 mNumberStreams; UInt32 mStreamIsOn[N]; }
        let headerSize = MemoryLayout<UnsafeMutableRawPointer>.size + MemoryLayout<UInt32>.size
        let totalSize = headerSize + flags.count * MemoryLayout<UInt32>.size
        let raw = UnsafeMutableRawPointer.allocate(
            byteCount: totalSize,
            alignment: MemoryLayout<UnsafeMutableRawPointer>.alignment
        )
        defer { raw.deallocate() }

        raw.storeBytes(of: unsafeBitCast(deviceProcID, to: UnsafeMutableRawPointer.self), as: UnsafeMutableRawPointer.self)
        raw.storeBytes(of: UInt32(flags.count), toByteOffset: MemoryLayout<UnsafeMutableRawPointer>.size, as: UInt32.self)
        for (index, flag) in flags.enumerated() {
            raw.storeBytes(of: flag, toByteOffset: headerSize + index * MemoryLayout<UInt32>.size, as: UInt32.self)
        }

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyIOProcStreamUsage,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        let err = AudioObjectSetPropertyData(aggregateDeviceID, &address, 0, nil, UInt32(totalSize), raw)
        if err != noErr {
            logger.warning("IOProcStreamUsage 설정 실패 (\(err)); 마이크 권한 프롬프트가 표시될 수 있습니다")
        }
    }
}
