import XCTest

@testable import JobSearchDomain

final class ProfilePatchTests: XCTestCase {
    func testAuthorityOrderMatchesProductRule() {
        XCTAssertGreaterThan(ProfileFieldAuthority.userCorrection, .userConfirmed)
        XCTAssertGreaterThan(ProfileFieldAuthority.userConfirmed, .extractedFact)
        XCTAssertGreaterThan(ProfileFieldAuthority.extractedFact, .aiInference)
    }

    func testConfirmedConflictIsNotSelectedByDefault() {
        let base = ProfileVersion(
            snapshot: ProfileSnapshot(fields: [
                "location": ProfileFieldValue(
                    value: .string("Berlin"), authority: .userConfirmed
                )
            ]))
        let conflict = ProfilePatchOperation(
            fieldKey: "location", proposedValue: .string("Hamburg"), authority: .extractedFact
        )
        let safe = ProfilePatchOperation(
            fieldKey: "headline", proposedValue: .string("Engineer"), authority: .aiInference
        )
        let proposal = ProfilePatchProposal(baseVersionID: base.id, operations: [conflict, safe])

        XCTAssertEqual(proposal.defaultSelectedOperationIDs(for: base), [safe.id])
    }

    func testConfirmedConflictRequiresExplicitConflictAcceptance() throws {
        let base = ProfileVersion(
            snapshot: ProfileSnapshot(fields: [
                "location": ProfileFieldValue(
                    value: .string("Berlin"), authority: .userConfirmed
                )
            ]))
        let operation = ProfilePatchOperation(
            fieldKey: "location", proposedValue: .string("Hamburg"), authority: .userCorrection
        )
        let proposal = ProfilePatchProposal(baseVersionID: base.id, operations: [operation])

        XCTAssertThrowsError(
            try ProfilePatchEngine.apply(
                proposal: proposal, to: base, selectedOperationIDs: [operation.id]
            )
        ) { error in
            XCTAssertEqual(error as? DomainError, .confirmedValueConflict(field: "location"))
        }

        let changed = try ProfilePatchEngine.apply(
            proposal: proposal, to: base, selectedOperationIDs: [operation.id],
            confirmedConflictOperationIDs: [operation.id]
        )
        XCTAssertEqual(changed.parentID, base.id)
        XCTAssertEqual(changed.snapshot.fields["location"]?.value, .string("Hamburg"))
        XCTAssertTrue(changed.snapshot.fields["location"]?.isConfirmed == true)
    }

    func testStaleProposalCannotApply() {
        let base = ProfileVersion()
        let newer = ProfileVersion(parentID: base.id)
        let proposal = ProfilePatchProposal(baseVersionID: base.id, operations: [])

        XCTAssertThrowsError(
            try ProfilePatchEngine.apply(
                proposal: proposal, to: newer, selectedOperationIDs: []
            )
        ) { error in
            XCTAssertEqual(
                error as? DomainError,
                .staleVersion(expected: base.id, actual: newer.id)
            )
        }
    }
}
