import SwiftUI

@main
struct SpeedoApp: App {
    @State private var engine = SpeedEngine()

    var body: some Scene {
        WindowGroup {
            SpeedometerView(engine: engine)
                .preferredColorScheme(.dark)
        }
    }
}
