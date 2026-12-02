import Foundation
import Combine

@MainActor
final class IOSSourceDownloader: ObservableObject {

    @Published private(set) var isDownloading = false
    @Published private(set) var progress: Double = 0
    @Published var errorMessage: String?

    func download(_ app: IOSSourceApp) async -> URL? {
        guard !isDownloading else { return nil }

        guard let url = URL(string: app.downloadURL),
              url.scheme?.lowercased() == "https",
              url.host != nil else {
            errorMessage = "Invalid HTTPS IPA download URL."
            return nil
        }

        isDownloading = true
        progress = 0
        errorMessage = nil

        defer { isDownloading = false }

        do {
            let (temporaryURL, response) =
                try await URLSession.shared.download(from: url)

            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }

            let fm = FileManager.default

            let directory = fm.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            )[0].appendingPathComponent(
                "KhmerInstaller/SourceDownloads",
                isDirectory: true
            )

            try fm.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )

            let destination = directory.appendingPathComponent(
                UUID().uuidString + ".ipa"
            )

            try fm.moveItem(at: temporaryURL, to: destination)

            guard let handle = try? FileHandle(
                forReadingFrom: destination
            ) else {
                throw URLError(.cannotOpenFile)
            }

            defer { try? handle.close() }

            let header = try handle.read(upToCount: 4) ?? Data()

            guard header == Data([0x50, 0x4B, 0x03, 0x04]) else {
                try? fm.removeItem(at: destination)
                throw URLError(.cannotDecodeContentData)
            }

            progress = 1
            return destination

        } catch {
            errorMessage = "IPA download failed: " +
                error.localizedDescription
            return nil
        }
    }
}
