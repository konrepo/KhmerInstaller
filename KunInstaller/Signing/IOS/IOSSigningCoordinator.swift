import Foundation
import Zsign
import ZsignC

enum IOSSigningError: LocalizedError {
    case invalidCredentials
    case unsupportedAppPlatform
    case unsupportedComponent
    case noMatchingProfile(String, [String])
    case duplicateProfile
    case teamMismatch
    case signingFailed
    case signatureVerificationFailed
    case packagingFailed

    var errorDescription: String? {
        switch self {
        case .invalidCredentials:
            return "The selected iOS signing credentials are invalid."
        case .unsupportedAppPlatform:
            return "The selected IPA is not an iOS application."
        case .unsupportedComponent:
            return "An unsupported or invalid application component was found."
        case .noMatchingProfile(let bundleID, let available):
            return "No compatible iOS provisioning profile matches \(bundleID). Available profiles: " + available.joined(separator: ", ")
        case .duplicateProfile:
            return "Multiple provisioning profiles match the same application component."
        case .teamMismatch:
            return "The selected provisioning profiles belong to different teams."
        case .signingFailed:
            return "Zsign failed to sign the iOS application."
        case .signatureVerificationFailed:
            return "The signed application failed signature verification."
        case .packagingFailed:
            return "Unable to package or verify the signed iOS IPA."
        }
    }
}

struct IOSSigningCoordinator {

    private struct ValidatedProfile {
        let url: URL
        let info: IOSProvisioningInfo
    }

    private static func loadProfiles(
        record: SigningCertificateRecord,
        certificate: SecCertificate
    ) throws -> [ValidatedProfile] {

        let vault = CertificateVault.shared
        let filenames = [record.profileFilename]
            + record.additionalProfileFilenames

        guard !filenames.isEmpty,
              Set(filenames).count == filenames.count else {
            throw IOSSigningError.invalidCredentials
        }

        var profiles: [ValidatedProfile] = []
        var identifiers = Set<String>()
        var expectedTeamID: String?

        for filename in filenames {
            let url = vault.fileURL(for: filename)
            let data = try Data(contentsOf: url)

            // Verify CMS signature integrity and signer trust.
            try SigningCredentialValidator.validateProfileSignerTrust(
                profileData: data
            )

            let info = try IOSProvisioningValidator.validateProfile(
                profileData: data,
                certificate: certificate
            )

            if let expectedTeamID {
                guard info.teamID == expectedTeamID else {
                    throw IOSSigningError.teamMismatch
                }
            } else {
                expectedTeamID = info.teamID
            }

            guard identifiers.insert(info.applicationIdentifier).inserted else {
                throw IOSSigningError.duplicateProfile
            }

            profiles.append(
                ValidatedProfile(url: url, info: info)
            )
        }

        return profiles
    }

    private static func selectProfile(
        profiles: [ValidatedProfile],
        bundleID: String,
    ) throws -> Int {

        let matcherProfiles = profiles.map {
            IOSProfileMatcher.Profile(
                teamID: $0.info.teamID,
                applicationIdentifier: $0.info.applicationIdentifier
            )
        }

        do {
            return try IOSProfileMatcher.selectProfile(
                profiles: matcherProfiles,
                bundleID: bundleID,
            )
        } catch IOSProfileMatcher.MatchError.noMatch {
            let available = profiles.map {
                "\($0.info.applicationIdentifier) [Team \($0.info.teamID)]"
            }

            throw IOSSigningError.noMatchingProfile(
                bundleID,
                available
            )
        } catch IOSProfileMatcher.MatchError.ambiguous {
            throw IOSSigningError.duplicateProfile
        }
    }

