import SwiftUI

@main
struct TinySportsIOSApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView(service: RemoteScoresService(baseURL: AppConfiguration.apiBaseURL))
        }
    }
}
