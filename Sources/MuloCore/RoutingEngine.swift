import Foundation
import AudioToolbox
import Observation
import OSLog

/// Owns the routing rules and keeps one ProcessTapRouter alive per active rule,
/// rebuilding routers when browsers launch/quit, devices change, or settings change.
@MainActor
@Observable
public final class RoutingEngine {
    private let logger = Logger(subsystem: "com.junhyeong.mulo", category: "RoutingEngine")

    public private(set) var outputDevices: [OutputDevice] = []
    public private(set) var statuses: [String: RouteStatus] = [:]

    public var selectedDeviceUID: String? {
        didSet {
            guard selectedDeviceUID != oldValue else { return }
            defaults.set(selectedDeviceUID, forKey: Self.deviceKey)
            scheduleRebuild()
        }
    }

    public var rules: [RouteRule] {
        didSet {
            guard rules != oldValue else { return }
            persistRules()
            scheduleRebuild()
        }
    }

    private let deviceMonitor = AudioDeviceMonitor()
    private let processMonitor = AudioProcessMonitor()
    private let defaults: UserDefaults

    private struct RouterKey: Equatable {
        var processObjectIDs: [AudioObjectID]
        var deviceUID: String
        var channelPairIndex: Int
        var muteOriginal: Bool
    }

    private var routers: [String: (key: RouterKey, router: ProcessTapRouter)] = [:]
    private var pendingRebuild: DispatchWorkItem?

    private static let deviceKey = "mulo.selectedDeviceUID"
    private static let rulesKey = "mulo.rules"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if let data = defaults.data(forKey: Self.rulesKey),
           let saved = try? JSONDecoder().decode([RouteRule].self, from: data) {
            self.rules = saved
        } else {
            self.rules = BrowserTarget.presets.map { RouteRule(targetID: $0.id) }
        }

        self.outputDevices = deviceMonitor.outputDevices
        self.selectedDeviceUID = defaults.string(forKey: Self.deviceKey)
            ?? deviceMonitor.suggestedDevice()?.uid

        deviceMonitor.onChange = { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                self.outputDevices = self.deviceMonitor.outputDevices
                self.scheduleRebuild()
            }
        }
        processMonitor.onChange = { [weak self] in
            Task { @MainActor in self?.scheduleRebuild() }
        }

        rebuild()
    }

    public func rule(for targetID: String) -> RouteRule {
        rules.first { $0.targetID == targetID } ?? RouteRule(targetID: targetID)
    }

    public func update(_ rule: RouteRule) {
        if let index = rules.firstIndex(where: { $0.targetID == rule.targetID }) {
            rules[index] = rule
        } else {
            rules.append(rule)
        }
    }

    public func status(for targetID: String) -> RouteStatus {
        statuses[targetID] ?? .idle
    }

    public var selectedDevice: OutputDevice? {
        selectedDeviceUID.flatMap { deviceMonitor.device(uid: $0) }
    }

    /// Manual refresh from the UI (also run when the popover opens).
    public func refresh() {
        deviceMonitor.refresh()
        outputDevices = deviceMonitor.outputDevices
        rebuild()
    }

    public func shutdown() {
        for (_, entry) in routers { entry.router.invalidate() }
        routers.removeAll()
    }

    // MARK: - Rebuild

    private func scheduleRebuild() {
        pendingRebuild?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.rebuild() }
        pendingRebuild = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    private func rebuild() {
        pendingRebuild?.cancel()
        pendingRebuild = nil

        var newStatuses: [String: RouteStatus] = [:]
        var keepIDs = Set<String>()

        for rule in rules {
            let targetID = rule.targetID
            guard let target = rule.target else { continue }

            guard rule.enabled else {
                newStatuses[targetID] = .idle
                continue
            }

            guard let device = selectedDevice else {
                newStatuses[targetID] = .failed("출력 장치가 연결되어 있지 않습니다")
                continue
            }

            guard rule.channelPairIndex < device.stereoPairCount else {
                newStatuses[targetID] = .failed("\(device.name)에 채널 \(OutputDevice.pairLabel(rule.channelPairIndex))이(가) 없습니다")
                continue
            }

            let processIDs = processMonitor.processObjectIDs(matching: target)
            guard !processIDs.isEmpty else {
                newStatuses[targetID] = .waitingForApp
                continue
            }

            let key = RouterKey(
                processObjectIDs: processIDs,
                deviceUID: device.uid,
                channelPairIndex: rule.channelPairIndex,
                muteOriginal: rule.muteOriginal
            )

            if let existing = routers[targetID], existing.key == key, existing.router.isActive {
                keepIDs.insert(targetID)
                newStatuses[targetID] = .active(
                    leftChannel: existing.router.leftChannel,
                    rightChannel: existing.router.rightChannel
                )
                continue
            }

            routers[targetID]?.router.invalidate()
            routers[targetID] = nil

            let router = ProcessTapRouter(
                processObjectIDs: processIDs,
                device: device,
                channelPairIndex: rule.channelPairIndex,
                muteOriginal: rule.muteOriginal
            )
            do {
                try router.activate()
                routers[targetID] = (key, router)
                keepIDs.insert(targetID)
                newStatuses[targetID] = .active(leftChannel: router.leftChannel, rightChannel: router.rightChannel)
            } catch {
                logger.error("\(target.name) 라우팅 실패: \(error.localizedDescription)")
                newStatuses[targetID] = .failed(error.localizedDescription)
            }
        }

        for (targetID, entry) in routers where !keepIDs.contains(targetID) {
            entry.router.invalidate()
            routers[targetID] = nil
        }

        statuses = newStatuses
    }

    private func persistRules() {
        if let data = try? JSONEncoder().encode(rules) {
            defaults.set(data, forKey: Self.rulesKey)
        }
    }
}
