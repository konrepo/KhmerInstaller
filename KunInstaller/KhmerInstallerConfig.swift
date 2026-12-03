import Foundation

enum KhmerInstallerConfig {
    static let appGroupID: String = {
        guard let value = Bundle.main.object(
            forInfoDictionaryKey: "KhmerInstallerAppGroup"
        ) as? String,
        !value.isEmpty,
        !value.contains("$(")
        else {
            fatalError(
                "KhmerInstallerAppGroup is missing or invalid in Info.plist."
            )
        }

        return value
    }()

    static var appGroupUnavailableMessage: String {
        "App Group unavailable (\(appGroupID)). The main KhmerInstaller app " +
        "and its Packet Tunnel extension must be signed with compatible " +
        "provisioning profiles authorizing this same App Group. " +
        "The app can launch without it, but Apple TV installation and " +
        "shared tunnel diagnostics require App Group access."
    }
}
