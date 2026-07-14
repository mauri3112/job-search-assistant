import Foundation

/// A UUID-backed identifier whose phantom tag prevents accidental cross-entity use.
public struct EntityID<Tag>: RawRepresentable, Codable, Hashable, Sendable, CustomStringConvertible
where Tag: Sendable {
    public let rawValue: UUID

    public init(rawValue: UUID) {
        self.rawValue = rawValue
    }

    public init() {
        self.init(rawValue: UUID())
    }

    public init?(_ description: String) {
        guard let value = UUID(uuidString: description) else { return nil }
        self.init(rawValue: value)
    }

    public var description: String { rawValue.uuidString.lowercased() }
}

public enum DocumentTag: Sendable {}
public enum DocumentPageTag: Sendable {}
public enum PhotoTag: Sendable {}
public enum ProfileVersionTag: Sendable {}
public enum ProfileEvidenceTag: Sendable {}
public enum ConversationTag: Sendable {}
public enum PatchProposalTag: Sendable {}
public enum PatchOperationTag: Sendable {}
public enum SearchConfigurationTag: Sendable {}
public enum SearchSourceTag: Sendable {}
public enum SearchRunTag: Sendable {}
public enum SearchCandidateTag: Sendable {}
public enum JobTag: Sendable {}
public enum JobAnalysisTag: Sendable {}
public enum RequirementTag: Sendable {}
public enum ApplicationPackageTag: Sendable {}
public enum ApplicationPackageItemTag: Sendable {}
public enum GeneratedDraftTag: Sendable {}
public enum ScheduleTag: Sendable {}
public enum UsageEventTag: Sendable {}
public enum OperationLeaseTag: Sendable {}

public typealias DocumentID = EntityID<DocumentTag>
public typealias DocumentPageID = EntityID<DocumentPageTag>
public typealias PhotoID = EntityID<PhotoTag>
public typealias ProfileVersionID = EntityID<ProfileVersionTag>
public typealias ProfileEvidenceID = EntityID<ProfileEvidenceTag>
public typealias ConversationID = EntityID<ConversationTag>
public typealias PatchProposalID = EntityID<PatchProposalTag>
public typealias PatchOperationID = EntityID<PatchOperationTag>
public typealias SearchConfigurationID = EntityID<SearchConfigurationTag>
public typealias SearchSourceID = EntityID<SearchSourceTag>
public typealias SearchRunID = EntityID<SearchRunTag>
public typealias SearchCandidateID = EntityID<SearchCandidateTag>
public typealias JobID = EntityID<JobTag>
public typealias JobAnalysisID = EntityID<JobAnalysisTag>
public typealias RequirementID = EntityID<RequirementTag>
public typealias ApplicationPackageID = EntityID<ApplicationPackageTag>
public typealias ApplicationPackageItemID = EntityID<ApplicationPackageItemTag>
public typealias GeneratedDraftID = EntityID<GeneratedDraftTag>
public typealias ScheduleID = EntityID<ScheduleTag>
public typealias UsageEventID = EntityID<UsageEventTag>
public typealias OperationLeaseID = EntityID<OperationLeaseTag>
