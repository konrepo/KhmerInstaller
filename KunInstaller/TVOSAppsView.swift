import Foundation
import SwiftUI

struct TVOSAppsView: View {

    let onIPAReady: () -> Void

    @EnvironmentObject private var ipaHandoff: TVOSIPAHandoff

    @State private var catalog: TVOSAppCatalog?
    @StateObject private var sourceStore = TVOSSourceStore()
    @State private var repositoryURL = ""
    @State private var searchText = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @StateObject private var downloader = TVOSAppDownloader()
    @State private var downloadingVariantKey: String?
    @State private var downloadMessage: String?

    var body: some View {
        let apps = visibleApps

        NavigationStack {
            Group {
                    ScrollViewReader { proxy in
                        List {
                            if let downloadMessage {
                                Section {
                                    Text(downloadMessage)
                                        .font(.caption)
                                }
                            }

                            Section("tvOS Apps") {
                                if !apps.isEmpty {
                                    ForEach(apps) { app in
                                        TVOSAppRow(
                                            app: app,
                                            isDownloading: downloader.isDownloading,
                                            downloadingVariantKey: downloadingVariantKey,
                                            progress: downloader.progress,
                                            onDownload: { variant in
                                                Task {
                                                    await downloadIPA(
                                                        variant,
                                                        appID: app.id
                                                    )
                                                }
                                            },
                                            onCancel: {
                                                downloader.cancel()
                                            }
                                        )
                                        .id(app.id)
                                    }
                                } else if isLoading || sourceStore.isLoading {
                                    ProgressView("Loading tvOS Apps...")
                                } else if searchText.trimmingCharacters(
                                    in: .whitespacesAndNewlines
                                ).isEmpty {
                                    Text("No tvOS apps available.")
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("No matching apps.")
                                        .foregroundStyle(.secondary)
                                }

                                if catalog == nil, let errorMessage {
                                    Text(errorMessage)
                                        .font(.caption)
                                        .foregroundStyle(.red)
                                }
                            }

                            Section("Add Repository") {
                                TextField(
                                    "https://example.com/apps.json",
                                    text: $repositoryURL
                                )
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)

                                Button {
                                    Task {
                                        await sourceStore.addRepository(
                                            repositoryURL
                                        )

                                        if sourceStore.errorMessage == nil {
                                            repositoryURL = ""
                                        }
                                    }
                                } label: {
                                    Label(
                                        "Add Repository",
                                        systemImage: "plus.circle"
                                    )
                                }
                                .disabled(
                                    repositoryURL.trimmingCharacters(
                                        in: .whitespacesAndNewlines
                                    ).isEmpty || sourceStore.isLoading
                                )
                            }

                            Section("Repositories") {
                                if sourceStore.repositories.isEmpty {
                                    Text("No repositories added yet.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                } else {
                                    ForEach(sourceStore.repositories) { repository in
                                        NavigationLink {
                                            TVOSSourceAppsView(
                                                repository: repository,
                                                onIPAReady: onIPAReady
                                            )
                                                .environmentObject(ipaHandoff)
                                        } label: {
                                            VStack(alignment: .leading, spacing: 4) {
                                            Text(repository.name)
                                                .font(.headline)

                                            Text(repository.url)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(2)

                                            Text("\(repository.apps.count) apps")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                        }
                                        .swipeActions {
                                            Button("Remove", role: .destructive) {
                                                sourceStore.removeRepository(
                                                    repository
                                                )
                                            }
                                            .disabled(sourceStore.isLoading)
                                        }
                                    }

                                    Button {
                                        Task {
                                            await sourceStore.refreshAll()
                                        }
                                    } label: {
                                        Label(
                                            "Refresh Repositories",
                                            systemImage: "arrow.clockwise"
                                        )
                                    }
                                    .disabled(sourceStore.isLoading)
                                }

                                if sourceStore.isLoading {
                                    ProgressView("Loading repositories...")
                                }

                                if let error = sourceStore.errorMessage {
                                    Text(error)
                                        .font(.caption)
                                        .foregroundStyle(.red)
                                }
                            }

                            Section {
                                (Text("Disclaimer:")
                                    .bold()
                                    .foregroundColor(.red)
                                + Text(" KhmerInstaller does not host, distribute, maintain, or endorse third-party applications or repositories. Download links and GitHub repositories are provided for reference only. Users are solely responsible for the repositories they add and the applications they download or install. KhmerInstaller is not responsible for the content, security, or reliability of third-party sources. All rights belong to their respective developers.")
                                    .foregroundColor(.secondary))
                                    .font(.system(size: 9))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                            }
                        }
                        .onChange(of: downloadingVariantKey) { _, key in
                            guard let key else { return }

                            let appID = String(
                                key.split(separator: ":").first ?? ""
                            )

                            proxy.scrollTo(appID, anchor: .center)
                        }
                    }
            }
            .navigationTitle("tvOS Apps")
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search apps"
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await loadCatalog() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(isLoading)
                }
            }
            .task {
                await loadCatalog()
            }
        }
    }

    private var visibleApps: [TVOSCatalogApp] {
        let query = searchText.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        let builtIn = catalog?.apps ?? []

        var seenURLs = Set(
            builtIn.flatMap {
                $0.variants.map {
                    $0.ipaURL.absoluteString
                }
            }
        )

        var apps = builtIn.filter { app in
            matchesTVOSSearch(
                query,
                fields: [
                    app.name,
                    app.id,
                    app.developer?.name ?? ""
                ] + app.variants.map { $0.name }
            )
        }

        for repository in sourceStore.repositories {
            for app in repository.apps {
                guard let url = tvOSRepositoryHTTPSURL(
                    app.downloadURL
                ),
                seenURLs.insert(url.absoluteString).inserted
                else {
                    continue
                }

                guard matchesTVOSSearch(
                    query,
                    fields: [
                        app.name,
                        app.bundleIdentifier,
                        app.developerName ?? ""
                    ]
                ) else {
                    continue
                }

                let stableID = "repository-" +
                    Data(app.id.utf8).base64EncodedString()

                let developer = app.developerName.map {
                    TVOSAppDeveloper(
                        name: $0,
                        url: tvOSRepositoryHTTPSURL(
                            app.developerURL
                        )
                    )
                }

                apps.append(
                    TVOSCatalogApp(
                        id: stableID,
                        name: app.name,
                        developer: developer,
                        description: app.localizedDescription,
                        version: app.version ?? "",
                        category: "Repository",
                        source: repository.name,
                        sourceURL: tvOSRepositoryHTTPSURL(
                            repository.url
                        ),
                        iconURL: tvOSRepositoryHTTPSURL(
                            app.iconURL
                        ),
                        variants: [
                            TVOSAppVariant(
                                id: "download",
                                name: app.name,
                                fileName: "Application.ipa",
                                ipaURL: url
                            )
                        ]
                    )
                )
            }
        }

        return apps.sorted {
            $0.name.localizedStandardCompare($1.name)
                == .orderedAscending
        }
    }

    @MainActor
    private func downloadIPA(
        _ variant: TVOSAppVariant,
        appID: String
    ) async {
        guard !downloader.isDownloading else { return }

        downloadingVariantKey = appID + ":" + variant.id
        downloadMessage = nil

        do {
            let url = try await downloader.download(variant: variant)

            guard ipaHandoff.prepare(url) else {
                // Only remove the file returned by this download.
                // Never touch signed IPA storage.
                let directory = FileManager.default.temporaryDirectory
                    .appendingPathComponent(
                        "KhmerInstaller-AppLibrary",
                        isDirectory: true
                    )
                    .standardizedFileURL

                let normalized = url.standardizedFileURL

                if normalized.deletingLastPathComponent() == directory,
                   normalized.pathExtension.lowercased() == "ipa",
                   UUID(
                       uuidString: normalized
                           .deletingPathExtension()
                           .lastPathComponent
                   ) != nil {
                    try? FileManager.default.removeItem(at: normalized)
                }

                throw TVOSDownloadError.invalidIPA
            }

            downloadMessage = "IPA downloaded. Opening Installer..."
            onIPAReady()
        } catch is CancellationError {
            downloadMessage = "Download canceled."
        } catch {
            downloadMessage = error.localizedDescription
        }

        downloadingVariantKey = nil
    }

    @MainActor
    private func loadCatalog() async {
        guard !isLoading else { return }

        isLoading = true
        errorMessage = nil

        defer { isLoading = false }

        do {
            catalog = try await TVOSCatalogService.load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}


private struct TVOSSourceAppsView: View {
    @EnvironmentObject private var ipaHandoff: TVOSIPAHandoff
    @StateObject private var downloader = TVOSAppDownloader()
    @State private var downloadingAppID: String?
    @State private var searchText = ""
    @State private var downloadError: String?

    let repository: IOSSourceRepository
    let onIPAReady: () -> Void

    var body: some View {
        let query = searchText.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        let filteredApps = repository.apps.filter { app in
            matchesTVOSSearch(
                query,
                fields: [
                    app.name,
                    app.bundleIdentifier,
                    app.developerName ?? ""
                ]
            )
        }

        List(filteredApps) { app in
            VStack(alignment: .leading, spacing: 5) {
                Text(app.name)
                    .font(.headline)

                Text(app.bundleIdentifier)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let version = app.version {
                    Text("Version \(version)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                if let description = app.localizedDescription {
                    Text(description)
                        .font(.caption)
                        .lineLimit(3)
                }

                Button {
                    Task {
                        await downloadApp(app)
                    }
                } label: {
                    Label(
                        downloadingAppID == app.id
                            ? "Downloading..."
                            : "Download IPA",
                        systemImage: "arrow.down.circle"
                    )
                }
                .disabled(downloader.isDownloading)

                if downloadingAppID == app.id &&
                    downloader.isDownloading {

                    ProgressView(value: downloader.progress)

                    Text(
                        "\(Int(downloader.progress * 100))%"
                    )
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                    Button("Cancel Download", role: .destructive) {
                        downloader.cancel()
                    }
                }
            }
            .padding(.vertical, 5)
        }
        .overlay {
            if filteredApps.isEmpty && !query.isEmpty {
                Text("No matching apps.")
                    .foregroundStyle(.secondary)
                    .allowsHitTesting(false)
            }
        }
        .navigationTitle(repository.name)
        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Search apps"
        )
        .alert(
            "Download Error",
            isPresented: Binding(
                get: { downloadError != nil },
                set: { if !$0 { downloadError = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                downloadError = nil
            }
        } message: {
            Text(downloadError ?? "")
        }
    }

    @MainActor
    private func downloadApp(_ app: IOSSourceApp) async {
        guard !downloader.isDownloading,
              downloadingAppID == nil else {
            return
        }

        guard let url = URL(string: app.downloadURL),
              url.scheme?.lowercased() == "https",
              url.host != nil else {
            downloadError = "Invalid HTTPS download URL."
            return
        }

        downloadingAppID = app.id
        downloadError = nil

        defer {
            downloadingAppID = nil
        }

        let variant = TVOSAppVariant(
            id: app.id,
            name: app.name,
            fileName: "Application.ipa",
            ipaURL: url
        )

        do {
            let downloadedURL = try await downloader.download(
                variant: variant
            )

            guard ipaHandoff.prepare(downloadedURL) else {
                try? FileManager.default.removeItem(
                    at: downloadedURL
                )
                throw TVOSDownloadError.invalidIPA
            }

            onIPAReady()
        } catch is CancellationError {
            // User canceled the download.
        } catch {
            downloadError = error.localizedDescription
        }
    }
}


private func matchesTVOSSearch(
    _ query: String,
    fields: [String]
) -> Bool {
    query.isEmpty || fields.contains {
        $0.localizedStandardContains(query)
    }
}

private func tvOSRepositoryHTTPSURL(
    _ text: String?
) -> URL? {
    guard let text,
          let url = URL(string: text),
          url.scheme?.lowercased() == "https",
          url.host != nil else {
        return nil
    }

    return url
}
