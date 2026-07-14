import Foundation

public enum ProfileFieldAuthority: Int, Codable, CaseIterable, Comparable, Sendable {
    case aiInference = 0
    case extractedFact = 1
    case userConfirmed = 2
    case userCorrection = 3

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

public struct ProfileFieldValue: Codable, Hashable, Sendable {
    public var value: ProfileValue
    public var authority: ProfileFieldAuthority
    public var confidence: Double?
    public var evidenceIDs: [ProfileEvidenceID]
    public var isConfirmed: Bool
    public var updatedAt: Date

    public init(
        value: ProfileValue, authority: ProfileFieldAuthority,
        confidence: Double? = nil, evidenceIDs: [ProfileEvidenceID] = [],
        isConfirmed: Bool = false, updatedAt: Date = .now
    ) {
        self.value = value
        self.authority = authority
        self.confidence = confidence.map { min(1, max(0, $0)) }
        self.evidenceIDs = evidenceIDs
        self.isConfirmed = isConfirmed || authority == .userConfirmed || authority == .userCorrection
        self.updatedAt = updatedAt
    }
}

public struct EmploymentRecord: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var employer: String
    public var title: String
    public var location: String?
    public var startedOn: String?
    public var endedOn: String?
    public var highlights: [String]

    public init(
        id: UUID = UUID(), employer: String, title: String, location: String? = nil,
        startedOn: String? = nil, endedOn: String? = nil, highlights: [String] = []
    ) {
        self.id = id
        self.employer = employer
        self.title = title
        self.location = location
        self.startedOn = startedOn
        self.endedOn = endedOn
        self.highlights = highlights
    }
}

public struct EducationRecord: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var institution: String
    public var qualification: String
    public var field: String?
    public var startedOn: String?
    public var endedOn: String?

    public init(
        id: UUID = UUID(), institution: String, qualification: String,
        field: String? = nil, startedOn: String? = nil, endedOn: String? = nil
    ) {
        self.id = id
        self.institution = institution
        self.qualification = qualification
        self.field = field
        self.startedOn = startedOn
        self.endedOn = endedOn
    }
}

public struct CandidatePreferences: Codable, Hashable, Sendable {
    public var desiredRoles: [String]
    public var desiredLocations: [String]
    public var acceptsRemote: Bool?
    public var employmentTypes: [String]
    public var notes: String?

    public init(
        desiredRoles: [String] = [], desiredLocations: [String] = [],
        acceptsRemote: Bool? = nil, employmentTypes: [String] = [], notes: String? = nil
    ) {
        self.desiredRoles = desiredRoles
        self.desiredLocations = desiredLocations
        self.acceptsRemote = acceptsRemote
        self.employmentTypes = employmentTypes
        self.notes = notes
    }
}

public struct ProfileSnapshot: Codable, Hashable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var displayName: String?
    public var headline: String?
    public var summary: String?
    public var email: String?
    public var phone: String?
    public var location: String?
    public var skills: [String]
    public var languages: [String]
    public var employment: [EmploymentRecord]
    public var education: [EducationRecord]
    public var preferences: CandidatePreferences
    public var fields: [String: ProfileFieldValue]

    public init(
        schemaVersion: Int = currentSchemaVersion, displayName: String? = nil,
        headline: String? = nil, summary: String? = nil, email: String? = nil,
        phone: String? = nil, location: String? = nil, skills: [String] = [],
        languages: [String] = [], employment: [EmploymentRecord] = [],
        education: [EducationRecord] = [], preferences: CandidatePreferences = .init(),
        fields: [String: ProfileFieldValue] = [:]
    ) {
        self.schemaVersion = schemaVersion
        self.displayName = displayName
        self.headline = headline
        self.summary = summary
        self.email = email
        self.phone = phone
        self.location = location
        self.skills = skills
        self.languages = languages
        self.employment = employment
        self.education = education
        self.preferences = preferences
        self.fields = fields
    }
}

public struct ProfileVersion: Codable, Hashable, Sendable, Identifiable {
    public var id: ProfileVersionID
    public var parentID: ProfileVersionID?
    public var snapshot: ProfileSnapshot
    public var changeSummary: String?
    public var createdAt: Date

    public init(
        id: ProfileVersionID = .init(), parentID: ProfileVersionID? = nil,
        snapshot: ProfileSnapshot = .init(), changeSummary: String? = nil,
        createdAt: Date = .now
    ) {
        self.id = id
        self.parentID = parentID
        self.snapshot = snapshot
        self.changeSummary = changeSummary
        self.createdAt = createdAt
    }
}

