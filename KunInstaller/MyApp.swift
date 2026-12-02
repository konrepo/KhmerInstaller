import SwiftUI

@main
struct MyApp: App {

    init() {
        IPAWorkspace.cleanupAbandonedWorkspaces()
        TVOSIPAHandoff.cleanupAbandonedDownloads()
    }

    var body: some Scene {
        WindowGroup {
            #if os(iOS)
            PlatformMainView()
            #elseif os(tvOS)
            MainTabView()
            #else
            MainTabView()
            #endif
        }
    }
}
