import SwiftUI

// KI_PLATFORM_SELECTOR
// Shared iPhone interface for tvOS and iOS workflows.
// Existing signing and installation implementations remain separate.

struct PlatformMainView: View {

    private enum Platform: String, CaseIterable {
        case tvOS = "tvOS"
        case iOS = "iOS"
    }

    @State private var selectedPlatform: Platform = .tvOS

    var body: some View {
        VStack(spacing: 0) {

            Picker("Platform", selection: $selectedPlatform) {
                ForEach(Platform.allCases, id: \.self) { platform in
                    Text(platform.rawValue)
                        .tag(platform)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 8)

            Divider()

            Group {
                if selectedPlatform == .tvOS {
                    MainTabView()
                } else {
                    IOSMainTabView()
                }
            }
        }
    }
}
