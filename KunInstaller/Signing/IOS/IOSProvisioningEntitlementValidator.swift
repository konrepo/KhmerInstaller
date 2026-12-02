import Foundation

enum IOSProvisioningEntitlementError: LocalizedError {
    case invalidApplicationIdentifier
    case applicationIdentifierMismatch(
        expected: String,
        authorized: String
    )
    case teamIdentifierMismatch
    case invalidKeychainGroups
    case unauthorizedKeychainGroup(String)

    var errorDescription: String? {
        switch self {
        case .invalidApplicationIdentifier:
            return "The provisioning profile has an invalid application identifier."

        case .applicationIdentifierMismatch(let expected, let authorized):
            return "Bundle ID \(expected) is not authorized by profile identifier \(authorized)."

        case .teamIdentifierMismatch:
            return "The provisioning profile Team ID is inconsistent."

        case .invalidKeychainGroups:
            return "The provisioning profile contains invalid keychain access groups."

        case .unauthorizedKeychainGroup(let group):
            return "The provisioning profile does not authorize keychain group \(group)."
        }
    }
}

enum IOSProvisioningEntitlementValidator {

    // Validate profile integrity independently of Bundle ID matching.
    static func validateProfileIntegrity(
        profile: IOSProvisioningInfo
    ) throws {
        let teamPrefix = profile.teamID + "."

        guard !profile.teamID.isEmpty,
              profile.applicationIdentifier.hasPrefix(teamPrefix),
              profile.applicationIdentifier.count > teamPrefix.count else {
            throw IOSProvisioningEntitlementError.invalidApplicationIdentifier
        }

        guard let entitlementTeamID =
            profile.entitlements["com.apple.developer.team-identifier"] as? String,
              entitlementTeamID == profile.teamID else {
            throw IOSProvisioningEntitlementError.teamIdentifierMismatch
        }

        let allowedGroups = profile.entitlements[
            "keychain-access-groups"
        ] as? [String] ?? []

        for group in allowedGroups {
            guard !group.isEmpty else {
                throw IOSProvisioningEntitlementError.invalidKeychainGroups
            }
        }
    }

    static func validate(
        profile: IOSProvisioningInfo,
        bundleID: String,
        requestedKeychainGroups: [String] = []
    ) throws {

        guard !bundleID.isEmpty else {
            throw IOSProvisioningEntitlementError.invalidApplicationIdentifier
        }

        let teamPrefix = profile.teamID + "."
        let applicationIdentifier = profile.applicationIdentifier

        guard applicationIdentifier.hasPrefix(teamPrefix) else {
            throw IOSProvisioningEntitlementError.invalidApplicationIdentifier
        }

        let authorizedPattern = String(
            applicationIdentifier.dropFirst(teamPrefix.count)
        )

        let applicationMatches: Bool

        if authorizedPattern == bundleID {
            applicationMatches = true
        } else if authorizedPattern == "*" {
            applicationMatches = true
        } else if authorizedPattern.hasSuffix(".*") {
            let prefix = String(authorizedPattern.dropLast())
            applicationMatches =
                bundleID.hasPrefix(prefix) &&
                bundleID.count > prefix.count
        } else {
            applicationMatches = false
        }

        guard applicationMatches else {
            throw IOSProvisioningEntitlementError.applicationIdentifierMismatch(
                expected: bundleID,
                authorized: applicationIdentifier
            )
        }

        guard let entitlementTeamID =
            profile.entitlements[
                "com.apple.developer.team-identifier"
            ] as? String,
            entitlementTeamID == profile.teamID else {
            throw IOSProvisioningEntitlementError.teamIdentifierMismatch
        }

        let allowedGroups = profile.entitlements[
            "keychain-access-groups"
        ] as? [String] ?? []

        for group in allowedGroups {
            guard !group.isEmpty else {
                throw IOSProvisioningEntitlementError.invalidKeychainGroups
            }
        }

        for requestedGroup in requestedKeychainGroups {
            let authorized = allowedGroups.contains { pattern in
                if pattern == requestedGroup {
                    return true
                }

                guard pattern.hasSuffix("*") else {
                    return false
                }

                let prefix = String(pattern.dropLast())
                return requestedGroup.hasPrefix(prefix)
            }

            guard authorized else {
                throw IOSProvisioningEntitlementError.unauthorizedKeychainGroup(
                    requestedGroup
                )
            }
        }
    }
}
