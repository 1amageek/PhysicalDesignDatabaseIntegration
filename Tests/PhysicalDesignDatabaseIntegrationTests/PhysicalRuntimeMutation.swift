import CircuiteFoundation
import DesignDatabaseCore
import LogicDesignDatabaseSchema
import PDKDesignDatabaseSchema
import StandardCellLibraryDesignDatabaseSchema
import PhysicalDesignDatabaseSchema

/// Uses each domain's public compiler against one live exact base snapshot.
enum PhysicalRuntimeMutation: Sendable {
    case pdk(PDKDatabaseProcessState)
    case library(StandardCellLibraryState)
    case logic(LogicDatabaseImport)
    case physical(PhysicalDatabaseState)

    func compile(at snapshot: any DesignReadSnapshot) async throws -> DesignMutationPlan {
        switch self {
        case .pdk(let state):
            return try PDKDatabaseMutationPlanCompiler().compile(state,
                segmentID: DesignMutationPlanSegmentID(rawValue: "pdk"), databaseID: snapshot.revision.databaseID,
                baseRevision: snapshot.revision, designSchemaBundleDigest: snapshot.designSchemaBundleDigest,
                dependencyRootDigest: snapshot.dependencyRootDigest,
                semanticDependencyGraphDigest: snapshot.semanticDependencyGraphDigest,
                sourceEvidenceDigest: state.manifestArtifact.digest)
        case .library(let state):
            return try StandardCellLibraryMutationPlanCompiler().compile(state,
                segmentID: DesignMutationPlanSegmentID(rawValue: "library"), databaseID: snapshot.revision.databaseID,
                baseRevision: snapshot.revision, designSchemaBundleDigest: snapshot.designSchemaBundleDigest,
                dependencyRootDigest: snapshot.dependencyRootDigest,
                semanticDependencyGraphDigest: snapshot.semanticDependencyGraphDigest,
                sourceEvidenceDigest: state.sourcePDK.sourceRootDigest)
        case .physical(let state):
            return try PhysicalDatabaseMutationPlanCompiler().compile(state,
                segmentID: DesignMutationPlanSegmentID(rawValue: "physical"), databaseID: snapshot.revision.databaseID,
                baseRevision: snapshot.revision, designSchemaBundleDigest: snapshot.designSchemaBundleDigest,
                dependencyRootDigest: snapshot.dependencyRootDigest,
                semanticDependencyGraphDigest: snapshot.semanticDependencyGraphDigest,
                sourceEvidenceDigest: state.sourceArtifact.digest)
        case .logic(let value):
            return try await LogicDatabaseMutationPlanCompiler().compile(value,
                segmentID: DesignMutationPlanSegmentID(rawValue: "logic"), baseSnapshot: snapshot,
                sourceEvidenceDigest: LogicDatabaseCanonicalDocument(importValue: value).facetRootDigest)
        }
    }
}
