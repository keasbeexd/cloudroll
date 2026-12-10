import SwiftUI

@main
struct CloudrollApp: App {
    init() {
        TipJar.shared.start()
        DeviceMetrics.shared.start()
        WidgetRefresher.shared.registerBackgroundTask()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
