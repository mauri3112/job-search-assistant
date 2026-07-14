import Darwin
import Foundation

public struct URLCanonicalizer: Sendable {
    private static let trackingNames: Set<String> = [
        "fbclid", "gclid", "dclid", "mc_cid", "mc_eid", "ref", "referrer", "source",
    ]

    public init() {}

    public func canonicalize(_ url: URL, canonicalHint: URL? = nil) -> URL? {
        let selected = canonicalHint.flatMap { isSamePublicHost($0, url) ? $0 : nil } ?? url
        guard var components = URLComponents(url: selected, resolvingAgainstBaseURL: false),
            let scheme = components.scheme?.lowercased(), ["http", "https"].contains(scheme),
            let host = components.host?.lowercased(), !host.isEmpty
        else { return nil }

        components.scheme = scheme
        components.host = host
        components.user = nil
        components.password = nil
        components.fragment = nil
        if (scheme == "https" && components.port == 443) || (scheme == "http" && components.port == 80) {
            components.port = nil
        }
        if components.path.count > 1 {
            while components.path.hasSuffix("/") { components.path.removeLast() }
        }
        components.queryItems = components.queryItems?
            .filter { item in
                let name = item.name.lowercased()
                return !name.hasPrefix("utm_") && !Self.trackingNames.contains(name)
            }
            .sorted {
                if $0.name == $1.name { return ($0.value ?? "") < ($1.value ?? "") }
                return $0.name < $1.name
            }
        if components.queryItems?.isEmpty == true { components.queryItems = nil }
        return components.url
    }

    private func isSamePublicHost(_ candidate: URL, _ original: URL) -> Bool {
        guard candidate.scheme?.lowercased() == "https",
            let candidateHost = candidate.host?.lowercased(),
            let originalHost = original.host?.lowercased()
        else { return false }
        return candidateHost == originalHost || candidateHost.hasSuffix(".\(originalHost)")
            || originalHost.hasSuffix(".\(candidateHost)")
    }
}

public struct PublicURLPolicy: Sendable {
    public init() {}

    public func validate(_ url: URL) throws {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            components.scheme?.lowercased() == "https", components.user == nil, components.password == nil,
            let host = components.host?.lowercased(), !host.isEmpty
        else {
            throw DiscoveryError.insecureURL
        }
        if host == "localhost" || host.hasSuffix(".localhost") || host.hasSuffix(".local")
            || host.hasSuffix(".internal")
        {
            throw DiscoveryError.blockedHost(host)
        }
        if isPrivateIPv4(host) || isBlockedIPv6(host) {
            throw DiscoveryError.blockedHost(host)
        }
    }

    public func validateResolvedAddresses(_ addresses: [String]) throws {
        for address in addresses where isPrivateIPv4(address) || isBlockedIPv6(address.lowercased()) {
            throw DiscoveryError.blockedHost(address)
        }
    }

    public func validateResolvedHost(_ host: String) throws {
        var hints = addrinfo()
        hints.ai_flags = AI_ADDRCONFIG
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        var result: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &result) == 0, let first = result else {
            throw DiscoveryError.extractionFailed("The source host could not be resolved.")
        }
        defer { freeaddrinfo(first) }

        var addresses: [String] = []
        var current: UnsafeMutablePointer<addrinfo>? = first
        while let address = current?.pointee {
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(
                address.ai_addr,
                address.ai_addrlen,
                &buffer,
                socklen_t(buffer.count),
                nil,
                0,
                NI_NUMERICHOST
            ) == 0 {
                let bytes = buffer.prefix { $0 != 0 }.map(UInt8.init(bitPattern:))
                addresses.append(String(decoding: bytes, as: UTF8.self))
            }
            current = address.ai_next
        }
        try validateResolvedAddresses(addresses)
    }

    private func isPrivateIPv4(_ host: String) -> Bool {
        let components = host.split(separator: ".").compactMap { Int($0) }
        guard components.count == 4, components.allSatisfy({ (0...255).contains($0) }) else { return false }
        let a = components[0]
        let b = components[1]
        return a == 0 || a == 10 || a == 127 || (a == 169 && b == 254) || (a == 172 && (16...31).contains(b))
            || (a == 192 && b == 168) || (a == 100 && (64...127).contains(b)) || a >= 224
    }

    private func isBlockedIPv6(_ host: String) -> Bool {
        host == "::" || host == "::1" || host.hasPrefix("fc") || host.hasPrefix("fd") || host.hasPrefix("fe8")
            || host.hasPrefix("fe9") || host.hasPrefix("fea") || host.hasPrefix("feb") || host.hasPrefix("ff")
    }
}
