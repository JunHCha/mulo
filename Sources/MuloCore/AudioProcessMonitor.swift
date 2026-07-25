import Foundation
import AudioToolbox

/// Snapshot of a Core Audio process object.
public struct AudioProcessInfo: Hashable, Sendable {
    public let objectID: AudioObjectID
    public let pid: pid_t
    public let bundleID: String?
}

/// Enumerates Core Audio process objects and notifies when the set changes
/// (browser launched/quit, audio helper spawned, ...).
public final class AudioProcessMonitor {
    public var onChange: (() -> Void)?

    private var listener: AudioPropertyListener?

    public init() {
        listener = AudioPropertyListener(
            objectID: .system,
            selector: kAudioHardwarePropertyProcessObjectList
        ) { [weak self] in
            self?.onChange?()
        }
    }

    public func currentProcesses() -> [AudioProcessInfo] {
        let objectIDs = (try? AudioObjectID.readProcessList()) ?? []
        return objectIDs.compactMap { objectID in
            guard let pid = objectID.readProcessPID(), pid >= 0 else { return nil }
            return AudioProcessInfo(objectID: objectID, pid: pid, bundleID: objectID.readProcessBundleID())
        }
    }

    /// Process object IDs whose bundle ID matches the target, sorted for stable comparison.
    public func processObjectIDs(matching target: BrowserTarget) -> [AudioObjectID] {
        currentProcesses()
            .filter { target.matches(bundleID: $0.bundleID) }
            .map(\.objectID)
            .sorted()
    }
}
