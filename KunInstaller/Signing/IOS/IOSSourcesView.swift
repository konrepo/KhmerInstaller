import SwiftUI

struct IOSSourcesView: View {

    @EnvironmentObject private var ipaHandoff: IOSIPAHandoff
    @StateObject private var store = IOSSourceStore()
    @State private var repositoryURL = ""
    @StateObject private var downloader = IOSSourceDownloader()
    @State private var downloadingAppID: String?
    @State private var searchText = ""

    var body: some View {
        let allApps = store.allApps
        let filteredApps = filterIOSSourceApps(
            allApps, query: searchText
        )

        Form {
            Section("iOS Apps") {
                if allApps.isEmpty {
                    Text(store.isLoading
                         ? "Loading apps..."
                         : "No apps available.")
                        .foregroundStyle(.secondary)
                } else if filteredApps.isEmpty {
                    Text("No matching apps.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(filteredApps) { app in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .top, spacing: 14) {
                                AsyncImage(
                                    url: app.iconURL.flatMap {
                                        URL(string: $0)
                                    }
                                ) { phase in
                                    if let image = phase.image {
                                        image
                                            .resizable()
                                            .scaledToFit()
                                    } else if phase.error != nil {
                                        Image(systemName: "iphone")
                                            .foregroundStyle(.secondary)
                                    } else {
                                        ProgressView()
                                            .controlSize(.mini)
                                    }
                                }
                                .frame(width: 100, height: 60)
                                .background(.quaternary)
                                .clipShape(
                                    RoundedRectangle(cornerRadius: 10)
                                )

                                VStack(alignment: .leading, spacing: 6) {
                                    Text(app.name)
                                        .font(.headline)

                                    if let version = app.version {
                                        Text("Version " + version)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }

                                    if let developer = app.developerName,
                                       !developer.isEmpty {
                                        if let link = app.developerURL,
                                           let url = URL(string: link),
                                           url.scheme?.lowercased() == "https",
                                           url.host != nil {
                                            Link(developer, destination: url)
                                                .font(.caption)
                                                .foregroundStyle(.blue)
                                        } else {
                                            Text(developer)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }

                                Spacer(minLength: 0)
                            }

                            HStack(spacing: 8) {
                                Spacer(minLength: 4)

                                Button {
                                    guard !downloader.isDownloading else {
                                        return
                                    }

                                    downloadingAppID = app.id

                                    Task {
                                        let url = await downloader.download(app)

                                        downloadingAppID = nil

                                        if let url {
                                            ipaHandoff.selectIPA(url)
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "arrow.down.circle")

                                        Text(
                                            downloadingAppID == app.id
                                                && downloader.isDownloading
                                                ? "Downloading..."
                                                : "Download"
                                        )
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.blue)
                                    .fixedSize(
                                        horizontal: true,
                                        vertical: false
                                    )
                                }
                                .buttonStyle(.borderless)
                                .disabled(downloader.isDownloading)
                            }
                            .padding(.leading, 114)

                            if downloadingAppID == app.id
                                && downloader.isDownloading {
                                ProgressView(value: downloader.progress)
                                    .padding(.leading, 114)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 6)
                    }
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
                    let input = repositoryURL
                    Task {
                        await store.addRepository(input)
                        if store.errorMessage == nil {
                            repositoryURL = ""
                        }
                    }
                } label: {
                    Label("Add Repository", systemImage: "plus.circle")
                }
                .disabled(
                    repositoryURL.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    ).isEmpty || store.isLoading
                )
            }

            Section("Repositories") {
                if store.repositories.isEmpty {
                    Text("No repositories added yet")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.repositories) { repository in
                        NavigationLink {
                            IOSSourceAppsView(repository: repository)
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
                                store.removeRepository(repository)
                            }
                        }
                    }
                }
            }

            if store.isLoading {
                Section {
                    ProgressView("Loading repositories...")
                }
            }

            if let catalogError = store.catalogErrorMessage {
                Section {
                    Text(catalogError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            if let error = store.errorMessage {
                Section {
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
        .alert(
            "Download Error",
            isPresented: Binding(
                get: { downloader.errorMessage != nil },
                set: {
                    if !$0 {
                        downloader.errorMessage = nil
                    }
                }
            )
        ) {
            Button("OK", role: .cancel) {
                downloader.errorMessage = nil
            }
        } message: {
            Text(downloader.errorMessage ?? "")
        }
        .navigationTitle("Sources")
        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Search apps"
        )
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await store.refreshAll() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(store.isLoading)
            }
        }
    }
}

private struct IOSSourceAppsView: View {

    @EnvironmentObject private var ipaHandoff: IOSIPAHandoff
    @StateObject private var downloader = IOSSourceDownloader()
    @State private var downloadingAppID: String?
    @State private var searchText = ""

    let repository: IOSSourceRepository

    var body: some View {
        let filteredApps = filterIOSSourceApps(
            repository.apps, query: searchText
        )

        List(filteredApps) { app in
            VStack(alignment: .leading, spacing: 5) {
                Text(app.name)
                    .font(.headline)

                if let subtitle = app.subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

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
                    guard !downloader.isDownloading else { return }

                    downloadingAppID = app.id

                    Task {
                        let downloadedURL = await downloader.download(app)

                        downloadingAppID = nil

                        if let downloadedURL {
                            ipaHandoff.selectIPA(downloadedURL)
                        }
                    }
                } label: {
                    if downloadingAppID == app.id {
                        Label("Downloading...", systemImage: "arrow.down.circle")
                    } else {
                        Label("Download IPA", systemImage: "arrow.down.circle")
                    }
                }
                .disabled(downloader.isDownloading)

                if downloadingAppID == app.id &&
                    downloader.isDownloading {
                    ProgressView("Downloading IPA...")
                }

            }
            .padding(.vertical, 5)
        }
        .overlay {
            if filteredApps.isEmpty && !searchText.isEmpty {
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
                get: { downloader.errorMessage != nil },
                set: { if !$0 { downloader.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                downloader.errorMessage = nil
            }
        } message: {
            Text(downloader.errorMessage ?? "")
        }
    }
}


private func filterIOSSourceApps(
    _ apps: [IOSSourceApp],
    query: String
) -> [IOSSourceApp] {
    let text = query.trimmingCharacters(
        in: .whitespacesAndNewlines
    )

    guard !text.isEmpty else { return apps }

    return apps.filter { app in
        app.name.localizedStandardContains(text)
            || app.bundleIdentifier.localizedStandardContains(text)
            || (app.developerName ?? "").localizedStandardContains(text)
    }
}
