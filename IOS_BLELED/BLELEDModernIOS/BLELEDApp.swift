import SwiftUI

@main
struct BLELEDModernIOSApp: App {
    @StateObject private var bluetooth = BLEManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(bluetooth)
                .preferredColorScheme(.light)
        }
    }
}
