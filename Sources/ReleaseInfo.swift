import Foundation

struct ReleaseInfo: Equatable {
    let version: String
    let zipURL: URL
    let htmlURL: URL
    let notes: String

    /// Parses a GitHub "releases/latest" JSON payload.
    static func parse(_ data: Data) -> ReleaseInfo? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = obj["tag_name"] as? String,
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

    /// Numeric dotted-version comparison: is `a` newer than `b`?
    static func isVersion(_ a: String, newerThan b: String) -> Bool {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}
