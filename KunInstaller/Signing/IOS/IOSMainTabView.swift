import SwiftUI

struct IOSMainTabView: View {

    @StateObject private var ipaHandoff = IOSIPAHandoff()
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {

            NavigationStack {
                IOSCertificatesView()
            }
            .tabItem {
                Label("Certificates", systemImage: "checkmark.seal")
            }
            .tag(0)

            NavigationStack {
                IOSSourcesView()
                    .environmentObject(ipaHandoff)
            }
            .tabItem {
                Label("Sources", systemImage: "square.stack")
            }
            .tag(1)

            NavigationStack {
                IOSSignView()
                    .environmentObject(ipaHandoff)
            }
            .tabItem {
                Label("Sign", systemImage: "signature")
            }
            .tag(2)
        }
        .tint(.blue)
        .onChange(of: ipaHandoff.requestID) { _, _ in
            if ipaHandoff.pendingIPA != nil {
                selectedTab = 2
            }
        }
    }
}
