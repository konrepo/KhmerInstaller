import SwiftUI

struct IOSMainTabView: View {
    var body: some View {
        TabView {
            NavigationStack {
                IOSSignView()
            }
            .tabItem {
                Label("Sign", systemImage: "signature")
            }

            NavigationStack {
                IOSCertificatesView()
            }
            .tabItem {
                Label("Certificates", systemImage: "checkmark.seal")
            }

            NavigationStack {
                IOSHistoryView()
            }
            .tabItem {
                Label("History", systemImage: "clock.arrow.circlepath")
            }
        }
        .tint(.blue)
    }
}
