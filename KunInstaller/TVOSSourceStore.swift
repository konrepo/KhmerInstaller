import Foundation
import Combine

@MainActor
final class TVOSSourceStore: ObservableObject {

    @Published private(set) var repositories: [IOSSourceRepository] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private let storageKey = "KhmerInstaller.tvOS.SourceURLs"

    init() {
        Task {
            await refreshAll()
        }
    }

    func addRepository(_ input: String) async {
        guard !isLoading else { return }

        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let url = URL(string: text),
              url.scheme?.lowercased() == "https",
              url.host != nil else {
            errorMessage = "Enter a valid HTTPS repository URL."
            return
        }

        guard !savedURLs.contains(url.absoluteString) else {
            errorMessage = "This repository is already saved."
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            let repository = try await fetchRepository(url)
            var urls = savedURLs
            urls.append(url.absoluteString)
            savedURLs = urls

            repositories.append(repository)
            errorMessage = nil
        } catch {
            errorMessage = "Unable to add repository: \(error.localizedDescription)"
        }
    }

    func refreshAll() async {
        guard !isLoading else { return }

        let urls = savedURLs
        guard !urls.isEmpty else { return }

        isLoading = true
        defer { isLoading = false }

        var refreshed: [IOSSourceRepository] = []
        var failures = 0

        for text in urls {
            guard let url = URL(string: text) else {
                failures += 1
                continue
            }

            do {
                refreshed.append(try await fetchRepository(url))
            } catch {
                failures += 1
                if let existing = repositories.first(where: { $0.url == text }) {
                    refreshed.append(existing)
                }
            }
        }

        repositories = refreshed
        errorMessage = failures > 0
            ? "\(failures) repository refresh(es) failed."
            : nil
    }

    func removeRepository(_ repository: IOSSourceRepository) {
        savedURLs.removeAll { $0 == repository.url }
        repositories.removeAll { $0.url == repository.url }
    }

    private var savedURLs: [String] {
        get {
            UserDefaults.standard.stringArray(forKey: storageKey) ?? []
        }
        set {
            UserDefaults.standard.set(newValue, forKey: storageKey)
        }
    }

    private func fetchRepository(_ url: URL) async throws -> IOSSourceRepository {
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              data.count <= 50_000_000 else {
            throw URLError(.badServerResponse)
        }

        let feed = try JSONDecoder().decode(IOSSourceFeed.self, from: data)

        guard !feed.name.isEmpty else {
            throw URLError(.cannotParseResponse)
        }

        return IOSSourceRepository(
            url: url.absoluteString,
            name: feed.name,
            identifier: feed.identifier,
            iconURL: feed.iconURL,
            website: feed.website,
            apps: feed.apps
        )
    }
}
