import Foundation

/// Tidies what a person types into the address field.
enum ServerAddress {
    /// The address as a base URL with trailing slashes dropped, or nil when it is not a
    /// complete `http://` or `https://` address.
    static func parse(_ text: String) -> URL? {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard let url = URL(string: trimmed),
            let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
            let host = url.host(), !host.isEmpty
        else { return nil }
        return url
    }
}
