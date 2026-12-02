import Foundation

enum IOSInstallationManifestError: LocalizedError {
    case invalidInput
    case networkError(String)
    case invalidResponse
    case invalidHTTPStatus(Int)
    case invalidPropertyList
    case invalidManifest
    case metadataMismatch
    case payloadURLMismatch

    var errorDescription: String? {
        switch self {
        case .invalidInput:
            return "Installation manifest input is invalid."
        case .networkError(let detail):
            return "Manifest request failed: \(detail)"
        case .invalidResponse:
            return "Manifest service returned an invalid response."
        case .invalidHTTPStatus(let status):
            return "Manifest service returned HTTP \(status)."
        case .invalidPropertyList:
            return "Manifest response is not a valid property list."
        case .invalidManifest:
            return "Manifest does not contain a valid installation item."
        case .metadataMismatch:
            return "Manifest application metadata does not match the signed IPA."
        case .payloadURLMismatch:
            return "Manifest payload URL does not match the local IPA server."
        }
    }
}

struct IOSInstallationManifest {

    private static let serviceURL: URL = {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.palera.in"
        components.path = "/genPlist"
        return components.url!
    }()

    let data: Data

    let installationURL: URL

    static func generate(
        bundleID: String,
        name: String,
        version: String,
        fetchURL: URL
    ) async throws -> IOSInstallationManifest {

        guard !bundleID.isEmpty,
              !name.isEmpty,
              !version.isEmpty,
              fetchURL.scheme == "http",
              fetchURL.host == "127.0.0.1" else {
            throw IOSInstallationManifestError.invalidInput
        }

        guard var components = URLComponents(
            url: serviceURL,
            resolvingAgainstBaseURL: false
        ) else {
            throw IOSInstallationManifestError.invalidInput
        }

        components.queryItems = [
            URLQueryItem(name: "bundleid", value: bundleID),
            URLQueryItem(name: "name", value: name),
            URLQueryItem(name: "version", value: version),
            URLQueryItem(name: "fetchurl", value: fetchURL.absoluteString)
        ]

        guard let requestURL = components.url else {
            throw IOSInstallationManifestError.invalidInput
        }

        var request = URLRequest(url: requestURL)
        request.httpMethod = "GET"
        request.timeoutInterval = 20
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let responseData: Data
        let response: URLResponse

        do {
            (responseData, response) = try await URLSession.shared.data(
                for: request
            )
        } catch {
            throw IOSInstallationManifestError.networkError(
                error.localizedDescription
            )
        }

        guard let http = response as? HTTPURLResponse else {
            throw IOSInstallationManifestError.invalidResponse
        }

        guard http.statusCode == 200 else {
            throw IOSInstallationManifestError.invalidHTTPStatus(
                http.statusCode
            )
        }

        let plist: [String: Any]

        do {
            guard let parsed = try PropertyListSerialization.propertyList(
                from: responseData,
                options: [],
                format: nil
            ) as? [String: Any] else {
                throw IOSInstallationManifestError.invalidPropertyList
            }

            plist = parsed
        } catch let error as IOSInstallationManifestError {
            throw error
        } catch {
            throw IOSInstallationManifestError.invalidPropertyList
        }

        guard let items = plist["items"] as? [[String: Any]],
              items.count == 1,
              let item = items.first,
              let assets = item["assets"] as? [[String: Any]],
              let metadata = item["metadata"] as? [String: Any],
              let payload = assets.first(where: {
                  $0["kind"] as? String == "software-package"
              }),
              let payloadString = payload["url"] as? String,
              let returnedURL = URL(string: payloadString) else {
            throw IOSInstallationManifestError.invalidManifest
        }

        guard metadata["bundle-identifier"] as? String == bundleID,
              metadata["bundle-version"] as? String == version,
              metadata["title"] as? String == name else {
            throw IOSInstallationManifestError.metadataMismatch
        }

        guard returnedURL.absoluteString == fetchURL.absoluteString else {
            throw IOSInstallationManifestError.payloadURLMismatch
        }

        guard var installationComponents = URLComponents(
            string: "itms-services://"
        ) else {
            throw IOSInstallationManifestError.invalidInput
        }

        installationComponents.queryItems = [
            URLQueryItem(name: "action", value: "download-manifest"),
            URLQueryItem(name: "url", value: requestURL.absoluteString)
        ]

        guard let installationURL = installationComponents.url else {
            throw IOSInstallationManifestError.invalidInput
        }

        return IOSInstallationManifest(
            data: responseData,
            installationURL: installationURL
        )
    }
}
