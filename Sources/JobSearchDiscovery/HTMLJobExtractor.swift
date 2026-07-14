import Foundation
import SwiftSoup

public struct CareerPageLinkDiscoverer: Sendable {
    private static let positiveTerms = ["job", "career", "position", "vacancy", "opening", "stelle", "karriere"]
    private static let negativeTerms = [
        "login", "sign-in", "privacy", "cookie", "imprint", "legal", "account", "newsletter",
    ]
    private let canonicalizer = URLCanonicalizer()

    public init() {}

    public func discoverLinks(in html: String, baseURL: URL, limit: Int = 100) throws -> [URL] {
        let document = try SwiftSoup.parse(html, baseURL.absoluteString)
        var result: [URL] = []
        var seen = Set<URL>()
        for link in try document.select("a[href]") {
            let label = ((try? link.text()) ?? "").lowercased()
            let href = (try? link.attr("abs:href")) ?? ""
            guard let url = URL(string: href), let canonical = canonicalizer.canonicalize(url),
                canonical.scheme == "https"
            else { continue }
            let searchable = "\(label) \(canonical.path.lowercased())"
            guard Self.positiveTerms.contains(where: searchable.contains),
                !Self.negativeTerms.contains(where: searchable.contains), seen.insert(canonical).inserted
            else { continue }
            result.append(canonical)
            if result.count >= limit { break }
        }
        return result
    }
}

public struct StaticHTMLJobExtractor: JobPageExtractor, Sendable {
    private let canonicalizer = URLCanonicalizer()

    public init() {}

    public func extract(from page: JobPage) throws -> ExtractedJob {
        let document = try SwiftSoup.parse(page.html, page.finalURL.absoluteString)
        try document.select("script:not([type=application/ld+json]), style, noscript, iframe, object, embed, form")
            .remove()
        let canonicalHint = try document.select("link[rel=canonical]").first().flatMap { element -> URL? in
            let value = try element.attr("abs:href")
            return URL(string: value)
        }
        let canonicalURL = canonicalizer.canonicalize(page.finalURL, canonicalHint: canonicalHint) ?? page.finalURL
        let structured = try extractJobPosting(from: document)
        let visibleText = try document.body()?.text().trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let headingTitle = try document.select("h1").first()?.text()
        let title = structured?.title ?? headingTitle
        let description = structured?.description.flatMap(Self.visibleText(fromHTML:)) ?? visibleText
        let pageSignals = "\(title ?? "") \(description.prefix(1_000)) \(canonicalURL.path)".lowercased()
        let appearsToBeJob =
            structured != nil
            || (["job", "position", "vacancy", "role", "stelle"].contains { pageSignals.contains($0) }
                && description.count > 150)

        return ExtractedJob(
            canonicalURL: canonicalURL,
            title: Self.nonempty(title),
            company: Self.nonempty(structured?.company),
            location: Self.nonempty(structured?.location),
            descriptionText: String(description.prefix(250_000)),
            datePosted: Self.nonempty(structured?.datePosted),
            deadline: Self.nonempty(structured?.validThrough),
            employmentType: Self.nonempty(structured?.employmentType),
            salaryText: Self.nonempty(structured?.salary),
            applicationURL: structured?.applicationURL.flatMap(URL.init(string:)),
            externalJobID: Self.nonempty(structured?.identifier),
            appearsToBeJob: appearsToBeJob
        )
    }

    private func extractJobPosting(from document: Document) throws -> StructuredJob? {
        for element in try document.select("script[type=application/ld+json]") {
            let text = try element.data().isEmpty ? element.html() : element.data()
            guard let data = text.data(using: .utf8), let value = try? JSONSerialization.jsonObject(with: data),
                let object = Self.findJobPosting(in: value)
            else { continue }
            return StructuredJob(object: object)
        }
        return nil
    }

    private static func findJobPosting(in value: Any) -> [String: Any]? {
        if let object = value as? [String: Any] {
            let type = object["@type"]
            if (type as? String)?.caseInsensitiveCompare("JobPosting") == .orderedSame
                || (type as? [String])?.contains(where: { $0.caseInsensitiveCompare("JobPosting") == .orderedSame })
                    == true
            {
                return object
            }
            if let graph = object["@graph"], let found = findJobPosting(in: graph) { return found }
        }
        if let array = value as? [Any] {
            for item in array { if let found = findJobPosting(in: item) { return found } }
        }
        return nil
    }

    private static func visibleText(fromHTML html: String) -> String? {
        try? SwiftSoup.parseBodyFragment(html).text()
    }

    private static func nonempty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}

private struct StructuredJob {
    var title: String?
    var company: String?
    var location: String?
    var description: String?
    var datePosted: String?
    var validThrough: String?
    var employmentType: String?
    var salary: String?
    var applicationURL: String?
    var identifier: String?

    init(object: [String: Any]) {
        title = object["title"] as? String
        description = object["description"] as? String
        datePosted = object["datePosted"] as? String
        validThrough = object["validThrough"] as? String
        employmentType =
            (object["employmentType"] as? String) ?? (object["employmentType"] as? [String])?.joined(separator: ", ")
        applicationURL = object["url"] as? String
        if let organization = object["hiringOrganization"] as? [String: Any] {
            company = organization["name"] as? String
        }
        if let identifierObject = object["identifier"] as? [String: Any] {
            identifier = identifierObject["value"] as? String
        } else {
            identifier = object["identifier"] as? String
        }
        location = Self.locationText(object["jobLocation"])
        salary = Self.salaryText(object["baseSalary"])
    }

    private static func locationText(_ value: Any?) -> String? {
        let item: [String: Any]?
        if let array = value as? [[String: Any]] { item = array.first } else { item = value as? [String: Any] }
        guard let item else { return nil }
        if let address = item["address"] as? [String: Any] {
            return ["streetAddress", "addressLocality", "addressRegion", "postalCode", "addressCountry"]
                .compactMap { address[$0] as? String }.filter { !$0.isEmpty }.joined(separator: ", ")
        }
        return item["name"] as? String
    }

    private static func salaryText(_ value: Any?) -> String? {
        guard let object = value as? [String: Any] else { return nil }
        let currency = object["currency"] as? String
        if let nested = object["value"] as? [String: Any] {
            let minimum = nested["minValue"] ?? nested["value"]
            let maximum = nested["maxValue"]
            let unit = nested["unitText"] as? String
            return [minimum.map(String.init(describing:)), maximum.map(String.init(describing:)), currency, unit]
                .compactMap { $0 }.joined(separator: " ")
        }
        return nil
    }
}
