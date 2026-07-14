import Foundation
import JobSearchAI
import JobSearchApplications
import JobSearchDiscovery
import JobSearchDocuments
import JobSearchDomain
import JobSearchPersistence
import JobSearchPlatform
import JobSearchScheduling

guard JobSearchDomainModule.schemaVersion == 1 else {
    fatalError("Unexpected domain schema version")
}

_ = JobSearchPersistenceModule.self
_ = JobSearchPlatformModule.self
_ = ModelCapabilityManifest.current
_ = JobSearchDocumentsModule.self
_ = URLCanonicalizer()
_ = JobSearchApplicationsModule.self
_ = JobSearchSchedulingModule.self

print("JobSearchKit validation passed")
