import Foundation
import Security
import ZsignC

enum IOSProvisioningError: LocalizedError {
    case invalidProfile
    case unsupportedPlatform
    case expiredProfile
    case certificateMismatch

    var errorDescription: String? {
        switch self {
        case .invalidProfile:
            return "The iOS provisioning profile is invalid."
        case .unsupportedPlatform:
            return "The provisioning profile does not support iOS."
        case .expiredProfile:
            return "The iOS provisioning profile has expired."
        case .certificateMismatch:
            return "The signing certificate is not included in this provisioning profile."
        }
    }
}

struct IOSProvisioningInfo {
    let name: String
    let teamID: String
    let applicationIdentifier: String
    let expirationDate: Date
    let certificateCount: Int
    let provisionedDevices: [String]?
    let provisionsAllDevices: Bool
    let entitlements: [String: Any]
}

enum IOSProvisioningValidator {

    static func validateProfile(
        profileData: Data,
        certificate: SecCertificate
    ) throws -> IOSProvisioningInfo {

        guard let plistData = KIExtractProvisioningProfile(profileData),
              let profile = try PropertyListSerialization.propertyList(
                from: plistData,
                options: [],
                format: nil
              ) as? [String: Any] else {
            throw IOSProvisioningError.invalidProfile
        }

        guard let platforms = profile["Platform"] as? [String],
              platforms.contains("iOS") else {
            throw IOSProvisioningError.unsupportedPlatform
        }

        guard let expiration = profile["ExpirationDate"] as? Date,
              expiration > Date() else {
            throw IOSProvisioningError.expiredProfile
        }

        guard let teamIDs = profile["TeamIdentifier"] as? [String],
              let teamID = teamIDs.first,
              !teamID.isEmpty else {
            throw IOSProvisioningError.invalidProfile
        }

        guard let entitlements = profile["Entitlements"] as? [String: Any],
              let applicationIdentifier =
                entitlements["application-identifier"] as? String,
              !applicationIdentifier.isEmpty else {
            throw IOSProvisioningError.invalidProfile
        }

        guard let developerCertificates =
                profile["DeveloperCertificates"] as? [Data],
              !developerCertificates.isEmpty else {
            throw IOSProvisioningError.invalidProfile
        }

        let certificateData =
            SecCertificateCopyData(certificate) as Data

        guard developerCertificates.contains(certificateData) else {
            throw IOSProvisioningError.certificateMismatch
        }

        return IOSProvisioningInfo(
            name: profile["Name"] as? String ?? "Unknown Profile",
            teamID: teamID,
            applicationIdentifier: applicationIdentifier,
            expirationDate: expiration,
            certificateCount: developerCertificates.count,
            provisionedDevices: profile["ProvisionedDevices"] as? [String],
            provisionsAllDevices:
                profile["ProvisionsAllDevices"] as? Bool ?? false,
            entitlements: entitlements
        )
    }
}
