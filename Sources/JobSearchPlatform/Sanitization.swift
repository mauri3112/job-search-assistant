import Darwin
import Foundation
import SwiftSoup

public enum FilenameSanitizer {
    public static func sanitize(_ input: String, fallback: String = "file", maxLength: Int = 120) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>\0")
            .union(.controlCharacters)
        var value = input.components(separatedBy: invalid).joined(separator: "-")
        value = value.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        value = value.trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        if value == "." || value == ".." || value.isEmpty { value = fallback }
        if value.utf8.count > maxLength {
            var shortened = ""
            for character in value where (shortened + String(character)).utf8.count <= maxLength {
                shortened.append(character)
            }
            value = shortened.trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        }
        return value.isEmpty ? fallback : value
    }
}

public enum PublicURLSanitizer {
    public static func sanitize(_ input: String) -> URL? {
        guard var components = URLComponents(string: input.trimmingCharacters(in: .whitespacesAndNewlines)),
            components.scheme?.lowercased() == "https",
            components.user == nil,
            components.password == nil,
            let host = components.host?.lowercased(),
            !host.isEmpty,
            !isPrivateOrLocal(host.trimmingCharacters(in: CharacterSet(charactersIn: "[]")))
        else { return nil }
        components.fragment = nil
        components.host = host
        if components.port == 443 { components.port = nil }
        return components.url
    }

    private static func isPrivateOrLocal(_ host: String) -> Bool {
        if host == "localhost" || host.hasSuffix(".localhost") || host.hasSuffix(".local") { return true }
        if host == "metadata.google.internal" || host.hasSuffix(".internal") { return true }

        var ipv4 = in_addr()
        if host.withCString({ inet_aton($0, &ipv4) }) != 0 {
            let octets = withUnsafeBytes(of: &ipv4.s_addr) { Array($0) }
            return octets[0] == 0
                || octets[0] == 10
                || octets[0] == 127
                || (octets[0] == 169 && octets[1] == 254)
                || (octets[0] == 172 && (16...31).contains(Int(octets[1])))
                || (octets[0] == 192 && octets[1] == 168)
                || octets[0] >= 224
        }

        var ipv6 = in6_addr()
        if host.withCString({ inet_pton(AF_INET6, $0, &ipv6) }) == 1 {
            let octets = withUnsafeBytes(of: &ipv6) { Array($0) }
            let isUnspecifiedOrLoopback = octets.dropLast().allSatisfy { $0 == 0 }
            let isUniqueLocal = (octets[0] & 0xFE) == 0xFC
            let isLinkLocal = octets[0] == 0xFE && (octets[1] & 0xC0) == 0x80
            let isMulticast = octets[0] == 0xFF
            let isIPv4Mapped =
                octets[0..<10].allSatisfy { $0 == 0 }
                && octets[10] == 0xFF && octets[11] == 0xFF
            if isIPv4Mapped {
                let mapped = Array(octets[12...15])
                return mapped[0] == 0
                    || mapped[0] == 10
                    || mapped[0] == 127
                    || (mapped[0] == 169 && mapped[1] == 254)
                    || (mapped[0] == 172 && (16...31).contains(Int(mapped[1])))
                    || (mapped[0] == 192 && mapped[1] == 168)
                    || mapped[0] >= 224
            }
            return isUnspecifiedOrLoopback || isUniqueLocal || isLinkLocal || isMulticast
        }
        return false
    }
}

public struct HTMLSanitizer: Sendable {
    public init() {}

    public func sanitize(_ html: String, baseURL: URL? = nil) throws -> String {
        let whitelist = try Whitelist.relaxed()
            .removeTags("img")
            .removeAttributes("*", "style", "class", "id")
            .addEnforcedAttribute("a", "rel", "noreferrer noopener nofollow")
        let cleaned = try SwiftSoup.clean(html, baseURL?.absoluteString ?? "", whitelist) ?? ""
        return
            "<!doctype html><html><head><meta charset=\"utf-8\"><meta name=\"referrer\" content=\"no-referrer\"></head><body>\(cleaned)</body></html>"
    }
}

public enum SecretRedactor {
    public static func redact(_ message: String, sensitiveValues: [String] = []) -> String {
        var output = message
        for value in sensitiveValues where !value.isEmpty {
            output = output.replacingOccurrences(of: value, with: "<redacted>")
        }
        output = output.replacingOccurrences(
            of: #"(?i)(authorization\s*[:=]\s*bearer\s+)[^\s,;]+"#,
            with: "$1<redacted>",
            options: .regularExpression
        )
        output = output.replacingOccurrences(
            of: #"\bsk-[A-Za-z0-9_-]{8,}\b"#,
            with: "<redacted>",
            options: .regularExpression
        )
        return output
    }
}
