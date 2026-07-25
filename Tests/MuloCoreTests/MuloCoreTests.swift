import XCTest
@testable import MuloCore

final class ChannelMixerRenderTests: XCTestCase {
    /// Stereo tap into a 4-channel device on pair 3-4 (indices 2,3).
    func testStereoTapToSecondPair() {
        let tap: [Float32] = [0.1, 0.2, 0.3, 0.4]  // 2 frames, L/R interleaved
        var output = [Float32](repeating: 0, count: 8)  // 2 frames × 4 channels

        tap.withUnsafeBufferPointer { tapPtr in
            output.withUnsafeMutableBufferPointer { outPtr in
                ChannelMixer.render(
                    tap: tapPtr.baseAddress!, tapChannels: 2, tapFrames: 2,
                    output: outPtr.baseAddress!, outputChannels: 4, outputFrames: 2,
                    outputChannelBase: 0, leftChannel: 2, rightChannel: 3
                )
            }
        }

        XCTAssertEqual(output, [0, 0, 0.1, 0.2, 0, 0, 0.3, 0.4])
    }

    /// Mono tap is duplicated onto both target channels.
    func testMonoTapDuplicated() {
        let tap: [Float32] = [0.5, -0.5]
        var output = [Float32](repeating: 0, count: 8)

        tap.withUnsafeBufferPointer { tapPtr in
            output.withUnsafeMutableBufferPointer { outPtr in
                ChannelMixer.render(
                    tap: tapPtr.baseAddress!, tapChannels: 1, tapFrames: 2,
                    output: outPtr.baseAddress!, outputChannels: 4, outputFrames: 2,
                    outputChannelBase: 0, leftChannel: 0, rightChannel: 1
                )
            }
        }

        XCTAssertEqual(output, [0.5, 0.5, 0, 0, -0.5, -0.5, 0, 0])
    }

    /// Frame-count mismatch copies only min(tapFrames, outputFrames).
    func testFrameMismatchUsesMinimum() {
        let tap: [Float32] = [1, 2, 3, 4, 5, 6]  // 3 frames stereo
        var output = [Float32](repeating: 0, count: 4)  // 2 frames stereo

        tap.withUnsafeBufferPointer { tapPtr in
            output.withUnsafeMutableBufferPointer { outPtr in
                ChannelMixer.render(
                    tap: tapPtr.baseAddress!, tapChannels: 2, tapFrames: 3,
                    output: outPtr.baseAddress!, outputChannels: 2, outputFrames: 2,
                    outputChannelBase: 0, leftChannel: 0, rightChannel: 1
                )
            }
        }

        XCTAssertEqual(output, [1, 2, 3, 4])
    }

    /// Target channels split across output buffers: a buffer covering channels 2-3
    /// (base 2, 2 channels) receives both, a buffer covering 0-1 receives nothing.
    func testChannelBaseOffsetAcrossBuffers() {
        let tap: [Float32] = [0.7, 0.9]
        var firstBuffer = [Float32](repeating: 0, count: 2)   // channels 0-1
        var secondBuffer = [Float32](repeating: 0, count: 2)  // channels 2-3

        tap.withUnsafeBufferPointer { tapPtr in
            firstBuffer.withUnsafeMutableBufferPointer { outPtr in
                ChannelMixer.render(
                    tap: tapPtr.baseAddress!, tapChannels: 2, tapFrames: 1,
                    output: outPtr.baseAddress!, outputChannels: 2, outputFrames: 1,
                    outputChannelBase: 0, leftChannel: 2, rightChannel: 3
                )
            }
            secondBuffer.withUnsafeMutableBufferPointer { outPtr in
                ChannelMixer.render(
                    tap: tapPtr.baseAddress!, tapChannels: 2, tapFrames: 1,
                    output: outPtr.baseAddress!, outputChannels: 2, outputFrames: 1,
                    outputChannelBase: 2, leftChannel: 2, rightChannel: 3
                )
            }
        }

        XCTAssertEqual(firstBuffer, [0, 0])
        XCTAssertEqual(secondBuffer, [0.7, 0.9])
    }

    func testOutOfRangeChannelsWriteNothing() {
        let tap: [Float32] = [1, 1]
        var output = [Float32](repeating: 0, count: 2)

        tap.withUnsafeBufferPointer { tapPtr in
            output.withUnsafeMutableBufferPointer { outPtr in
                ChannelMixer.render(
                    tap: tapPtr.baseAddress!, tapChannels: 2, tapFrames: 1,
                    output: outPtr.baseAddress!, outputChannels: 2, outputFrames: 1,
                    outputChannelBase: 0, leftChannel: 4, rightChannel: 5
                )
            }
        }

        XCTAssertEqual(output, [0, 0])
    }
}

final class InputStreamUsageTests: XCTestCase {
    func testDuplexInterfaceDisablesHardwareInputs() {
        // 3 input streams: 2 hardware mic streams + 1 trailing tap stream.
        XCTAssertEqual(ChannelMixer.inputStreamUsage(inputStreamCount: 3), [0, 0, 1])
    }

    func testTapOnlyAggregateNeedsNoChange() {
        XCTAssertNil(ChannelMixer.inputStreamUsage(inputStreamCount: 1))
        XCTAssertNil(ChannelMixer.inputStreamUsage(inputStreamCount: 0))
    }
}

final class BrowserTargetMatchingTests: XCTestCase {
    private let safari = BrowserTarget.presets.first { $0.id == "safari" }!
    private let chrome = BrowserTarget.presets.first { $0.id == "chrome" }!

    func testSafariMatchesWebKitHelpers() {
        XCTAssertTrue(safari.matches(bundleID: "com.apple.Safari"))
        XCTAssertTrue(safari.matches(bundleID: "com.apple.WebKit.GPU"))
        XCTAssertTrue(safari.matches(bundleID: "com.apple.WebKit.WebContent"))
        XCTAssertFalse(safari.matches(bundleID: "com.apple.Music"))
        XCTAssertFalse(safari.matches(bundleID: "com.apple.SafariBookmarksSyncAgent"))
    }

    func testChromeMatchesHelpers() {
        XCTAssertTrue(chrome.matches(bundleID: "com.google.Chrome"))
        XCTAssertTrue(chrome.matches(bundleID: "com.google.Chrome.helper"))
        XCTAssertFalse(chrome.matches(bundleID: "com.google.Chromecast"))
        XCTAssertFalse(chrome.matches(bundleID: nil))
    }

    func testPairLabels() {
        XCTAssertEqual(OutputDevice.pairLabel(0), "1-2")
        XCTAssertEqual(OutputDevice.pairLabel(1), "3-4")
        XCTAssertEqual(OutputDevice.pairLabel(2), "5-6")
    }
}
