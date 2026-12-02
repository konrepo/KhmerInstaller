import Foundation

enum IOSProfileMatcher {

    struct Profile {
        let teamID: String
        let applicationIdentifier: String
    }

    enum MatchError: Error {
        case noMatch
        case ambiguous
    }

    static func selectProfile(
        profiles: [Profile],
        bundleID: String,
    ) throws -> Int {

        guard !bundleID.isEmpty, !profiles.isEmpty else {
            throw MatchError.noMatch
        }

        let exact = profiles.indices.filter { index in
            let profile = profiles[index]
            return profile.applicationIdentifier ==
                profile.teamID + "." + bundleID
        }

        if exact.count == 1 {
            return exact[0]
        }

        guard exact.isEmpty else {
            throw MatchError.ambiguous
        }

        var candidates: [(index: Int, specificity: Int)] = []

        for index in profiles.indices {
            let profile = profiles[index]
            let prefix = profile.teamID + "."

            guard profile.applicationIdentifier.hasPrefix(prefix) else {
                continue
            }

            let pattern = String(
                profile.applicationIdentifier.dropFirst(prefix.count)
            )

            let allowedPrefix: String

            if pattern == "*" {
                allowedPrefix = ""
            } else if pattern.hasSuffix(".*") {
                allowedPrefix = String(pattern.dropLast())
            } else {
                continue
            }

            guard bundleID.hasPrefix(allowedPrefix),
                  bundleID.count > allowedPrefix.count else {
                continue
            }

            candidates.append((index, allowedPrefix.count))
        }

        guard let specificity = candidates.map(\.specificity).max() else {
            throw MatchError.noMatch
        }

        let best = candidates.filter {
            $0.specificity == specificity
        }

        guard best.count == 1 else {
            throw MatchError.ambiguous
        }

        return best[0].index
    }
}
