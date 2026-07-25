import SwiftUI
import MuloCore

struct MenuView: View {
    @Bindable var engine: RoutingEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Mulo")
                .font(.headline)

            devicePicker

            Divider()

            ForEach(BrowserTarget.presets) { target in
                RuleRow(engine: engine, target: target)
            }

            Divider()

            HStack {
                Button {
                    engine.refresh()
                } label: {
                    Label("새로고침", systemImage: "arrow.clockwise")
                }

                Spacer()

                Button("종료") {
                    engine.shutdown()
                    NSApplication.shared.terminate(nil)
                }
            }
            .controlSize(.small)
        }
        .padding(14)
        .frame(width: 320)
        .onAppear { engine.refresh() }
    }

    private var devicePicker: some View {
        Picker("출력 장치", selection: $engine.selectedDeviceUID) {
            Text("선택 안 함").tag(String?.none)
            ForEach(engine.outputDevices) { device in
                Text("\(device.name) (\(device.outputChannels)ch)")
                    .tag(String?.some(device.uid))
            }
        }
        .pickerStyle(.menu)
    }
}

private struct RuleRow: View {
    @Bindable var engine: RoutingEngine
    let target: BrowserTarget

    var body: some View {
        let rule = engine.rule(for: target.id)
        let status = engine.status(for: target.id)
        let pairCount = engine.selectedDevice?.stereoPairCount ?? 0

        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Toggle(isOn: Binding(
                    get: { engine.rule(for: target.id).enabled },
                    set: { newValue in
                        var updated = engine.rule(for: target.id)
                        updated.enabled = newValue
                        engine.update(updated)
                    }
                )) {
                    Text(target.name).fontWeight(.medium)
                }
                .toggleStyle(.switch)
                .controlSize(.small)

                Spacer()

                Picker("채널", selection: Binding(
                    get: { engine.rule(for: target.id).channelPairIndex },
                    set: { newValue in
                        var updated = engine.rule(for: target.id)
                        updated.channelPairIndex = newValue
                        engine.update(updated)
                    }
                )) {
                    ForEach(0..<max(pairCount, rule.channelPairIndex + 1), id: \.self) { index in
                        Text(OutputDevice.pairLabel(index)).tag(index)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 90)
                .disabled(pairCount == 0)
            }

            HStack(spacing: 6) {
                statusDot(for: status)
                Text(statusText(for: status))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                Spacer()

                Toggle("기본 출력 음소거", isOn: Binding(
                    get: { engine.rule(for: target.id).muteOriginal },
                    set: { newValue in
                        var updated = engine.rule(for: target.id)
                        updated.muteOriginal = newValue
                        engine.update(updated)
                    }
                ))
                .toggleStyle(.checkbox)
                .controlSize(.mini)
                .font(.caption)
            }
        }
    }

    private func statusDot(for status: RouteStatus) -> some View {
        let color: Color = switch status {
        case .active: .green
        case .waitingForApp: .yellow
        case .failed: .red
        case .idle: .gray
        }
        return Circle().fill(color).frame(width: 7, height: 7)
    }

    private func statusText(for status: RouteStatus) -> String {
        switch status {
        case .idle:
            "꺼짐"
        case .waitingForApp:
            "\(target.name) 오디오 프로세스 대기 중"
        case .active(let left, let right):
            "라우팅 중 → 채널 \(left + 1)-\(right + 1)"
        case .failed(let message):
            message
        }
    }
}
