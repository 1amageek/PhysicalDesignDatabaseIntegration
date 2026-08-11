import CircuiteFoundation
import DesignDatabaseCore
import LogicDesignDatabaseSchema
import PDKDesignDatabaseSchema
import PhysicalDesignCore
import PhysicalDesignDatabaseSchema
import StandardCellLibraryDesignDatabaseSchema
import Testing
@testable import PhysicalDesignDatabaseRuntimeAdapter

@Suite("Physical DesignDatabase schema")
struct PhysicalDatabaseSchemaTests {
    @Test("physical implementation state round-trips canonically")
    func canonicalRoundTrip() throws {
        let fixture = try makeFixture()
        let data = try PhysicalDatabaseCanonicalCodec.encode(fixture)

        #expect(try PhysicalDatabaseCanonicalCodec.decode(data) == fixture)
        #expect(fixture.snapshot.rows.map(\.id) == ["row-a", "row-z"])
    }

    @Test("placement and routing proofs remain external evidence")
    func proofIsRejected() throws {
        let fixture = try makeFixture()
        var snapshot = fixture.snapshot
        snapshot.implementationState = PhysicalDesignImplementationState(
            placementProof: PhysicalDesignImplementationState.PlacementProof(
                cellCount: 0,
                legalCellCount: 0,
                overlapCount: 0,
                outsideCoreCount: 0,
                blockageConflictCount: 0,
                blockedCellCount: 0,
                utilization: 0,
                wirelengthObjectiveDBU: 0,
                congestionObjective: 0
            )
        )

        #expect(throws: PhysicalDatabaseSchemaError.self) {
            try PhysicalDatabaseState(
                sourceLogic: fixture.sourceLogic,
                sourcePDK: fixture.sourcePDK,
                sourceLibrary: fixture.sourceLibrary,
                sourceArtifact: fixture.sourceArtifact,
                snapshot: snapshot
            )
        }
    }

    @Test("invalid physical geometry publishes no canonical state")
    func invalidGeometryIsRejected() throws {
        let fixture = try makeFixture()
        var snapshot = fixture.snapshot
        snapshot.die = PhysicalDesignSnapshot.Rect(
            x: 0,
            y: 0,
            width: 0,
            height: 10
        )

        #expect(throws: PhysicalDatabaseSchemaError.self) {
            try PhysicalDatabaseState(
                sourceLogic: fixture.sourceLogic,
                sourcePDK: fixture.sourcePDK,
                sourceLibrary: fixture.sourceLibrary,
                sourceArtifact: fixture.sourceArtifact,
                snapshot: snapshot
            )
        }
    }

    @Test("transitive PDK compatibility follows database and content identity")
    func transitivePDKCompatibilityUsesContentIdentity() throws {
        let databaseID = try DesignDatabaseID(high: 51, low: 52)
        let original = try PDKDatabaseFacetSourceBinding(
            sourceRevision: DesignRevisionReference(
                databaseID: databaseID,
                revisionID: DesignRevisionID(high: 53, low: 54)
            ),
            sourceRootDigest: physicalDigest("21")
        )
        let laterRevision = try PDKDatabaseFacetSourceBinding(
            sourceRevision: DesignRevisionReference(
                databaseID: databaseID,
                revisionID: DesignRevisionID(high: 55, low: 56)
            ),
            sourceRootDigest: physicalDigest("21")
        )
        let changedContent = try PDKDatabaseFacetSourceBinding(
            sourceRevision: laterRevision.sourceRevision,
            sourceRootDigest: physicalDigest("22")
        )
        let otherDatabase = try PDKDatabaseFacetSourceBinding(
            sourceRevision: DesignRevisionReference(
                databaseID: DesignDatabaseID(high: 57, low: 58),
                revisionID: laterRevision.sourceRevision.revisionID
            ),
            sourceRootDigest: original.sourceRootDigest
        )

        #expect(PhysicalTransitivePDKCompatibility.matches(
            physical: laterRevision,
            library: original
        ))
        #expect(!PhysicalTransitivePDKCompatibility.matches(
            physical: changedContent,
            library: original
        ))
        #expect(!PhysicalTransitivePDKCompatibility.matches(
            physical: otherDatabase,
            library: original
        ))
    }
}

private func makeFixture() throws -> PhysicalDatabaseState {
    let databaseID = try DesignDatabaseID(high: 41, low: 42)
    let revision = DesignRevisionReference(
        databaseID: databaseID,
        revisionID: DesignRevisionID(high: 43, low: 44)
    )
    let logic = LogicDatabaseExactFacetBinding(
        sourceRevision: revision,
        sourceFacet: .gate,
        sourceRootDigest: try physicalDigest("10")
    )
    let pdk = try PDKDatabaseFacetSourceBinding(
        sourceRevision: revision,
        sourceRootDigest: try physicalDigest("11")
    )
    let library = try StandardCellLibraryFacetSourceBinding(
        sourceRevision: revision,
        sourceRootDigest: try physicalDigest("12")
    )
    let snapshot = PhysicalDesignSnapshot(
        topCell: "top",
        die: PhysicalDesignSnapshot.Rect(x: 0, y: 0, width: 100, height: 100),
        core: PhysicalDesignSnapshot.Rect(x: 10, y: 10, width: 80, height: 80),
        rows: [
            PhysicalDesignSnapshot.Row(
                id: "row-z",
                originX: 10,
                originY: 20,
                siteWidth: 10,
                height: 10,
                siteCount: 8
            ),
            PhysicalDesignSnapshot.Row(
                id: "row-a",
                originX: 10,
                originY: 10,
                siteWidth: 10,
                height: 10,
                siteCount: 8
            ),
        ]
    )
    return try PhysicalDatabaseState(
        sourceLogic: logic,
        sourcePDK: pdk,
        sourceLibrary: library,
        sourceArtifact: ArtifactReference(
            id: try ArtifactID(digest: physicalDigest("13"), byteCount: 100),
            descriptor: ArtifactDescriptor(
                role: .input,
                kind: .layout,
                format: .def
            )
        ),
        snapshot: snapshot
    )
}

private func physicalDigest(_ byte: String) throws -> ContentDigest {
    try ContentDigest(
        algorithm: .sha256,
        hexadecimalValue: String(repeating: byte, count: 32)
    )
}
