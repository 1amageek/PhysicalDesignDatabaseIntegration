import CircuiteFoundation
import LogicDesignDatabaseSchema
import PDKDesignDatabaseSchema
import PhysicalDesignCore
import StandardCellLibraryDesignDatabaseSchema

public struct PhysicalDatabaseState: Sendable, Hashable, Codable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public let sourceLogic: LogicDatabaseExactFacetBinding
    public let sourcePDK: PDKDatabaseFacetSourceBinding
    public let sourceLibrary: StandardCellLibraryFacetSourceBinding
    public let sourceArtifact: ArtifactReference
    public let snapshot: PhysicalDesignSnapshot
    public let metadata: [String: String]

    public init(
        sourceLogic: LogicDatabaseExactFacetBinding,
        sourcePDK: PDKDatabaseFacetSourceBinding,
        sourceLibrary: StandardCellLibraryFacetSourceBinding,
        sourceArtifact: ArtifactReference,
        snapshot: PhysicalDesignSnapshot,
        metadata: [String: String] = [:]
    ) throws(PhysicalDatabaseSchemaError) {
        schemaVersion = Self.currentSchemaVersion
        self.sourceLogic = sourceLogic
        self.sourcePDK = sourcePDK
        self.sourceLibrary = sourceLibrary
        self.sourceArtifact = sourceArtifact
        self.snapshot = Self.canonical(snapshot)
        self.metadata = metadata
        try validate()
    }

    public func validate() throws(PhysicalDatabaseSchemaError) {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw .unsupportedSchemaVersion(schemaVersion)
        }
        do {
            try sourceLogic.validate()
            try sourcePDK.validate()
            try sourceLibrary.validate()
        } catch {
            throw .invalidSourceBinding(reason: String(describing: error))
        }
        guard sourceLogic.sourceFacet == .gate else {
            throw .invalidSourceBinding(reason: "Physical state must bind the exact gate facet.")
        }
        let revision = sourceLogic.sourceRevision
        guard sourcePDK.sourceRevision == revision,
              sourceLibrary.sourceRevision == revision else {
            throw .invalidSourceBinding(
                reason: "Physical dependencies must bind one exact base revision."
            )
        }
        guard sourceArtifact.descriptor.role == .input,
              sourceArtifact.descriptor.kind == .layout,
              sourceArtifact.descriptor.format == .def else {
            throw .invalidSourceArtifactDescriptor
        }
        if let implementation = snapshot.implementationState,
           implementation.placementProof != nil
            || implementation.routingEvidence != nil
            || !implementation.repairProofs.isEmpty {
            throw .executionEvidenceMustRemainExternal
        }
        let diagnostics = snapshot.validationDiagnostics()
        guard diagnostics.isEmpty else { throw .invalidSnapshot(diagnostics) }
        guard snapshot == Self.canonical(snapshot) else { throw .nonCanonicalOrdering }
    }

    private static func canonical(
        _ source: PhysicalDesignSnapshot
    ) -> PhysicalDesignSnapshot {
        let implementation = source.implementationState.map { value in
            PhysicalDesignImplementationState(
                tracks: value.tracks.sorted { $0.id < $1.id },
                powerDomains: value.powerDomains.map {
                    PhysicalDesignImplementationState.PowerDomain(
                        id: $0.id,
                        netIDs: $0.netIDs.sorted(),
                        geometry: $0.geometry,
                        voltageMillivolts: $0.voltageMillivolts
                    )
                }.sorted { $0.id < $1.id },
                pads: value.pads.sorted { $0.id < $1.id },
                placementProof: value.placementProof,
                clockRouteConstraints: value.clockRouteConstraints.sorted {
                    $0.id < $1.id
                },
                routingEvidence: value.routingEvidence,
                repairProofs: value.repairProofs
            )
        }
        return PhysicalDesignSnapshot(
            schemaVersion: source.schemaVersion,
            topCell: source.topCell,
            unitsPerMicron: source.unitsPerMicron,
            die: source.die,
            core: source.core,
            rows: source.rows.sorted { $0.id < $1.id },
            cells: source.cells.sorted { $0.id < $1.id },
            pins: source.pins.sorted { $0.id < $1.id },
            nets: source.nets.map {
                PhysicalDesignSnapshot.Net(
                    id: $0.id,
                    pinIDs: $0.pinIDs.sorted(),
                    isClock: $0.isClock,
                    routingClass: $0.routingClass,
                    defUse: $0.defUse,
                    antennaRatio: $0.antennaRatio,
                    maximumAntennaRatio: $0.maximumAntennaRatio
                )
            }.sorted { $0.id < $1.id },
            blockages: source.blockages.sorted(by: rectOrder),
            powerStructures: source.powerStructures.sorted { $0.id < $1.id },
            clockTrees: source.clockTrees.map {
                PhysicalDesignSnapshot.ClockTree(
                    id: $0.id,
                    netID: $0.netID,
                    sourcePinID: $0.sourcePinID,
                    sinkPinIDs: $0.sinkPinIDs.sorted(),
                    bufferCellIDs: $0.bufferCellIDs.sorted(),
                    shortestPathLengthDBU: $0.shortestPathLengthDBU,
                    longestPathLengthDBU: $0.longestPathLengthDBU,
                    timingEstimate: $0.timingEstimate
                )
            }.sorted { $0.id < $1.id },
            routes: source.routes.map {
                PhysicalDesignSnapshot.Route(
                    id: $0.id,
                    netID: $0.netID,
                    segments: $0.segments.sorted { $0.id < $1.id },
                    defStatus: $0.defStatus, defShape: $0.defShape
                )
            }.sorted { $0.id < $1.id },
            vias: source.vias.sorted { $0.id < $1.id },
            fills: source.fills.sorted { $0.id < $1.id },
            hotspots: source.hotspots.sorted { $0.id < $1.id },
            antennaRepairs: source.antennaRepairs.sorted { $0.id < $1.id },
            metadata: source.metadata,
            implementationState: implementation,
            processManifest: source.processManifest,
            processAssets: source.processAssets
        )
    }

    private static func rectOrder(
        _ lhs: PhysicalDesignSnapshot.Rect,
        _ rhs: PhysicalDesignSnapshot.Rect
    ) -> Bool {
        (lhs.x, lhs.y, lhs.width, lhs.height)
            < (rhs.x, rhs.y, rhs.width, rhs.height)
    }
}
