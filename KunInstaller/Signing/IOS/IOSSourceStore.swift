import Foundation
import Combine

@MainActor
final class IOSSourceStore: ObservableObject {

    @Published private(set) var repositories: [IOSSourceRepository] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    @Published private(set) var catalogApps: [IOSSourceApp] = []
    @Published private(set) var featuredRepositories: [IOSSourceRepository] = []
    @Published var catalogErrorMessage: String?

    var allApps: [IOSSourceApp] {
        let combined = catalogApps
            + featuredRepositories.flatMap { $0.apps }
            + repositories.flatMap { $0.apps }

        var seen = Set<String>()

        return combined
            .filter { seen.insert($0.downloadURL).inserted }
            .sorted {
                $0.name.localizedStandardCompare($1.name)
                    == .orderedAscending
            }
    }

    private let storageKey = "KhmerInstaller.iOS.SourceURLs"

    init() {
        Task {
            await refreshAll()
        }
    }

    func addRepository(_ input: String) async {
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

        isLoading = true
        defer { isLoading = false }

        do {
            let catalog = try await fetchBuiltInCatalog()

            catalogApps = catalog.apps

            var featured: [IOSSourceRepository] = []
            var featuredFailures = 0

            for url in catalog.sources {
                do {
                    featured.append(try await fetchRepository(url))
                } catch {
                    featuredFailures += 1
                }
            }

            featuredRepositories = featured

            catalogErrorMessage = featuredFailures > 0
                ? "\\(featuredFailures) featured source(s) failed to load."
                : nil
        } catch {
            catalogErrorMessage = "Unable to load iOS app library: "
                + error.localizedDescription
        }

        let urls = savedURLs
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

                if let existing = repositories.first(
                    where: { $0.url == text }
                ) {
                    refreshed.append(existing)
                }
            }
        }

        repositories = refreshed

        errorMessage = failures > 0
            ? "\\(failures) repository refresh(es) failed."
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

    private func fetchBuiltInCatalog() async throws -> (
        apps: [IOSSourceApp],
        sources: [URL]
    ) {
        let url = URL(
            string: "https://raw.githubusercontent.com/"
                + "konrepo/KhmerInstaller/main/AppLibrary/apps-ios.json"
        )!

        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 30
        )

        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        let (data, response) = try await URLSession.shared.data(
            for: request
        )

        guard let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              data.count <= 1_000_000,
              let root = try JSONSerialization.jsonObject(
                  with: data
              ) as? [String: Any],
              root["schemaVersion"] as? Int == 1,
              (root["platform"] as? String)?.lowercased() == "ios",
              let rawApps = root["apps"] as? [[String: Any]]
        else {
            throw URLError(.cannotParseResponse)
        }

        var apps: [IOSSourceApp] = []

        for raw in rawApps {
            guard let name = raw["name"] as? String,
                  !name.isEmpty,
                  let variants = raw["variants"] as? [[String: Any]]
            else {
                continue
            }

            let appID = raw["id"] as? String ?? name

            let bundleID = raw["bundleIdentifier"] as? String
                ?? "library." + appID

            let developerName: String?
            let developerURL: String?

            if let developer = raw["developer"] as? [String: Any] {
                developerName = developer["name"] as? String
                developerURL = (developer["url"] as? String)
                    ?? (raw["sourceURL"] as? String)
            } else {
                developerName = raw["developer"] as? String
                developerURL = raw["sourceURL"] as? String
            }

            for variant in variants {
                guard let downloadURL = variant["ipaURL"] as? String,
                      let ipaURL = URL(string: downloadURL),
                      ipaURL.scheme?.lowercased() == "https",
                      ipaURL.host != nil
                else {
                    continue
                }

                let variantName = variant["name"] as? String ?? ""

                let displayName: String

                if variants.count > 1 && !variantName.isEmpty {
                    displayName = name + " (" + variantName + ")"
                } else {
                    displayName = name
                }

                apps.append(
                    IOSSourceApp(
                        name: displayName,
                        bundleIdentifier: bundleID,
                        developerName: developerName,
                        developerURL: developerURL,
                        subtitle: raw["source"] as? String,
                        localizedDescription: nil,
                        iconURL: raw["iconURL"] as? String,
                        version: raw["version"] as? String,
                        downloadURL: downloadURL
                    )
                )
            }
        }

        var sources: [URL] = []

        if let entries = root["sources"] as? [[String: Any]] {
            for entry in entries {
                guard let text = entry["url"] as? String,
                      let sourceURL = URL(string: text),
                      sourceURL.scheme?.lowercased() == "https",
                      sourceURL.host != nil
                else {
                    continue
                }

                sources.append(sourceURL)
            }
        }

        guard !apps.isEmpty || !sources.isEmpty else {
            throw URLError(.cannotParseResponse)
        }

        return (apps, sources)
    }

    private func fetchRepository(
        _ url: URL
    ) async throws -> IOSSourceRepository {
        var request = URLRequest(url: url)
        request.timeoutInterval = 30

        request.setValue(
            "application/json",
            forHTTPHeaderField: "Accept"
        )

        let (data, response) = try await URLSession.shared.data(
            for: request
        )

        guard let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              data.count <= 50_000_000,
              let root = try JSONSerialization.jsonObject(
                  with: data
              ) as? [String: Any],
              let name = root["name"] as? String,
              !name.isEmpty,
              let entries = root["apps"] as? [[String: Any]]
        else {
            throw URLError(.cannotParseResponse)
        }

        let apps: [IOSSourceApp] = entries.compactMap { raw in
            guard let name = raw["name"] as? String,
                  let bundleID = raw["bundleIdentifier"] as? String
            else {
                return nil
            }

            // Supports both flat downloadURL entries and
            // AltStore-style versions arrays.
            let versions = raw["versions"] as? [[String: Any]] ?? []

            let versionEntry = versions.first(where: {
                $0["downloadURL"] as? String != nil
            })

            guard let downloadURL =
                    (raw["downloadURL"] as? String)
                    ?? (versionEntry?["downloadURL"] as? String),
                  let ipaURL = URL(string: downloadURL),
                  ipaURL.scheme?.lowercased() == "https",
                  ipaURL.host != nil
            else {
                return nil
            }

            return IOSSourceApp(
                name: name,
                bundleIdentifier: bundleID,
                developerName: raw["developerName"] as? String,
                developerURL:
                    (raw["developerURL"] as? String)
                    ?? (raw["website"] as? String),
                subtitle: raw["subtitle"] as? String,
                localizedDescription:
                    raw["localizedDescription"] as? String,
                iconURL: raw["iconURL"] as? String,
                version: (raw["version"] as? String)
                    ?? (versionEntry?["version"] as? String),
                downloadURL: downloadURL
            )
        }

        guard !apps.isEmpty else {
            throw URLError(.cannotParseResponse)
        }

        return IOSSourceRepository(
            url: url.absoluteString,
            name: name,
            identifier: root["identifier"] as? String,
            iconURL: root["iconURL"] as? String,
            website: root["website"] as? String,
            apps: apps
        )
    }

}
