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
            IOSMainTabView()
            #elseif os(tvOS)
            MainTabView()
            #else
            MainTabView()
            #endif
        }
    }
}
