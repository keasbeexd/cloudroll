import SwiftUI

@main
struct CloudrollApp: App {
    init() {
        TipJar.shared.start()
        DeviceMetrics.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
