import Foundation

// KI_IOS_SOURCES
// Models for AltStore-style JSON repositories.

struct IOSSourceRepository: Codable, Identifiable, Hashable {
    var id: String { url }

    let url: String
    let name: String
    let identifier: String?
    let iconURL: String?
    let website: String?
    let apps: [IOSSourceApp]
}

struct IOSSourceApp: Codable, Identifiable, Hashable {
    var id: String { bundleIdentifier + "|" + downloadURL }

    let name: String
    let bundleIdentifier: String
    let developerName: String?
    let developerURL: String?
    let subtitle: String?
    let localizedDescription: String?
    let iconURL: String?
    let version: String?
    let downloadURL: String

    enum CodingKeys: String, CodingKey {
        case name
        case bundleIdentifier
        case developerName
        case developerURL
        case subtitle
        case localizedDescription
        case iconURL
        case version
        case downloadURL
    }
}

struct IOSSourceFeed: Decodable {
    let name: String
    let identifier: String?
    let iconURL: String?
    let website: String?
    let apps: [IOSSourceApp]
}
