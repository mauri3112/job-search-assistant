import XCTest

@testable import JobSearchDomain

final class FitScoreTests: XCTestCase {
    func testUnknownDimensionsAreExcludedAndWeightsRenormalized() {
        let score = FitScoreCalculator.calculate(dimensions: [
            FitDimension(kind: .roleAndTasks, score: 100, status: .matched, rationale: "match"),
            FitDimension(kind: .requiredSkills, score: 50, status: .partial, rationale: "partial"),
            FitDimension(kind: .education, score: nil, status: .unknown, rationale: "not stated"),
        ])

        XCTAssertEqual(score.overall ?? -1, 75, accuracy: 0.001)
    }

    func testConfirmedHardConflictCapsOtherwiseHighScore() {
        let score = FitScoreCalculator.calculate(dimensions: [
            FitDimension(kind: .roleAndTasks, score: 100, status: .matched, rationale: "match"),
            FitDimension(
                kind: .locationAndRemote, score: 80, status: .conflict,
                rationale: "onsite only", isConfirmedHardConflict: true
            ),
        ])

        XCTAssertEqual(score.overall, 25)
        XCTAssertEqual(score.dealBreakers, [.locationAndRemote])
    }

    func testNoKnownDimensionsProducesNoOverallScore() {
        let score = FitScoreCalculator.calculate(dimensions: [
            FitDimension(kind: .education, score: nil, status: .unknown, rationale: "unknown")
        ])
        XCTAssertNil(score.overall)
    }

    func testFingerprintNormalizesCaseDiacriticsAndPunctuation() {
        let first = JobListing(
            canonicalURL: URL(string: "https://example.com/1")!,
            title: "Senior iOS Engineer", company: "Müller & Co.", location: "Berlin, DE"
        )
        let second = JobListing(
            canonicalURL: URL(string: "https://example.com/2")!,
            title: "SENIOR IOS ENGINEER", company: "Muller Co", location: "Berlin DE"
        )
        XCTAssertEqual(first.normalizedFingerprint, second.normalizedFingerprint)
    }
}
