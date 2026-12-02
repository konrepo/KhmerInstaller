import Foundation
import Combine

// Transfers a downloaded IPA from Sources to the existing Sign screen.
// Does not automatically sign or install applications.
@MainActor
final class IOSIPAHandoff: ObservableObject {

    @Published private(set) var pendingIPA: URL?
    @Published private(set) var requestID = UUID()

    func selectIPA(_ url: URL) {
        pendingIPA = url
        requestID = UUID()
    }

    func clear() {
        pendingIPA = nil
    }
}
