import Foundation
import XCTest

@testable import JobSearchAI

final class OpenAIResponsesClientTests: XCTestCase {
    func testStructuredWebSearchRequestDisablesStorageAndDecodesUsage() async throws {
        let response = """
            {
              "id":"resp_1","model":"gpt-5.6-terra","status":"completed",
              "output":[
                {"type":"web_search_call","action":{"sources":[{"url":"https://example.com/job","title":"Job"}]}},
                {"type":"message","content":[{"type":"output_text","text":"{\\"ok\\":true}","annotations":[]}]}
              ],
              "usage":{"input_tokens":12,"input_tokens_details":{"cached_tokens":2},"output_tokens":5,"output_tokens_details":{"reasoning_tokens":1},"total_tokens":17}
            }
            """
        let transport = CapturingTransport(data: Data(response.utf8), status: 200)
        let client = OpenAIResponsesClient(transport: transport) { "test-key" }
        let schema = JSONSchema(
            name: "probe",
            schema: .object([
                "type": .string("object"),
                "properties": .object(["ok": .object(["type": .string("boolean")])]),
                "required": .array([.string("ok")]),
                "additionalProperties": .bool(false),
            ])
        )

        let result = try await client.respond(
            to: LLMRequest(
                model: "gpt-5.6-terra",
                protectedInstructions: "Return the schema.",
                userInput: "Probe",
                schema: schema,
                webSearch: WebSearchConfiguration()
            ))

        XCTAssertEqual(result.usage.totalTokens, 17)
        XCTAssertEqual(result.sources.map(\.url.absoluteString), ["https://example.com/job"])
        let capturedRequest = await transport.lastRequest()
        let request = try XCTUnwrap(capturedRequest)
        let body = try XCTUnwrap(request.httpBody)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(object["store"] as? Bool, false)
        XCTAssertEqual(object["include"] as? [String], ["web_search_call.action.sources"])
        let text = try XCTUnwrap(object["text"] as? [String: Any])
        let format = try XCTUnwrap(text["format"] as? [String: Any])
        XCTAssertEqual(format["strict"] as? Bool, true)
    }

    func testAuthenticationFailureIsClassified() async throws {
        let payload = Data("{\"error\":{\"message\":\"bad key\",\"code\":\"invalid_api_key\"}}".utf8)
        let client = OpenAIResponsesClient(transport: CapturingTransport(data: payload, status: 401)) { "bad" }
        do {
            _ = try await client.listModels()
            XCTFail("Expected invalid credential")
        } catch let error as LLMProviderError {
            XCTAssertEqual(error, .invalidCredential)
        }
    }
}

private actor CapturingTransport: HTTPTransport {
    private let data: Data
    private let status: Int
    private var request: URLRequest?

    init(data: Data, status: Int) {
        self.data = data
        self.status = status
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        self.request = request
        let response = HTTPURLResponse(
            url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil
        )!
        return (data, response)
    }

    func lastRequest() -> URLRequest? { request }
}