public enum ProfilePatchKind: String, Codable, Sendable {
    case set
    case remove
}

public struct ProfilePatchOperation: Codable, Hashable, Sendable, Identifiable {
    public var id: PatchOperationID
    public var kind: ProfilePatchKind
    public var fieldKey: String
    public var proposedValue: ProfileValue?
    public var authority: ProfileFieldAuthority
    public var confidence: Double?
    public var evidenceIDs: [ProfileEvidenceID]
    public var reason: String?

    public init(
        id: PatchOperationID = .init(), kind: ProfilePatchKind = .set,
        fieldKey: String, proposedValue: ProfileValue? = nil,
        authority: ProfileFieldAuthority, confidence: Double? = nil,
        evidenceIDs: [ProfileEvidenceID] = [], reason: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.fieldKey = fieldKey
        self.proposedValue = proposedValue
        self.authority = authority
        self.confidence = confidence.map { min(1, max(0, $0)) }
        self.evidenceIDs = evidenceIDs
        self.reason = reason
    }
}

public enum PatchProposalStatus: String, Codable, Sendable {
    case pending
    case applied
    case rejected
    case stale
}

public struct ProfilePatchProposal: Codable, Hashable, Sendable, Identifiable {
    public var id: PatchProposalID
    public var baseVersionID: ProfileVersionID
    public var operations: [ProfilePatchOperation]
    public var status: PatchProposalStatus
    public var createdAt: Date
    public var resolvedAt: Date?

    public init(
        id: PatchProposalID = .init(), baseVersionID: ProfileVersionID,
        operations: [ProfilePatchOperation], status: PatchProposalStatus = .pending,
        createdAt: Date = .now, resolvedAt: Date? = nil
    ) {
        self.id = id
        self.baseVersionID = baseVersionID
        self.operations = operations
        self.status = status
        self.createdAt = createdAt
        self.resolvedAt = resolvedAt
    }

    /// Conflicts with confirmed fields are intentionally omitted.
    public func defaultSelectedOperationIDs(for profile: ProfileVersion) -> Set<PatchOperationID> {
        Set(
            operations.compactMap { operation in
                guard !ProfilePatchEngine.isConfirmedConflict(operation, in: profile.snapshot) else { return nil }
                return operation.id
            })
    }
}

public enum ProfilePatchEngine {
    public static func isConfirmedConflict(
        _ operation: ProfilePatchOperation, in snapshot: ProfileSnapshot
    ) -> Bool {
        guard let existing = snapshot.fields[operation.fieldKey], existing.isConfirmed else { return false }
        switch operation.kind {
        case .remove: return true
        case .set: return existing.value != operation.proposedValue
        }
    }

    public static func apply(
        proposal: ProfilePatchProposal,
        to current: ProfileVersion,
        selectedOperationIDs: Set<PatchOperationID>,
        confirmedConflictOperationIDs: Set<PatchOperationID> = [],
        changeSummary: String? = nil,
        now: Date = .now
    ) throws -> ProfileVersion {
        guard proposal.baseVersionID == current.id else {
            throw DomainError.staleVersion(expected: proposal.baseVersionID, actual: current.id)
        }
        let knownIDs = Set(proposal.operations.map(\.id))
        if let unknown = selectedOperationIDs.subtracting(knownIDs).first {
            throw DomainError.invalidPatchOperation(unknown)
        }

        var snapshot = current.snapshot
        for operation in proposal.operations where selectedOperationIDs.contains(operation.id) {
            if isConfirmedConflict(operation, in: snapshot),
                !confirmedConflictOperationIDs.contains(operation.id)
            {
                throw DomainError.confirmedValueConflict(field: operation.fieldKey)
            }
            switch operation.kind {
            case .remove:
                snapshot.fields.removeValue(forKey: operation.fieldKey)
            case .set:
                guard let value = operation.proposedValue else {
                    throw DomainError.invalidValue(field: operation.fieldKey, reason: "a set operation needs a value")
                }
                snapshot.fields[operation.fieldKey] = ProfileFieldValue(
                    value: value,
                    authority: operation.authority,
                    confidence: operation.confidence,
                    evidenceIDs: operation.evidenceIDs,
                    isConfirmed: operation.authority >= .userConfirmed,
                    updatedAt: now
                )
            }
        }
        return ProfileVersion(parentID: current.id, snapshot: snapshot, changeSummary: changeSummary, createdAt: now)
    }
}
