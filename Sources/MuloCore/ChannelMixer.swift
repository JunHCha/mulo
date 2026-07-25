import Foundation

/// Pure sample-copy math used by the real-time IO callback.
/// Kept allocation-free and branch-light; unit-tested without hardware.
public enum ChannelMixer {

    /// Copies an interleaved Float32 tap buffer into an interleaved output buffer,
    /// placing tap L/R on the given device-global channel indices.
    ///
    /// The output buffer covers device channels [channelBase, channelBase + outputChannels).
    /// Channels outside the target pair are left untouched (caller pre-zeroes).
    /// A mono tap is duplicated to both target channels.
    public static func render(tap: UnsafePointer<Float32>,
                              tapChannels: Int,
                              tapFrames: Int,
                              output: UnsafeMutablePointer<Float32>,
                              outputChannels: Int,
                              outputFrames: Int,
                              outputChannelBase: Int,
                              leftChannel: Int,
                              rightChannel: Int) {
        guard tapChannels > 0, outputChannels > 0 else { return }

        let frames = min(tapFrames, outputFrames)
        let localLeft = leftChannel - outputChannelBase
        let localRight = rightChannel - outputChannelBase
        let leftValid = localLeft >= 0 && localLeft < outputChannels
        let rightValid = localRight >= 0 && localRight < outputChannels
        guard leftValid || rightValid else { return }

        let tapRight = tapChannels > 1 ? 1 : 0

        for frame in 0..<frames {
            let tapBase = frame * tapChannels
            let outBase = frame * outputChannels
            if leftValid { output[outBase + localLeft] = tap[tapBase] }
            if rightValid { output[outBase + localRight] = tap[tapBase + tapRight] }
        }
    }

    /// Per-input-stream "is used" flags for `kAudioDevicePropertyIOProcStreamUsage`.
    ///
    /// In an aggregate of [output device, process tap], tap streams trail the
    /// device's hardware input streams. Marking only the trailing tap stream(s) as
    /// used keeps the interface's mic inputs powered off (and avoids the microphone
    /// permission prompt for duplex interfaces). Returns nil when there is nothing
    /// to disable.
    public static func inputStreamUsage(inputStreamCount: Int, tapStreamCount: Int = 1) -> [UInt32]? {
        guard tapStreamCount > 0, inputStreamCount > tapStreamCount else { return nil }
        return (0..<inputStreamCount).map { $0 >= inputStreamCount - tapStreamCount ? 1 : 0 }
    }
}
