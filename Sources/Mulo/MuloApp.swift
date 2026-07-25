import SwiftUI
import MuloCore

@main
struct MuloApp: App {
    @State private var engine = RoutingEngine()

    var body: some Scene {
        MenuBarExtra {
            MenuView(engine: engine)
        } label: {
            Image(systemName: "waveform.circle.fill")
        }
        .menuBarExtraStyle(.window)
    }
}
