import Foundation

enum IOSHTTPRange: Equatable {
    case absent
    case bounded(start: UInt64, end: UInt64)
    case openEnded(start: UInt64)
    case suffix(UInt64)
    case invalid

    static func parse(_ header: String?) -> IOSHTTPRange {
        guard let header else { return .absent }

        let value = header.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard value.lowercased().hasPrefix("bytes=") else {
            return .invalid
        }

        let specification = value.dropFirst(6)

        // Multiple ranges are deliberately unsupported initially.
        guard !specification.contains(",") else {
            return .invalid
        }

        let parts = specification.split(
            separator: "-",
            maxSplits: 1,
            omittingEmptySubsequences: false
        )

        guard parts.count == 2 else { return .invalid }

        let left = parts[0]
        let right = parts[1]

        if left.isEmpty {
            guard let suffixLength = parseUnsigned(right),
                  suffixLength > 0 else {
                return .invalid
            }

            return .suffix(suffixLength)
        }

        guard let start = parseUnsigned(left) else {
            return .invalid
        }

        if right.isEmpty {
            return .openEnded(start: start)
        }

        guard let end = parseUnsigned(right),
              end >= start else {
            return .invalid
        }

        return .bounded(start: start, end: end)
    }

    func resolve(totalLength: UInt64) -> IOSHTTPRangeResolution {
        switch self {
        case .absent, .invalid:
            // Ignore unsupported or malformed Range headers.
            return .full

        case .bounded(let start, let requestedEnd):
            guard totalLength > 0, start < totalLength else {
                return .unsatisfiable
            }

            let end = min(requestedEnd, totalLength - 1)

            return .partial(
                IOSResolvedByteRange(
                    offset: start,
                    length: end - start + 1
                )
            )

        case .openEnded(let start):
            guard totalLength > 0, start < totalLength else {
                return .unsatisfiable
            }

            return .partial(
                IOSResolvedByteRange(
                    offset: start,
                    length: totalLength - start
                )
            )

        case .suffix(let requestedLength):
            guard totalLength > 0 else {
                return .unsatisfiable
            }

            let length = min(requestedLength, totalLength)

            return .partial(
                IOSResolvedByteRange(
                    offset: totalLength - length,
                    length: length
                )
            )
        }
    }

    private static func parseUnsigned(
        _ value: Substring
    ) -> UInt64? {
        guard !value.isEmpty,
              value.allSatisfy({ $0 >= "0" && $0 <= "9" }) else {
            return nil
        }

        return UInt64(value)
    }
}

struct IOSResolvedByteRange: Equatable {
    let offset: UInt64
    let length: UInt64

    var endInclusive: UInt64 {
        offset + length - 1
    }

    func contentRange(totalLength: UInt64) -> String {
        "bytes \(offset)-\(endInclusive)/\(totalLength)"
    }
}

enum IOSHTTPRangeResolution: Equatable {
    case full
    case partial(IOSResolvedByteRange)
    case unsatisfiable
}

/// Tracks unique bytes delivered across multiple HTTP requests.
struct IOSHTTPRangeProgress {
    private(set) var ranges: [Range<UInt64>] = []

    mutating func record(
        offset: UInt64,
        length: UInt64,
        totalLength: UInt64
    ) -> Double {
        guard totalLength > 0,
              length > 0,
              offset < totalLength else {
            return fraction(totalLength: totalLength)
        }

        let safeLength = min(length, totalLength - offset)
        let newRange = offset..<(offset + safeLength)

        ranges.append(newRange)
        ranges.sort {
            $0.lowerBound < $1.lowerBound
        }

        var merged: [Range<UInt64>] = []

        for range in ranges {
            if let last = merged.last,
               range.lowerBound <= last.upperBound {
                merged[merged.count - 1] =
                    last.lowerBound..<max(
                        last.upperBound,
                        range.upperBound
                    )
            } else {
                merged.append(range)
            }
        }

        ranges = merged

        return fraction(totalLength: totalLength)
    }

    func fraction(totalLength: UInt64) -> Double {
        guard totalLength > 0 else { return 0 }

        let covered = ranges.reduce(UInt64(0)) {
            $0 + ($1.upperBound - $1.lowerBound)
        }

        return min(1, Double(covered) / Double(totalLength))
    }

    func isComplete(totalLength: UInt64) -> Bool {
        totalLength > 0 &&
        ranges.count == 1 &&
        ranges[0] == 0..<totalLength
    }

    mutating func reset() {
        ranges.removeAll()
    }
}
