import Foundation
import XCTest

@testable import JobSearchAI

final class StructuredOutputServiceTests: XCTestCase {
    private struct Probe: Codable, Sendable, Equatable { var ok: Bool }

    func testMalformedFirstResponseIsRepairedExactlyOnce() async throws {
        let provider = RepairingProvider()
        let service = StructuredOutputService(provider: provider)
        let schema = JSONSchema(name: "probe", schema: .object(["type": .string("object")]))
        let result: StructuredLLMResult<Probe> = try await service.generate(
            Probe.self,
            request: LLMRequest(
                model: "test",
                protectedInstructions: "Return JSON",
                userInput: "Probe",
                schema: schema
            )
        )
        XCTAssertEqual(result.value, Probe(ok: true))
        XCTAssertTrue(result.repaired)
        let callCount = await provider.callCount()
        XCTAssertEqual(callCount, 2)
    }

    func testTokenBudgetUsesActualUsage() async {
        let gate = TokenBudgetGate(maximumTokens: 100)
        let initialAdmission = await gate.admit(estimatedTokens: 80)
        XCTAssertTrue(initialAdmission)
        await gate.record(LLMUsage(totalTokens: 75))
        let laterAdmission = await gate.admit(estimatedTokens: 30)
        XCTAssertFalse(laterAdmission)
    }
}

private actor RepairingProvider: LLMProvider {
    private var calls = 0

    func listModels() async throws -> [LLMModel] { [] }

    func respond(to request: LLMRequest) async throws -> LLMResponse {
        calls += 1
        if calls == 1 { throw LLMProviderError.malformedStructuredOutput }
        let data = Data("{\"ok\":true}".utf8)
        return LLMResponse(
            responseID: "response", model: request.model, text: String(decoding: data, as: UTF8.self),
            structuredData: data, sources: [], usage: LLMUsage(totalTokens: 1)
        )
    }

    func callCount() -> Int { calls }
}
