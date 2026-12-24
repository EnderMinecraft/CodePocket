import SwiftUI

@main
struct CodePocketApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = WorkspaceStore()
    @StateObject private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(settings)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .inactive || phase == .background {
                store.saveDirtyDrafts()
            }
        }
    }
}
