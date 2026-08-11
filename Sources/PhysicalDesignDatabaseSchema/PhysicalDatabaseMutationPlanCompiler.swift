import CircuiteFoundation
import CircuiteFoundationCrypto
import DesignDatabaseCore

public struct PhysicalDatabaseMutationPlanCompiler: Sendable {
    public init() {}

    public func compile(
        _ state: PhysicalDatabaseState,
        segmentID: DesignMutationPlanSegmentID,
        databaseID: DesignDatabaseID,
        baseRevision: DesignRevisionReference,
        designSchemaBundleDigest: ContentDigest,
        dependencyRootDigest: ContentDigest,
        semanticDependencyGraphDigest: ContentDigest,
        sourceEvidenceDigest: ContentDigest
    ) throws -> DesignMutationPlan {
        let data = try PhysicalDatabaseCanonicalCodec.encode(state)
        let payload = Array(data)
        let digester = SHA256ContentDigester()
        let payloadDigest = try DesignMutationPlanDigest.payload(payload, using: digester)
        let writeCount = try PhysicalDatabaseCanonicalDocument.pageCount(forByteCount: data.count)
        let segment = try DesignMutationPlanSegment(
            id: segmentID,
            schemaID: try PhysicalDesignDatabaseSchema.schemaID,
            schemaVersion: .v1,
            adapterVersion: PhysicalDesignDatabaseSchema.adapterVersion,
            targetFacet: try PhysicalDatabaseFacet.implementation.designFacetID,
            payload: payload,
            payloadDigest: payloadDigest,
            expectedWriteCount: writeCount
        )
        let budget = try DesignMutationPlanBudget(
            maximumSegmentCount: 1,
            maximumPayloadByteCount: UInt64(data.count),
            maximumPreparedWriteCount: writeCount,
            maximumValidationReadCount: 8_194
        )
        let planDigest = try DesignMutationPlanDigest.plan(
            databaseID: databaseID,
            baseRevision: baseRevision,
            designSchemaBundleDigest: designSchemaBundleDigest,
            dependencyRootDigest: dependencyRootDigest,
            semanticDependencyGraphDigest: semanticDependencyGraphDigest,
            sourceEvidenceDigest: sourceEvidenceDigest,
            budget: budget,
            segments: [segment],
            using: digester
        )
        return DesignMutationPlan(
            databaseID: databaseID,
            baseRevision: baseRevision,
            designSchemaBundleDigest: designSchemaBundleDigest,
            dependencyRootDigest: dependencyRootDigest,
            semanticDependencyGraphDigest: semanticDependencyGraphDigest,
            sourceEvidenceDigest: sourceEvidenceDigest,
            budget: budget,
            segments: [segment],
            planDigest: planDigest
        )
    }
}
