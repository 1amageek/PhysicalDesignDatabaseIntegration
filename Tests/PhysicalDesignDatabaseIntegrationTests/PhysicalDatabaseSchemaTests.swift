import CircuiteFoundation
import Foundation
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
    @Test("route container and ordered signed extensions survive exact canonical pages")
    func exactRouteGeometry() throws {
        let fixture = try makeFixture()
        var snapshot = fixture.snapshot
        snapshot.nets = [.init(id: "signal", pinIDs: [], routingClass: .special, defUse: nil),
                         .init(id: "ground", pinIDs: [], routingClass: .special, defUse: .ground)]
        snapshot.routes = snapshot.nets.map { net in
            .init(id: "route-" + net.id, netID: net.id, segments: [.init(id: "wire-" + net.id, layer: 2,
                x1: 80, y1: 50, x2: 20, y2: 50, widthDBU: 10,
                endpointExtensions: .init(beginDBU: -5, endDBU: 2))], defStatus: .fixed, defShape: .stripe)
        }
        let state = try replacingSnapshot(snapshot, in: fixture)
        let bytes = try PhysicalDatabaseCanonicalCodec.encode(state)
        let document = try PhysicalDatabaseCanonicalDocument(state: state, pageByteCount: 64)
        let projected = Data(document.pages.flatMap { Array($0.payload) })
        let decoded = try PhysicalDatabaseCanonicalCodec.decode(projected)
        #expect(projected == bytes && decoded == state)
        #expect(decoded.snapshot.nets.first { $0.id == "signal" }?.defUse == nil)
        #expect(decoded.snapshot.routes[0].segments[0].x1 == 80 && decoded.snapshot.routes[0].segments[0].x2 == 20)
        snapshot.routes[0].segments[0].endpointExtensions = .init(beginDBU: 0, endDBU: 2)
        #expect(try PhysicalDatabaseCanonicalDocument(state: replacingSnapshot(snapshot, in: fixture)).facetRootDigest != document.facetRootDigest)
        snapshot.nets[0].routingClass = nil; snapshot.routes[0].defStatus = nil; snapshot.routes[0].segments[0].endpointExtensions = nil
        let unqualified = try replacingSnapshot(snapshot, in: fixture)
        let retained = try PhysicalDatabaseCanonicalCodec.decode(PhysicalDatabaseCanonicalCodec.encode(unqualified))
        #expect(retained == unqualified)
        #expect(retained.snapshot.nets.first { $0.id == "signal" }?.routingClass == nil)
        #expect(retained.snapshot.routes.first { $0.netID == "signal" }?.defStatus == nil)
        #expect(retained.snapshot.routes.first { $0.netID == "signal" }?.segments.first?.endpointExtensions == nil)
    }

    @Test("exact top ports survive canonical pages and define content identity")
    func exactTopPorts() throws {
        let fixture = try makeFixture()
        var snapshot = fixture.snapshot
        snapshot.processManifest = try processReference("31", format: .json)
        snapshot.processAssets = ["technology": try processReference("32", format: .lef)]
        for (index, name) in ["in", "out", "vdd", "vss"].enumerated() {
            let x = Int64(20 + index * 15)
            snapshot.pins.append(.init(id: name, name: name, x: x, y: 50, netID: name,
                direction: name == "in" ? "input" : name == "out" ? "output" : "inout", accessLayer: 2,
                topPort: .init(rectangle: .init(x: -2, y: -3, width: 5, height: 7), layer: 2,
                    placementX: x, placementY: 50, orientation: .fn, placementStatus: .fixed,
                    use: name == "vdd" ? .power : name == "vss" ? .ground : .signal)))
            snapshot.nets.append(.init(id: name, pinIDs: [name]))
        }
        let state = try replacingSnapshot(snapshot, in: fixture)
        let bytes = try PhysicalDatabaseCanonicalCodec.encode(state)
        let document = try PhysicalDatabaseCanonicalDocument(state: state, pageByteCount: 64)
        let projected = Data(document.pages.flatMap { Array($0.payload) })
        #expect(projected == bytes)
        #expect(try PhysicalDatabaseCanonicalCodec.decode(projected).snapshot.pins == state.snapshot.pins)
        let port = try #require(snapshot.pins[0].topPort)
        snapshot.pins[0].topPort = .init(rectangle: .init(x: -2, y: -3, width: 6, height: 7), layer: port.layer,
            placementX: port.placementX, placementY: port.placementY, orientation: port.orientation,
            placementStatus: port.placementStatus, use: port.use)
        #expect(try PhysicalDatabaseCanonicalDocument(state: replacingSnapshot(snapshot, in: fixture)).facetRootDigest != document.facetRootDigest)
        var object = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        var payload = try #require(object["snapshot"] as? [String: Any])
        var pins = try #require(payload["pins"] as? [[String: Any]])
        pins[0].removeValue(forKey: "topPort")
        payload["pins"] = pins; object["snapshot"] = payload
        let missing = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        #expect(throws: PhysicalDatabaseSchemaError.self) {
            try PhysicalDatabaseCanonicalCodec.decode(missing, requireCanonicalEncoding: false)
        }
    }

    @Test("physical implementation state round-trips canonically")
    func canonicalRoundTrip() throws {
        let fixture = try makeFixture()
        let data = try PhysicalDatabaseCanonicalCodec.encode(fixture)

        #expect(try PhysicalDatabaseCanonicalCodec.decode(data) == fixture)
        #expect(fixture.snapshot.rows.map(\.id) == ["row-a", "row-z"])
    }

    @Test("exact process references survive public canonical state, codec and page projection")
    func exactProcessReferences() throws {
        let fixture = try makeFixture()
        var snapshot = fixture.snapshot
        snapshot.processManifest = try processReference("31", format: .json)
        snapshot.processAssets = ["technology": try processReference("32", format: .lef), "cells": try processReference("33", format: .lef)]
        let state = try replacingSnapshot(snapshot, in: fixture)
        #expect(state.snapshot.processManifest == snapshot.processManifest)
        #expect(state.snapshot.processAssets == snapshot.processAssets)
        let bytes = try PhysicalDatabaseCanonicalCodec.encode(state)
        let decoded = try PhysicalDatabaseCanonicalCodec.decode(bytes)
        #expect(decoded.snapshot.processManifest == snapshot.processManifest)
        #expect(decoded.snapshot.processAssets == snapshot.processAssets)
        let document = try PhysicalDatabaseCanonicalDocument(state: state, pageByteCount: 64)
        let projected = Data(document.pages.flatMap { Array($0.payload) })
        #expect(projected == bytes)
        #expect(try PhysicalDatabaseCanonicalCodec.decode(projected) == state)
        #expect(try PhysicalDatabaseCanonicalDocument(state: fixture).facetRootDigest != document.facetRootDigest)
    }

    @Test("canonical ordering cannot erase an invalid process source", arguments: ["manifest-only", "assets-only", "empty-key"])
    func invalidProcessReferences(_ scenario: String) throws {
        let fixture = try makeFixture()
        var snapshot = fixture.snapshot
        if scenario != "assets-only" { snapshot.processManifest = try processReference("31", format: .json) }
        if scenario != "manifest-only" { snapshot.processAssets = [scenario == "empty-key" ? "" : "technology": try processReference("32", format: .lef)] }
        #expect(throws: PhysicalDatabaseSchemaError.invalidSnapshot(snapshot.validationDiagnostics())) {
            try replacingSnapshot(snapshot, in: fixture)
        }
        var object = try #require(JSONSerialization.jsonObject(with: PhysicalDatabaseCanonicalCodec.encode(fixture)) as? [String: Any])
        object["snapshot"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot))
        let invalidBytes = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        #expect(throws: PhysicalDatabaseSchemaError.invalidSnapshot(snapshot.validationDiagnostics())) {
            try PhysicalDatabaseCanonicalCodec.decode(invalidBytes, requireCanonicalEncoding: false)
        }
    }

    @Test("execution proof categories are explicitly rejected without stripping", arguments: ["placement", "routing", "repair"])
    func allProofsRemainExternal(_ kind: String) throws {
        let fixture = try makeFixture()
        var snapshot = fixture.snapshot
        var implementation = PhysicalDesignImplementationState()
        switch kind {
        case "placement": implementation.placementProof = .init(cellCount: 0, legalCellCount: 0, overlapCount: 0, outsideCoreCount: 0,
            blockageConflictCount: 0, blockedCellCount: 0, utilization: 0, wirelengthObjectiveDBU: 0, congestionObjective: 0)
        case "routing": implementation.routingEvidence = .init(mode: "proof", routedNetCount: 0)
        default: implementation.repairProofs = [.init(stage: "repair", strategy: "proof", targetIDs: [], violationsBefore: 0, violationsAfter: 0, verified: true)]
        }
        snapshot.implementationState = implementation
        #expect(throws: PhysicalDatabaseSchemaError.executionEvidenceMustRemainExternal) {
            try replacingSnapshot(snapshot, in: fixture)
        }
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

private func replacingSnapshot(_ snapshot: PhysicalDesignSnapshot, in state: PhysicalDatabaseState) throws -> PhysicalDatabaseState {
    try PhysicalDatabaseState(sourceLogic: state.sourceLogic, sourcePDK: state.sourcePDK, sourceLibrary: state.sourceLibrary,
        sourceArtifact: state.sourceArtifact, snapshot: snapshot, metadata: state.metadata)
}

private func processReference(_ byte: String, format: ArtifactFormat) throws -> ArtifactReference {
    try ArtifactReference(id: ArtifactID(digest: physicalDigest(byte), byteCount: 100),
        descriptor: ArtifactDescriptor(role: .input, kind: .technology, format: format))
}
