import CircuiteFoundation
import CircuiteFoundationCrypto
import Database
import DesignDatabaseCore
import DesignDatabaseRuntime
import Foundation
import PDKDesignDatabaseRuntimeAdapter
import PDKDesignDatabaseSchema
import PhysicalDesignDatabaseSchema
import StandardCellLibraryDesignDatabaseRuntimeAdapter
import StandardCellLibraryDesignDatabaseSchema

public struct PhysicalDesignDatabaseRuntimeAdapter:
    DesignDatabaseRuntimeMutationAdapter,
    Sendable
{
    public let schemaID: DesignSchemaID
    public let schemaVersion = SchemaVersion.v1
    public let adapterVersion = PhysicalDesignDatabaseSchema.adapterVersion
    public let supportedFacets: Set<DesignFacetID>

    public init() throws {
        schemaID = try PhysicalDesignDatabaseSchema.schemaID
        supportedFacets = [try PhysicalDatabaseFacet.implementation.designFacetID]
    }

    public func contribution() throws -> DesignDatabaseRuntimeContribution {
        let digest = try PhysicalDatabaseDigesting.sha256(
            Array(PhysicalDesignDatabaseSchema.bindingManifest.utf8)
        )
        return try DesignDatabaseRuntimeContribution(
            id: DesignDatabaseRuntimeContributionID("lsi.physical-design-database"),
            designSchemaMember: DesignSchemaBundleMember(
                schemaID: schemaID,
                version: schemaVersion,
                canonicalDigest: digest
            ),
            bindingDigest: digest,
            entities: [try PhysicalDatabaseFacetPage.schemaEntity],
            entityRuntimes: [try DatabaseFrameworkRuntime.entity(PhysicalDatabaseFacetPage.self)],
            mutationAdapter: self,
            physicalWriteReclaimers: [self]
        )
    }

    public func validate(
        _ segment: DesignMutationPlanSegment,
        in context: DesignDatabaseRuntimeMutationValidation
    ) async throws(DesignDatabaseRuntimeMutationAdapterError)
        -> DesignDatabaseRuntimeValidatedMutation {
        let facetID: DesignFacetID
        do { facetID = try PhysicalDatabaseFacet.implementation.designFacetID }
        catch { throw .invalidPayload(reason: String(describing: error)) }
        guard segment.schemaID == schemaID,
              segment.schemaVersion == schemaVersion,
              segment.adapterVersion == adapterVersion,
              segment.targetFacet == facetID else {
            throw .invalidPayload(reason: "The physical segment binding is not registered.")
        }
        let state: PhysicalDatabaseState
        do { state = try PhysicalDatabaseCanonicalCodec.decode(Data(segment.payload)) }
        catch PhysicalDatabaseSchemaError.invalidSnapshot(let findings) {
            throw .validationFailed(
                diagnostics: findings.map {
                    DesignDiagnostic(
                        code: .trusted("PHYSICAL_CANONICAL_STATE_INVALID"),
                        severity: .error,
                        summary: $0
                    )
                },
                diagnosticsDigest: segment.payloadDigest
            )
        } catch { throw .invalidPayload(reason: String(describing: error)) }
        try validateRoots(state, context: context, diagnosticsDigest: segment.payloadDigest)
        let pdk: PDKDatabaseProcessState
        let library: StandardCellLibraryState
        do {
            pdk = try await PDKDatabaseRuntimeProcessReader().read(
                expectedRoot: state.sourcePDK.sourceRootDigest,
                from: context.reads,
                budget: PDKDatabaseReadBudget()
            )
            library = try await StandardCellLibraryDatabaseRuntimeStateReader().read(
                expectedRoot: state.sourceLibrary.sourceRootDigest,
                from: context.reads,
                budget: StandardCellLibraryReadBudget()
            )
        } catch DesignDatabaseRuntimeReadError.budgetExceeded(let limit, let requested) {
            throw .budgetExceeded(limit: limit, requested: requested)
        } catch {
            throw .invalidPayload(reason: "The exact PDK or standard-cell source could not be read: \(error)")
        }
        guard PhysicalTransitivePDKCompatibility.matches(
            physical: state.sourcePDK,
            library: library.sourcePDK
        ) else {
            throw .validationFailed(
                diagnostics: [DesignDiagnostic(
                    code: .trusted("PHYSICAL_TRANSITIVE_PDK_MISMATCH"),
                    severity: .error,
                    summary: "The physical PDK content differs from the standard-cell PDK content."
                )],
                diagnosticsDigest: segment.payloadDigest
            )
        }
        try validateSemantics(
            state,
            pdk: pdk,
            library: library,
            diagnosticsDigest: segment.payloadDigest
        )
        let document: PhysicalDatabaseCanonicalDocument
        do { document = try PhysicalDatabaseCanonicalDocument(state: state) }
        catch { throw .invalidPayload(reason: String(describing: error)) }
        guard document.pages.count == segment.expectedWriteCount else {
            throw .invalidPayload(reason: "The declared write count does not match the canonical page count.")
        }
        let observed: ContentDigest
        do { observed = try DesignMutationPlanDigest.payload(segment.payload, using: SHA256ContentDigester()) }
        catch { throw .invalidPayload(reason: String(describing: error)) }
        guard observed == segment.payloadDigest,
              document.facetRootDigest == segment.payloadDigest else {
            throw .invalidPayload(reason: "The canonical physical payload digest does not match the segment.")
        }
        return DesignDatabaseRuntimeValidatedMutation(
            segmentID: segment.id,
            materializationPayload: segment.payload
        )
    }

    public func materializeValidatedMutation(
        _ validation: DesignDatabaseRuntimeValidatedMutationRecord,
        for segment: DesignMutationPlanSegment,
        in context: DesignDatabaseRuntimeMutationRestoration
    ) throws(DesignDatabaseRuntimeMutationAdapterError)
        -> any DesignDatabaseRuntimePreparedMutation {
        _ = context
        do {
            guard validation.materializationPayloadDigest
                    == validation.segmentPayloadDigest else {
                throw DesignDatabaseRuntimeMutationAdapterError.invalidPayload(
                    reason: "The validated physical capsule is not the canonical segment payload."
                )
            }
            let materialization = try PhysicalDatabaseCanonicalDocument
                .materializeValidated(
                    canonicalData: Data(validation.materializationPayload)
                )
            guard UInt64(materialization.pages.count) == segment.expectedWriteCount,
                  materialization.facetRootDigest == segment.payloadDigest else {
                throw DesignDatabaseRuntimeMutationAdapterError.invalidPayload(
                    reason: "The materialized physical pages do not match the validated segment."
                )
            }
            return PhysicalPreparedMutation(
                segmentID: validation.segmentID,
                pages: materialization.pages,
                facetRootDigest: materialization.facetRootDigest,
                changeContributionDigest: materialization.facetRootDigest
            )
        } catch let error as DesignDatabaseRuntimeMutationAdapterError {
            throw error
        } catch {
            throw .invalidPayload(
                reason: "The validated physical input could not be materialized: \(error)"
            )
        }
    }

    private func validateRoots(
        _ state: PhysicalDatabaseState,
        context: DesignDatabaseRuntimeMutationValidation,
        diagnosticsDigest: ContentDigest
    ) throws(DesignDatabaseRuntimeMutationAdapterError) {
        guard state.sourceLogic.sourceRevision == context.baseRevision,
              state.sourcePDK.sourceRevision == context.baseRevision,
              state.sourceLibrary.sourceRevision == context.baseRevision else {
            throw .validationFailed(
                diagnostics: [DesignDiagnostic(
                    code: .trusted("PHYSICAL_DEPENDENCY_REVISION_MISMATCH"),
                    severity: .error,
                    summary: "Physical dependencies must bind the exact base revision."
                )],
                diagnosticsDigest: diagnosticsDigest
            )
        }
        let logicFacetID: DesignFacetID
        let pdkFacetID: DesignFacetID
        let libraryFacetID: DesignFacetID
        do {
            logicFacetID = try state.sourceLogic.sourceFacet.designFacetID
            pdkFacetID = try PDKDatabaseFacet.process.designFacetID
            libraryFacetID = try StandardCellLibraryDatabaseFacet.library.designFacetID
        } catch { throw .invalidPayload(reason: String(describing: error)) }
        let valid = context.baseFacetRoots.first(where: { $0.facetID == logicFacetID })?.digest == state.sourceLogic.sourceRootDigest
            && context.baseFacetRoots.first(where: { $0.facetID == pdkFacetID })?.digest == state.sourcePDK.sourceRootDigest
            && context.baseFacetRoots.first(where: { $0.facetID == libraryFacetID })?.digest == state.sourceLibrary.sourceRootDigest
        guard valid else {
            throw .validationFailed(
                diagnostics: [DesignDiagnostic(
                    code: .trusted("PHYSICAL_DEPENDENCY_ROOT_MISMATCH"),
                    severity: .error,
                    summary: "Physical dependency roots do not match the exact base revision."
                )],
                diagnosticsDigest: diagnosticsDigest
            )
        }
    }

    private func validateSemantics(
        _ state: PhysicalDatabaseState,
        pdk: PDKDatabaseProcessState,
        library: StandardCellLibraryState,
        diagnosticsDigest: ContentDigest
    ) throws(DesignDatabaseRuntimeMutationAdapterError) {
        let layerNumbers = Set(pdk.layers.map(\.number))
        var usedLayers = Set<Int>()
        usedLayers.formUnion(state.snapshot.pins.compactMap { $0.topPort?.layer })
        usedLayers.formUnion(state.snapshot.routes.flatMap { $0.segments.map(\.layer) })
        usedLayers.formUnion(state.snapshot.vias.flatMap { [$0.lowerLayer, $0.upperLayer] })
        usedLayers.formUnion(state.snapshot.fills.map(\.layer))
        usedLayers.formUnion(state.snapshot.powerStructures.map(\.layer))
        if let implementation = state.snapshot.implementationState {
            usedLayers.formUnion(implementation.tracks.map(\.layer))
            usedLayers.formUnion(implementation.clockRouteConstraints.map(\.layer))
        }
        let unknownLayers = usedLayers.subtracting(layerNumbers).sorted()
        let knownMasters = Set(library.views.flatMap(\.cellNames))
        let unknownMasters = Set(state.snapshot.cells.map(\.master))
            .subtracting(knownMasters)
            .sorted()
        var diagnostics: [DesignDiagnostic] = []
        if !unknownLayers.isEmpty {
            diagnostics.append(DesignDiagnostic(
                code: .trusted("PHYSICAL_PDK_LAYER_MISSING"),
                severity: .error,
                summary: "Physical layer numbers do not resolve in the exact PDK state.",
                detail: unknownLayers.map(String.init).joined(separator: ",")
            ))
        }
        if !unknownMasters.isEmpty {
            diagnostics.append(DesignDiagnostic(
                code: .trusted("PHYSICAL_LIBRARY_MASTER_MISSING"),
                severity: .error,
                summary: "Physical cell masters do not resolve in the exact standard-cell library.",
                detail: unknownMasters.joined(separator: ",")
            ))
        }
        guard diagnostics.isEmpty else {
            throw .validationFailed(diagnostics: diagnostics, diagnosticsDigest: diagnosticsDigest)
        }
    }
}