    private static func validateComponents(
        appURL: URL,
        profiles: [ValidatedProfile]
    ) throws -> [URL] {

        let fm = FileManager.default
        var components = [appURL]

        guard let enumerator = fm.enumerator(
            at: appURL,
            includingPropertiesForKeys: [
                .isDirectoryKey,
                .isSymbolicLinkKey
            ],
            options: []
        ) else {
            throw IPAWorkspaceError.invalidIPA
        }

        for case let candidate as URL in enumerator {
            let ext = candidate.pathExtension.lowercased()

            guard ext == "appex" || ext == "app" else {
                continue
            }

            let values = try candidate.resourceValues(
                forKeys: [.isDirectoryKey, .isSymbolicLinkKey]
            )

            guard values.isDirectory == true,
                  values.isSymbolicLink != true else {
                throw IOSSigningError.unsupportedComponent
            }

            components.append(candidate)
        }

        for component in components {
            let infoURL = component.appendingPathComponent("Info.plist")
            let data = try Data(contentsOf: infoURL)

            guard let info = try PropertyListSerialization.propertyList(
                from: data,
                options: [],
                format: nil
            ) as? [String: Any],
            let bundleID = info["CFBundleIdentifier"] as? String,
            !bundleID.isEmpty else {
                throw IPAWorkspaceError.invalidIPA
            }

let profileIndex = try selectProfile(
                profiles: profiles,
                bundleID: bundleID
            )

            let selectedProfile = profiles[profileIndex]

            try IOSProvisioningEntitlementValidator.validate(
                profile: selectedProfile.info,
                bundleID: bundleID
            )
        }

        return components
    }

    static func sign(
        workspace: IPAWorkspace,
        record: SigningCertificateRecord
    ) throws -> URL {

        let vault = CertificateVault.shared
        let p12URL = vault.fileURL(for: record.p12Filename)
        let password = try vault.password(for: record)

        guard FileManager.default.fileExists(atPath: p12URL.path) else {
            throw IOSSigningError.invalidCredentials
        }

        let p12Data = try Data(contentsOf: p12URL)
        let identity = try SigningCredentialValidator.importIdentity(
            p12Data: p12Data,
            password: password
        )

        let certificate = try SigningCredentialValidator.certificate(
            from: identity
        )

        _ = try SigningCredentialValidator.validateCertificateDates(
            certificate
        )

        let profiles = try loadProfiles(
            record: record,
            certificate: certificate
        )

        let appURL = try workspace.extractAndVerify()

        let infoURL = appURL.appendingPathComponent("Info.plist")
        let infoData = try Data(contentsOf: infoURL)

        guard let appInfo = try PropertyListSerialization.propertyList(
            from: infoData,
            options: [],
            format: nil
        ) as? [String: Any],
        let platforms = appInfo["CFBundleSupportedPlatforms"] as? [String],
        platforms.contains("iPhoneOS") else {
            throw IOSSigningError.unsupportedAppPlatform
        }

        _ = try validateComponents(
            appURL: appURL,
            profiles: profiles
        )

        let success = Zsign.signIOSWithProfiles(
            appPath: appURL.path,
            provisionPaths: profiles.map { $0.url.path },
            p12Path: p12URL.path,
            p12Password: password
        )

        guard success else {
            throw IOSSigningError.signingFailed
        }

        guard MachOSignatureVerifier.verifyMainExecutable(in: appURL),
              MachOSignatureVerifier.verifyNestedCode(in: appURL) else {
            throw IOSSigningError.signatureVerificationFailed
        }

        let packaged = workspace.directory.appendingPathComponent(
            "Signed-iOS.ipa"
        )

        guard KIPackageIPA(
            workspace.directory.appendingPathComponent(
                "Extracted",
                isDirectory: true
            ).path,
            packaged.path
        ) else {
            throw IOSSigningError.packagingFailed
        }

        guard let metadata = KIInspectIPA(packaged.path) as? [String: Any],
              let bundleID = metadata["bundleID"] as? String,
              bundleID == appInfo["CFBundleIdentifier"] as? String else {
            throw IOSSigningError.packagingFailed
        }

        let outputDirectory = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0].appendingPathComponent(
            "KhmerInstaller/SignedIOS",
            isDirectory: true
        )

        try FileManager.default.createDirectory(
            at: outputDirectory,
            withIntermediateDirectories: true
        )

        let destination = outputDirectory.appendingPathComponent(
            UUID().uuidString + ".ipa"
        )

        try FileManager.default.moveItem(
            at: packaged,
            to: destination
        )

        return destination
    }
}
