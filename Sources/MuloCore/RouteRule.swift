import Foundation

/// A routable browser preset, matched against Core Audio process bundle IDs.
/// Browsers play audio in helper processes (Safari → com.apple.WebKit.GPU,
/// Chrome → com.google.Chrome.helper), so matching is prefix-based.
public struct BrowserTarget: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let bundleIDPrefixes: [String]

    public init(id: String, name: String, bundleIDPrefixes: [String]) {
        self.id = id
        self.name = name
        self.bundleIDPrefixes = bundleIDPrefixes
    }

    public func matches(bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return bundleIDPrefixes.contains { bundleID == $0 || bundleID.hasPrefix($0 + ".") }
    }

    public static let presets: [BrowserTarget] = [
        BrowserTarget(
            id: "safari",
            name: "Safari",
            bundleIDPrefixes: ["com.apple.Safari", "com.apple.WebKit"]
        ),
        BrowserTarget(
            id: "chrome",
            name: "Chrome",
            bundleIDPrefixes: ["com.google.Chrome"]
        ),
    ]
}

/// User configuration for one browser target.
public struct RouteRule: Codable, Equatable, Sendable {
    public var targetID: String
    public var enabled: Bool
    /// 0-based stereo pair index on the output device (0 = ch 1-2, 1 = ch 3-4, ...).
    public var channelPairIndex: Int
    /// When true the browser is silenced on its normal output while routed.
    public var muteOriginal: Bool

    public init(targetID: String, enabled: Bool = false, channelPairIndex: Int = 1, muteOriginal: Bool = true) {
        self.targetID = targetID
        self.enabled = enabled
        self.channelPairIndex = channelPairIndex
        self.muteOriginal = muteOriginal
    }

    public var target: BrowserTarget? {
        BrowserTarget.presets.first { $0.id == targetID }
    }
}

/// Live status of one rule, for display.
public enum RouteStatus: Equatable, Sendable {
    case idle
    case waitingForApp
    case active(leftChannel: Int, rightChannel: Int)
    case failed(String)
}
