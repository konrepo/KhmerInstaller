import SwiftUI

struct IOSHistoryView: View {
    var body: some View {
        ContentUnavailableView(
            "No Installation History",
            systemImage: "clock.arrow.circlepath",
            description: Text(
                "Signed applications and installation results will appear here."
            )
        )
        .navigationTitle("History")
    }
}
