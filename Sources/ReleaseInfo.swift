import Foundation

struct ReleaseInfo: Equatable {
    let version: String
    let zipURL: URL
    let htmlURL: URL
    let notes: String

    /// Parses a GitHub "releases/latest" JSON payload.
    static func parse(_ data: Data) -> ReleaseInfo? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return parseDict(obj)
    }

    /// Parses a GitHub "releases?per_page=N" JSON array (for the beta channel, includes prereleases).
    static func parseList(_ data: Data) -> ReleaseInfo? {
        guard let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        for obj in arr {
            if (obj["draft"] as? Bool) == true { continue }
            if let info = parseDict(obj) { return info }
        }
        return nil
    }

    static func parseDict(_ obj: [String: Any]) -> ReleaseInfo? {
        guard let tag = obj["tag_name"] as? String,
              let html = obj["html_url"] as? String, let htmlURL = URL(string: html),
              let assets = obj["assets"] as? [[String: Any]] else { return nil }
        let version = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        var zipURL: URL?
        for asset in assets {
            guard let name = asset["name"] as? String,
                  let urlString = asset["browser_download_url"] as? String,
                  let url = URL(string: urlString) else { continue }
            if name == "Snoopy.zip" || (name.hasPrefix("Snoopy-") && name.hasSuffix(".zip")) {
                zipURL = url
                break
            }
        }
        guard let zipURL else { return nil }
        return ReleaseInfo(version: version, zipURL: zipURL, htmlURL: htmlURL, notes: obj["body"] as? String ?? "")
    }

    /// Semantic-ish version comparison: is `a` newer than `b`?
    /// Supports prereleases: "0.3.0-beta.1" < "0.3.0", "0.3.0-beta.2" > "0.3.0-beta.1".
    static func isVersion(_ a: String, newerThan b: String) -> Bool {
        let (an, ap) = splitVersion(a)
        let (bn, bp) = splitVersion(b)
        for i in 0..<max(an.count, bn.count) {
            let x = i < an.count ? an[i] : 0
            let y = i < bn.count ? bn[i] : 0
            if x != y { return x > y }
        }
        if ap.isEmpty && bp.isEmpty { return false }
        if ap.isEmpty { return true }   // a is a release, b is a prerelease
        if bp.isEmpty { return false }  // a is a prerelease, b is a release
        for i in 0..<max(ap.count, bp.count) {
            if i >= ap.count { return false }
            if i >= bp.count { return true }
            let x = ap[i], y = bp[i]
            if let xi = Int(x), let yi = Int(y) {
                if xi != yi { return xi > yi }
            } else if Int(x) != nil {
                return false // numeric identifiers sort before alphanumeric ones
            } else if Int(y) != nil {
                return true
            } else if x != y {
                return x > y
            }
        }
        return false
    }

    private static func splitVersion(_ v: String) -> ([Int], [String]) {
        let parts = v.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let main = parts[0].split(separator: ".").map { Int($0) ?? 0 }
        let pre = parts.count > 1 ? parts[1].split(separator: ".").map(String.init) : []
        return (main, pre)
    }
}
