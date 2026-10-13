import DesignDatabaseCore
import DesignDatabaseRuntime
import PDKDesignDatabaseSchema
import PhysicalDesignDatabaseSchema
import StandardCellLibraryDesignDatabaseSchema

public struct PhysicalDesignDatabaseSnapshotReader: Sendable {
    public init() {}

    public func readState(
        from snapshot: any DesignReadSnapshot,
        budget: PhysicalDatabaseReadBudget
    ) async throws -> PhysicalSnapshotState {
        let facetID = try PhysicalDatabaseFacet.implementation.designFacetID
        guard let runtimeSnapshot = snapshot as? DesignDatabaseRuntimeSnapshot else {
            throw PhysicalDatabaseReadError.unsupportedSnapshotImplementation
        }
        let state: PhysicalDatabaseState? = try await runtimeSnapshot.withRuntimeReads(
            maximumReadCount: try budget.runtimeReadCount
        ) { reads in
            guard let root = snapshot.facetRoots.first(where: { $0.facetID == facetID })?.digest else { return nil }
            return try await PhysicalDatabaseRuntimeStateReader().read(
                expectedRoot: root,
                from: reads,
                budget: budget
            )
        }
        guard let state else { return PhysicalSnapshotState(physical: nil, invalidation: nil) }
        return PhysicalSnapshotState(
            physical: state,
            invalidation: try invalidation(for: state, in: snapshot)
        )
    }

    private func invalidation(
        for state: PhysicalDatabaseState,
        in snapshot: any DesignReadSnapshot
    ) throws -> PhysicalFacetInvalidation? {
        let logicFacetID = try state.sourceLogic.sourceFacet.designFacetID
        let logicRoot = snapshot.facetRoots.first(where: { $0.facetID == logicFacetID })?.digest
        if logicRoot != state.sourceLogic.sourceRootDigest {
            return PhysicalFacetInvalidation(
                observedRevision: snapshot.revision,
                dependency: .logic,
                expectedRootDigest: state.sourceLogic.sourceRootDigest,
                actualRootDigest: logicRoot
            )
        }
        let pdkFacetID = try PDKDatabaseFacet.process.designFacetID
        let pdkRoot = snapshot.facetRoots.first(where: { $0.facetID == pdkFacetID })?.digest
        if pdkRoot != state.sourcePDK.sourceRootDigest {
            return PhysicalFacetInvalidation(
                observedRevision: snapshot.revision,
                dependency: .pdk,
                expectedRootDigest: state.sourcePDK.sourceRootDigest,
                actualRootDigest: pdkRoot
            )
        }
        let libraryFacetID = try StandardCellLibraryDatabaseFacet.library.designFacetID
        let libraryRoot = snapshot.facetRoots.first(where: { $0.facetID == libraryFacetID })?.digest
        if libraryRoot != state.sourceLibrary.sourceRootDigest {
            return PhysicalFacetInvalidation(
                observedRevision: snapshot.revision,
                dependency: .standardCellLibrary,
                expectedRootDigest: state.sourceLibrary.sourceRootDigest,
                actualRootDigest: libraryRoot
            )
        }
        return nil
    }
}
