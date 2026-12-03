import SwiftUI
import UniformTypeIdentifiers
import Security

struct IOSCertificatesView: View {
    @State private var records: [SigningCertificateRecord] = []

    @State private var p12Data: Data?
    @State private var profileData: Data?

    @State private var p12Filename = "No certificate selected"
    @State private var profileFilename = "No profile selected"

    @State private var password = ""
    @State private var nickname = ""

    @State private var showingCredentialImporter = false
    @State private var importingP12 = false
    @State private var isValidating = false

    @State private var message = ""
    @State private var isError = false

    @State private var certificateToDelete: SigningCertificateRecord?
    @State private var profileToDelete: (
        record: SigningCertificateRecord,
        filename: String
    )?

    var body: some View {
        Form {
            Section("Import iOS Signing Credentials") {
                Button {
                    importingP12 = true
                    showingCredentialImporter = true
                } label: {
                    Label("Choose .p12 Certificate", systemImage: "key")
                }
                .disabled(isValidating)

                Text(p12Filename)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                Button {
                    importingP12 = false
                    showingCredentialImporter = true
                } label: {
                    Label(
                        "Choose Provisioning Profile",
                        systemImage: "doc.badge.gearshape"
                    )
                }
                .disabled(isValidating)

                Text(profileFilename)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                TextField("Nickname (Optional)", text: $nickname)

                SecureField("Certificate Password", text: $password)

                Button {
                    validateAndSave()
                } label: {
                    if isValidating {
                        ProgressView("Validating...")
                    } else {
                        Label(
                            "Validate and Save",
                            systemImage: "checkmark.shield"
                        )
                    }
                }
                .disabled(
                    p12Data == nil ||
                    profileData == nil ||
                    password.isEmpty ||
                    isValidating
                )
            }

            if !message.isEmpty {
                Section("Status") {
                    Text(message)
                        .foregroundStyle(isError ? .red : .secondary)
                        .textSelection(.enabled)
                }
            }

            Section("Saved Certificates") {
                if records.isEmpty {
                    Text("No signing certificates saved yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(records) { record in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(record.nickname)
                                        .font(.headline)

                                    Text(
                                        "\(1 + record.additionalProfileFilenames.count) provisioning profile(s) saved"
                                    )
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                    if let expiry = record.expirationDate {
                                        Text("Expires " + expiry.formatted(
                                            date: .abbreviated,
                                            time: .omitted
                                        ))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    }
                                }

                                Spacer()

                                Button(role: .destructive) {
                                    certificateToDelete = record
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .disabled(isValidating)
                                .accessibilityLabel(
                                    "Delete certificate \(record.nickname)"
                                )
                            }

                            Divider()

                            Label(
                                "Primary provisioning profile (required)",
                                systemImage: "lock.fill"
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)

                            ForEach(
                                record.additionalProfileFilenames,
                                id: \.self
                            ) { filename in
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(filename)
                                            .font(.caption)
                                            .lineLimit(2)

                                        Text("Additional provisioning profile")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    Button(role: .destructive) {
                                        profileToDelete = (
                                            record: record,
                                            filename: filename
                                        )
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .disabled(isValidating)
                                    .accessibilityLabel(
                                        "Delete profile \(filename)"
                                    )
                                }
                            }
                        }
                        .padding(.vertical, 5)
                    }
                }
            }
        }
        .navigationTitle("Certificates")
        .confirmationDialog(
            "Delete Certificate?",
            isPresented: Binding(
                get: { certificateToDelete != nil },
                set: { if !$0 { certificateToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let record = certificateToDelete {
                Button(
                    "Delete \(record.nickname)",
                    role: .destructive
                ) {
                    certificateToDelete = nil
                    deleteCertificate(record)
                }
            }

            Button("Cancel", role: .cancel) {
                certificateToDelete = nil
            }
        } message: {
            Text(
                "This permanently removes the P12 certificate, primary and additional provisioning profiles, and its saved Keychain password."
            )
        }
        .confirmationDialog(
            "Delete Provisioning Profile?",
            isPresented: Binding(
                get: { profileToDelete != nil },
                set: { if !$0 { profileToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let selection = profileToDelete {
                Button("Delete Profile", role: .destructive) {
                    profileToDelete = nil
                    deleteAdditionalProfile(
                        selection.filename,
                        from: selection.record
                    )
                }
            }

            Button("Cancel", role: .cancel) {
                profileToDelete = nil
            }
        } message: {
            Text(
                "Only this additional provisioning profile will be removed. The certificate and other profiles will remain saved."
            )
        }

        // Use the same UIKit copy picker as the tvOS credentials screen.
        // Certificate imports should not require App Group access.
        .sheet(isPresented: $showingCredentialImporter) {
            SigningCredentialDocumentPicker(
                onPick: { urls in
                    let isP12 = importingP12
                    showingCredentialImporter = false
                    loadSelectedFile(.success(urls), isP12: isP12)
                },
                onCancel: {
                    showingCredentialImporter = false
                }
            )
        }
        .task {
            refreshRecords()
        }
        .refreshable {
            refreshRecords()
        }
    }

    private func loadSelectedFile(
        _ result: Result<[URL], Error>,
        isP12: Bool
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

            let data = try Data(contentsOf: url)

            if isP12 {
                p12Data = data
                p12Filename = url.lastPathComponent
            } else {
                profileData = data
                profileFilename = url.lastPathComponent
            }

            message = ""
            isError = false
        } catch {
            message = "Unable to read selected file: " +
                error.localizedDescription
            isError = true
        }
    }

    private func validateAndSave() {
        guard let p12Data, let profileData else { return }

        isValidating = true
        message = "Validating iOS signing credentials..."
        isError = false

        let enteredPassword = password
        let enteredNickname = nickname

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let identity = try SigningCredentialValidator.importIdentity(
                    p12Data: p12Data,
                    password: enteredPassword
                )

                let certificate = try SigningCredentialValidator.certificate(
                    from: identity
                )

                _ = try SigningCredentialValidator.validateCertificateDates(
                    certificate
                )

                try SigningCredentialValidator.validateProfileSignerTrust(
                    profileData: profileData
                )

                let profile = try IOSProvisioningValidator.validateProfile(
                    profileData: profileData,
                    certificate: certificate
                )

                DispatchQueue.main.async {
                    do {
                        _ = try CertificateVault.shared.add(
                            p12Data: p12Data,
                            profileData: profileData,
                            password: enteredPassword,
                            nickname: enteredNickname,
                            expirationDate: profile.expirationDate,
                            platform: .ios
                        )

                        password = ""
                        nickname = ""
                        self.p12Data = nil
                        self.profileData = nil

                        p12Filename = "No certificate selected"
                        profileFilename = "No profile selected"

                        refreshRecords()

                        message =
                            "iOS certificate and provisioning profile validated and saved: " +
                            profile.name
                        isError = false
                    } catch {
                        message = "Unable to save credentials: " +
                            error.localizedDescription
                        isError = true
                    }

                    isValidating = false
                }
            } catch {
                DispatchQueue.main.async {
                    message = "iOS credential validation failed: " +
                        error.localizedDescription
                    isError = true
                    isValidating = false
                }
            }
        }
    }

    private func deleteCertificate(
        _ record: SigningCertificateRecord
    ) {
        do {
            try CertificateVault.shared.delete(record)
            refreshRecords()
            message = "Certificate and associated profiles removed."
            isError = false
        } catch {
            message = "Unable to delete certificate: " +
                error.localizedDescription
            isError = true
        }
    }

    private func deleteAdditionalProfile(
        _ filename: String,
        from record: SigningCertificateRecord
    ) {
        do {
            try CertificateVault.shared.deleteAdditionalProfile(
                filename,
                from: record
            )
            refreshRecords()
            message = "Provisioning profile removed."
            isError = false
        } catch {
            message = "Unable to delete provisioning profile: " +
                error.localizedDescription
            isError = true
        }
    }

    private func refreshRecords() {
        do {
            records = try CertificateVault.shared.loadRecords(for: .ios)
        } catch {
            message = "Unable to load certificates: " +
                error.localizedDescription
            isError = true
        }
    }
}
