import SwiftUI
import ZsignC
import UniformTypeIdentifiers

struct IOSSignView: View {

    @EnvironmentObject private var ipaHandoff: IOSIPAHandoff
    @State private var showingIPAImporter = false

    @State private var workspace: IPAWorkspace?
    @State private var selectedIPAName = "No IPA selected"
    @State private var appInfo: [String: Any]?

    @State private var records: [SigningCertificateRecord] = []
    @State private var selectedCertificateID: UUID?
    @State private var certificateError: String?

    @State private var isSigning = false
    @State private var signedIPA: URL?
    @State private var compatibilitySigning = true

    @StateObject private var installation =
        IOSInstallationCoordinator()


    @State private var statusMessage =
        "Select an iOS application to begin."
    @State private var isError = false

    var body: some View {
        Form {
            Section("iOS Application") {
                Button {
                    showingIPAImporter = true
                } label: {
                    Label("Select IPA", systemImage: "doc.badge.plus")
                }
                .disabled(isSigning)

                Text(selectedIPAName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)

                if let appInfo {
                    LabeledContent(
                        "Name",
                        value: appInfo["name"] as? String ?? "Unknown"
                    )

                    LabeledContent(
                        "Bundle ID",
                        value: appInfo["bundleID"] as? String ?? "Unknown"
                    )
                    .textSelection(.enabled)

                    LabeledContent(
                        "Version",
                        value: "\(appInfo["version"] ?? "?") (\(appInfo["build"] ?? "?"))"
                    )
                }
            }

            Section("Signing Certificate") {
                if records.isEmpty {
                    Text("No saved certificates found.")
                        .foregroundStyle(.secondary)

                    NavigationLink("Manage Certificates") {
                        IOSCertificatesView()
                    }
                } else {
                    Picker(
                        "Certificate",
                        selection: $selectedCertificateID
                    ) {
                        Text("Select Certificate")
                            .tag(nil as UUID?)

                        ForEach(records) { record in
                            Text(record.nickname)
                                .tag(Optional(record.id))
                        }
                    }

                    if let record = selectedRecord {
                        Label(
                            "\(1 + record.additionalProfileFilenames.count) saved provisioning profile(s)",
                            systemImage: "doc.text"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)

                        Text("All saved profiles will be checked and matched to the application and its extensions.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let certificateError {
                    Text(certificateError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("iOS IPA Signing") {
                Button {
                    signIPA()
                } label: {
                    if isSigning {
                        ProgressView("Signing iOS IPA...")
                    } else {
                        Label("Sign iOS IPA", systemImage: "signature")
                    }
                }
                .disabled(
                    workspace == nil ||
                    selectedRecord == nil ||
                    isSigning ||
                    installation.isPreparing ||
                    installation.isRunning
                )

                if isSigning {
                    ProgressView()
                }
            }

            if let signedIPA {
                Section("Signed Application") {
                    Label(
                        "Signing completed",
                        systemImage: "checkmark.circle.fill"
                    )
                    .foregroundStyle(.green)

                    Text(signedIPA.lastPathComponent)
                        .font(.caption)
                        .textSelection(.enabled)

                    Button {
                        startInstallation()
                    } label: {
                        if installation.isPreparing {
                            ProgressView("Preparing installation...")
                        } else {
                            Label(
                                "Install on This iPhone",
                                systemImage: "iphone.and.arrow.down"
                            )
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(
                        isSigning ||
                        installation.isPreparing ||
                        installation.isRunning
                    )

                    if installation.downloadCompleted &&
                       installation.handoffOpened {

                        Label(
                            "Download and installation handoff completed",
                            systemImage: "checkmark.circle.fill"
                        )
                        .foregroundStyle(.green)

                    } else if installation.isPreparing ||
                              installation.isRunning {

                        Text(installation.status)
                            .font(.caption)

                        if installation.downloadProgress > 0 {
                            ProgressView(
                                value: installation.downloadProgress
                            )

                            Text(
                                "\(Int(installation.downloadProgress * 100))%"
                            )
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                    }

                    DisclosureGroup("Advanced") {
                        ShareLink(item: signedIPA) {
                            Label(
                                "Export Signed IPA",
                                systemImage: "square.and.arrow.up"
                            )
                        }

                        if installation.isRunning {
                            Button(
                                "Stop Installation Session",
                                role: .destructive
                            ) {
                                installation.stop()
                            }
                        }
                    }

                    if let error = installation.errorMessage {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                }
            }

            Section("Signing Status") {
                HStack(alignment: .top, spacing: 10) {
                    if isSigning {
                        ProgressView()
                    } else {
                        Image(
                            systemName: isError
                                ? "exclamationmark.circle.fill"
                                : "info.circle"
                        )
                        .foregroundStyle(isError ? .red : .secondary)
                    }

                    Text(statusMessage)
                        .font(.subheadline)
                        .textSelection(.enabled)
                }
            }
        }
        .navigationTitle("iOS IPA Signing")
        .task {
            refreshCertificates()
            receivePendingIPA()
        }
        .onChange(of: ipaHandoff.requestID) { _, _ in
            receivePendingIPA()
        }
        .fileImporter(
            isPresented: $showingIPAImporter,
            allowedContentTypes: [
                UTType(filenameExtension: "ipa") ?? .data
            ],
            allowsMultipleSelection: false
        ) { result in
            importIPA(result)
        }
    }

    private func startInstallation() {
        guard let signedIPA,
              let bundleID = appInfo?["bundleID"] as? String,
              let name = appInfo?["name"] as? String,
              let version = appInfo?["version"] as? String else {
            statusMessage = "Missing signed application metadata."
            isError = true
            return
        }

        Task {
            await installation.install(
                ipa: signedIPA,
                bundleID: bundleID,
                name: name,
                version: version
            )
        }
    }

    private var selectedRecord: SigningCertificateRecord? {
        guard let selectedCertificateID else { return nil }

        return records.first {
            $0.id == selectedCertificateID
        }
    }

    private func refreshCertificates() {
        do {
            records = try CertificateVault.shared.loadRecords(for: .ios)
            certificateError = nil

            if let selectedCertificateID,
               !records.contains(where: {
                   $0.id == selectedCertificateID
               }) {
                self.selectedCertificateID = nil
            }
        } catch {
            certificateError = error.localizedDescription
        }
    }

    // Receive an IPA downloaded from Sources.
    // Reuse the existing import and workspace validation.
    private func receivePendingIPA() {
        guard !isSigning,
              let url = ipaHandoff.pendingIPA else {
            return
        }

        importIPA(.success([url]))
        ipaHandoff.clear()
    }

    private func importIPA(
        _ result: Result<[URL], Error>
    ) {
        do {
            let urls = try result.get()
            guard let url = urls.first else { return }

            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            let prepared = try IPAWorkspace.prepare(from: url)

            guard let inspected = KIInspectIPA(
                prepared.sourceIPA.path
            ) as? [String: Any],
            let bundleID = inspected["bundleID"] as? String,
            !bundleID.isEmpty else {
                prepared.cleanup()
                throw IPAWorkspaceError.invalidIPA
            }

            workspace?.cleanup()
            workspace = prepared
            appInfo = inspected
            selectedIPAName = url.lastPathComponent
            signedIPA = nil

            // Release the prior installation session only after
            // its IPA download and installation handoff finished.
            if installation.isRunning &&
               installation.downloadCompleted &&
               installation.handoffOpened {
                installation.stop()
            }

            statusMessage = installation.isRunning
                ? "Previous installation session is still active. Complete or stop it before signing another IPA."
                : "iOS IPA imported successfully."
            isError = false
        } catch {
            statusMessage = "Unable to import IPA: " +
                error.localizedDescription
            isError = true
        }
    }

    private func signIPA() {
        guard !isSigning,
              let workspace,
              let record = selectedRecord else {
            return
        }

        let useCompatibilitySigning = compatibilitySigning

        isSigning = true
        signedIPA = nil
        statusMessage = "Validating credentials and signing iOS application..."
        isError = false

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let output = try IOSSigningCoordinator.sign(
                    workspace: workspace,
                    record: record,
                    compatibilitySigning: useCompatibilitySigning
                )

                DispatchQueue.main.async {
                    self.signedIPA = output
                    statusMessage =
                        "iOS application signed and verified successfully."
                    isError = false
                    isSigning = false
                    workspace.cleanup()
                    self.workspace = nil
                }
            } catch {
                DispatchQueue.main.async {
                    statusMessage = "iOS signing failed: " +
                        error.localizedDescription
                    isError = true
                    isSigning = false
                }
            }
        }
    }
}
