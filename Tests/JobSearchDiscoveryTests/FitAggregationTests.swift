import XCTest
@testable import JobSearchDiscovery

final class FitAggregationTests: XCTestCase {
    func testUnknownDimensionsAreExcludedAndWeightsRenormalized() {
        let result = OpenAIJobAnalyzer.aggregate(
            dimensions: [
                FitDimensionAssessment(dimension: .roleTasks, status: .match, score: 100),
                FitDimensionAssessment(dimension: .requiredSkills, status: .mismatch, score: 0),
                FitDimensionAssessment(dimension: .education, status: .unknown, score: nil),
            ],
            dealBreakers: [],
            explanation: "Evidence based"
        )
        XCTAssertEqual(result.overall, 50)
        XCTAssertEqual(result.knownEvidenceCoverage, 40)
    }

    func testDealBreakerCapsScore() {
        let result = OpenAIJobAnalyzer.aggregate(
            dimensions: [FitDimensionAssessment(dimension: .roleTasks, status: .match, score: 100)],
            dealBreakers: ["Confirmed work authorization mismatch"],
            explanation: "Hard conflict"
        )
        XCTAssertEqual(result.overall, 25)
    }
}

