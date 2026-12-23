import SwiftUI

@main
struct CodePocketApp: App {
    @StateObject private var store = WorkspaceStore()
    @StateObject private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(settings)
                .preferredColorScheme(.dark)
        }
    }
}
