import PhysicalDesignCore
import LogicDesignDatabaseRuntimeAdapter
import LogicDesignDatabaseSchema
import LogicIR
import PDKCore
import PDKDesignDatabaseRuntimeAdapter
import PDKDesignDatabaseSchema
import StandardCellLibraryDesignDatabaseRuntimeAdapter
import StandardCellLibraryDesignDatabaseSchema
import CircuiteFoundation
import CircuiteFoundationCrypto
import Database
import DesignDatabaseCore
import DesignDatabaseRuntime
import Foundation
import PhysicalDesignDatabaseSchema
import PhysicalDesignDatabaseRuntimeAdapter
import Testing

@Suite(.timeLimit(.minutes(1)))
struct PhysicalDatabaseRuntimeTests {
    @Test func exactDependenciesPublicationAndBoundedReadLifecycle() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("physical-runtime-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: directory) }
            catch { Issue.record("The SQLite fixture could not remove its directory: \(error)") }
        }
        let containers = PhysicalSQLiteTestContainerProvider(
            path: directory.appendingPathComponent("database.sqlite").path
        )
        let authorizer = PhysicalReadTestAuthorizer()
        let registration = try DesignDatabaseRuntimeRegistrationBuilder().build(
            schemaVersion: Schema.Version(1, 0, 0),
            contributions: [
                PDKDesignDatabaseRuntimeAdapter().contribution(),
                StandardCellLibraryDesignDatabaseRuntimeAdapter().contribution(),
                LogicDesignDatabaseRuntimeAdapter().contribution(),
                PhysicalDesignDatabaseRuntimeAdapter().contribution(),
            ]
        )
        let locator = try DesignDatabaseLocator(namespace: "tests", segments: ["physical-integration"])
        let databaseID = try DesignDatabaseID(high: 81, low: 82)
        let scope = try DesignAuthorizationSubjectScopeID(high: 83, low: 84)
        let capabilities = try DesignCapabilitySet([])
        let provider = DesignDatabaseRuntimeProvider(
            registration: registration, containerProvider: containers,
            authorizationSubjectScopeID: scope,
            creationRequestedAuthorization: DesignDatabaseAuthorizationGrantSet([
                .read, .proposeCandidate, .inspectOwnOperationOutcome, .retain,
            ]), authorizer: authorizer
        )
        let genesisRequest = try DesignDatabaseRuntimeGenesisRequest(
            locator: locator, databaseID: databaseID,
            genesisRevisionID: DesignRevisionID(high: 0, low: 1),
            authorizationSubjectScopeID: scope,
            operationID: DesignDatabaseOperationID(rawValue: "create-physical"),
            declaredFeatureCapabilities: capabilities,
            initialSchemaBundle: registration.designSchemaBundle,
            registrationDigest: registration.registrationDigest
        )
        let handle = try await provider.create(DesignDatabaseCreateRequest(
            locator: locator, databaseID: databaseID,
            genesisRevisionID: genesisRequest.genesisRevisionID,
            operationID: genesisRequest.operationID,
            initialSchemaBundle: registration.designSchemaBundle,
            declaredFeatureCapabilities: capabilities, requestDigest: genesisRequest.requestDigest
        ))
        defer {
            _ = await handle.close()
            _ = await provider.close()
        }
        let closedGenesis = try await handle.openSnapshot(at: handle.genesisRevision)
        let absent = try await PhysicalDesignDatabaseSnapshotReader().readState(
            from: closedGenesis, budget: PhysicalDatabaseReadBudget()
        )
        #expect(absent.physical == nil && absent.invalidation == nil)
        #expect(await closedGenesis.close() == .closed)
        do {
            _ = try await PhysicalDesignDatabaseSnapshotReader().readState(
                from: closedGenesis, budget: PhysicalDatabaseReadBudget()
            )
            Issue.record("A closed absent Physical facet returned successful state.")
        } catch DesignDatabaseRuntimeReadError.snapshotClosed {}

        let inputs = try PhysicalRuntimeInputs()
        let pdkReceipt = try await publish(.pdk(inputs.pdk), at: handle.genesisRevision,
            operation: "publish-pdk", handle: handle)
        let pdkRoot = try root(PDKDatabaseFacet.process.designFacetID, in: pdkReceipt)
        let library = try StandardCellLibraryState(libraryID: "fixture-library", pdk: inputs.pdk,
            sourcePDK: PDKDatabaseFacetSourceBinding(sourceRevision: pdkReceipt.candidateRevision, sourceRootDigest: pdkRoot),
            views: inputs.views)
        let libraryReceipt = try await publish(.library(library), at: pdkReceipt.candidateRevision,
            operation: "publish-library", handle: handle)
        let rtlReceipt = try await publish(.logic(.rtl(inputs.rtl)), at: libraryReceipt.candidateRevision,
            operation: "publish-rtl", handle: handle)
        let rtlRoot = try root(LogicDatabaseFacet.rtl.designFacetID, in: rtlReceipt)
        let gateReceipt = try await publish(.logic(.gate(inputs.gate, sourceRTL:
            LogicDatabaseFacetSourceBinding(sourceRevision: rtlReceipt.candidateRevision, sourceFacet: .rtl, sourceRootDigest: rtlRoot))),
            at: rtlReceipt.candidateRevision, operation: "publish-gate", handle: handle)
        let gateRoot = try root(LogicDatabaseFacet.gate.designFacetID, in: gateReceipt)
        let libraryRoot = try root(StandardCellLibraryDatabaseFacet.library.designFacetID, in: gateReceipt)
        func physical(revision: DesignRevisionReference? = nil,
            wrong: PhysicalFacetInvalidation.Dependency? = nil,
            snapshot: PhysicalDesignSnapshot? = nil, pdk: ContentDigest? = nil) throws -> PhysicalDatabaseState {
            let revision = revision ?? gateReceipt.candidateRevision
            return try PhysicalDatabaseState(sourceLogic: LogicDatabaseExactFacetBinding(sourceRevision: revision,
                sourceFacet: .gate, sourceRootDigest: wrong == .logic ? inputs.designArtifact.digest : gateRoot),
                sourcePDK: PDKDatabaseFacetSourceBinding(sourceRevision: revision,
                    sourceRootDigest: wrong == .pdk ? inputs.designArtifact.digest : pdk ?? pdkRoot),
                sourceLibrary: StandardCellLibraryFacetSourceBinding(sourceRevision: revision,
                    sourceRootDigest: wrong == .standardCellLibrary ? inputs.designArtifact.digest : libraryRoot),
                sourceArtifact: inputs.designArtifact, snapshot: snapshot ?? inputs.snapshot)
        }
        for dependency in [PhysicalFacetInvalidation.Dependency.logic, .pdk, .standardCellLibrary] {
            try await expectRefusal(.physical(physical(wrong: dependency)), at: gateReceipt.candidateRevision,
                operation: "wrong-root-\(dependency.rawValue)", code: "PHYSICAL_DEPENDENCY_ROOT_MISMATCH", handle: handle)
        }
        try await expectRefusal(.physical(physical(revision: handle.genesisRevision)), at: gateReceipt.candidateRevision,
            operation: "wrong-revision", code: "PHYSICAL_DEPENDENCY_REVISION_MISMATCH", handle: handle)
        try await expectRefusal(.physical(physical(revision: handle.genesisRevision)), at: handle.genesisRevision,
            operation: "missing-source-roots", code: "PHYSICAL_DEPENDENCY_ROOT_MISMATCH", handle: handle)
        var unknownLayer = inputs.snapshot
        unknownLayer.routes[0].segments[0].layer = 99
        try await expectRefusal(.physical(physical(snapshot: unknownLayer)), at: gateReceipt.candidateRevision,
            operation: "unknown-layer", code: "PHYSICAL_PDK_LAYER_MISSING", handle: handle)
        var unknownMaster = inputs.snapshot
        unknownMaster.cells[0].master = "unknown-master"
        try await expectRefusal(.physical(physical(snapshot: unknownMaster)), at: gateReceipt.candidateRevision,
            operation: "unknown-master", code: "PHYSICAL_LIBRARY_MASTER_MISSING", handle: handle)
        // The inherited library's older revision remains valid for unchanged PDK content.
        let admitted = try physical()
        let physicalReceipt = try await publish(.physical(admitted), at: gateReceipt.candidateRevision,
            operation: "publish-physical", handle: handle)
        let reader = PhysicalDesignDatabaseSnapshotReader()
        let candidate = try await handle.openSnapshot(at: physicalReceipt.candidateRevision)
        defer { _ = await candidate.close() }
        let current = try await reader.readState(from: candidate, budget: PhysicalDatabaseReadBudget())
        #expect(current.physical == admitted && current.invalidation == nil && current.isSemanticallyCurrent)
        let stored = try #require(current.physical?.snapshot)
        #expect(stored.schemaVersion == 2)
        #expect(stored.nets == admitted.snapshot.nets && stored.antennaRepairs == admitted.snapshot.antennaRepairs)
        let unknown = try #require(stored.nets.first { $0.id == "signal" })
        #expect(unknown.antennaRatio == nil && unknown.maximumAntennaRatio == nil)
        let unavailable = try #require(stored.antennaRepairs.first { $0.id == "unavailable" })
        #expect(unavailable.previousRatio == nil && unavailable.resultingRatio == nil)
        #expect(unavailable.ratioStatus == .unavailableFromNativeRuleVerdict)
        #expect(unavailable.satisfiedRuleIDs == ["antenna-rule-b", "antenna-rule-a"])
        let legacy = try #require(stored.antennaRepairs.first { $0.id == "legacy" })
        #expect(legacy.previousRatio == 12 && legacy.resultingRatio == 8 && legacy.ratioStatus == .legacyUnverified)
        let unspecified = try #require(stored.antennaRepairs.first { $0.id == "unspecified" })
        #expect(unspecified.ratioStatus == nil && unspecified.satisfiedRuleIDs == nil)

        let document = try PhysicalDatabaseCanonicalDocument(state: admitted)
        let canonicalByteCount = try PhysicalDatabaseCanonicalCodec.encode(admitted).count
        let exactBudget = try PhysicalDatabaseReadBudget(maximumDocumentByteCount: canonicalByteCount)
        #expect(try await reader.readState(from: candidate, budget: exactBudget) == current)
        do {
            _ = try await reader.readState(from: candidate, budget: PhysicalDatabaseReadBudget(maximumDocumentByteCount: canonicalByteCount - 1))
            Issue.record("Physical bytes exceeded the caller limit.")
        } catch PhysicalDatabaseReadError.documentByteBudgetExceeded {}
        let originalPage = try #require(document.pages.first)
        #expect(document.pages.count == 1)
        var corruptPage = originalPage
        corruptPage.documentByteCount = UInt64.max
        try await containers.rewritePhysicalPage(corruptPage)
        do {
            _ = try await reader.readState(from: candidate, budget: exactBudget)
            Issue.record("Unbounded Physical metadata reached buffer reservation.")
        } catch PhysicalDatabaseReadError.documentByteBudgetExceeded {}
        corruptPage.documentByteCount = 1
        try await containers.rewritePhysicalPage(corruptPage)
        do {
            _ = try await reader.readState(from: candidate, budget: PhysicalDatabaseReadBudget(maximumDocumentByteCount: 1))
            Issue.record("Physical payload exceeded cumulative byte admission.")
        } catch PhysicalDatabaseReadError.documentByteBudgetExceeded {}
        corruptPage = originalPage
        corruptPage.documentByteCount -= 1
        try await containers.rewritePhysicalPage(corruptPage)
        do {
            _ = try await reader.readState(from: candidate, budget: exactBudget)
            Issue.record("Physical bytes did not match the complete payload.")
        } catch PhysicalDatabaseReadError.byteCountMismatch {}
        corruptPage = originalPage
        corruptPage.payload = ByteString(repeating: 0, count: originalPage.payload.count)
        try await containers.rewritePhysicalPage(corruptPage)
        do {
            _ = try await reader.readState(from: candidate, budget: exactBudget)
            Issue.record("Physical payload corruption passed its exact root.")
        } catch PhysicalDatabaseReadError.facetRootMismatch {}
        corruptPage = originalPage
        corruptPage.ordinal = 1
        try await containers.rewritePhysicalPage(corruptPage)
        do {
            _ = try await reader.readState(from: candidate, budget: exactBudget)
            Issue.record("Noncontiguous Physical pages were accepted.")
        } catch PhysicalDatabaseReadError.nonContiguousPages {}
        try await containers.rewritePhysicalPage(originalPage)
        #expect(await candidate.close() == .closed)
        var changedGate = inputs.gate
        changedGate.modules[0].nets[0].name = "changed-clk"
        let changedLogic = try await publish(.logic(.gate(changedGate, sourceRTL:
            LogicDatabaseFacetSourceBinding(sourceRevision: physicalReceipt.candidateRevision, sourceFacet: .rtl, sourceRootDigest: rtlRoot))),
            at: physicalReceipt.candidateRevision, operation: "change-gate", handle: handle)
        let changedLibrary = try StandardCellLibraryState(libraryID: "fixture-library", pdk: inputs.pdk,
            sourcePDK: PDKDatabaseFacetSourceBinding(sourceRevision: physicalReceipt.candidateRevision, sourceRootDigest: pdkRoot),
            views: inputs.views, metadata: ["change": "library"])
        let libraryChange = try await publish(.library(changedLibrary), at: physicalReceipt.candidateRevision,
            operation: "change-library", handle: handle)
        var changedManifest = inputs.manifest
        changedManifest.version = "2.0.0"
        let changedPDK = try PDKDatabaseProcessState(manifest: changedManifest,
            manifestArtifact: inputs.pdk.manifestArtifact, assetArtifacts: inputs.assetArtifacts)
        let pdkChange = try await publish(.pdk(changedPDK), at: physicalReceipt.candidateRevision,
            operation: "change-pdk", handle: handle)
        let changedPDKRoot = try root(PDKDatabaseFacet.process.designFacetID, in: pdkChange)
        try await expectRefusal(.physical(physical(revision: pdkChange.candidateRevision, pdk: changedPDKRoot)),
            at: pdkChange.candidateRevision, operation: "transitive-pdk-mismatch",
            code: "PHYSICAL_TRANSITIVE_PDK_MISMATCH", handle: handle)
        for (receipt, dependency) in [(changedLogic, PhysicalFacetInvalidation.Dependency.logic),
                                     (libraryChange, .standardCellLibrary), (pdkChange, .pdk)] {
            let staleSnapshot = try await handle.openSnapshot(at: receipt.candidateRevision)
            defer { _ = await staleSnapshot.close() }
            let stale = try await reader.readState(from: staleSnapshot, budget: exactBudget)
            #expect(stale.physical == admitted && stale.invalidation?.dependency == dependency && !stale.isSemanticallyCurrent)
            #expect(stale.invalidation?.observedRevision == receipt.candidateRevision)
            #expect(await staleSnapshot.close() == .closed)
        }
        #expect(try await handle.resolve(.named(.main)) == handle.genesisRevision)
        let retainOperation = try DesignDatabaseOperationID(rawValue: "retain-physical")
        let claimID = try DesignRevisionRetentionID(rawValue: "exact-physical-input")
        let reason = try DesignRevisionRetentionReason(rawValue: "domain-input")
        let retention = DesignRevisionRetentionRequest(operationID: retainOperation, claimID: claimID,
            revision: physicalReceipt.candidateRevision, reason: reason, evidenceDigest: document.facetRootDigest,
            requestDigest: try DesignRevisionRetentionDigest.retainingRequest(operationID: retainOperation,
                claimID: claimID, revision: physicalReceipt.candidateRevision, reason: reason,
                evidenceDigest: document.facetRootDigest, using: SHA256ContentDigester()))
        guard case .applied = try await handle.retain(retention) else { throw PhysicalRuntimeTestError.expectedCommit }
        #expect(await handle.close() == .closed)
        #expect(await provider.close() == .closed)
        let reopenedProvider = DesignDatabaseRuntimeProvider(registration: registration,
            containerProvider: containers, authorizationSubjectScopeID: scope,
            creationRequestedAuthorization: DesignDatabaseAuthorizationGrantSet([.read]), authorizer: authorizer)
        let reopened = try await reopenedProvider.open(DesignDatabaseOpenRequest(locator: locator,
            expectedDatabaseID: databaseID, requiredFeatureCapabilities: capabilities,
            requestedAuthorization: DesignDatabaseAuthorizationGrantSet([.read])))
        defer {
            _ = await reopened.close()
            _ = await reopenedProvider.close()
        }
        let retained = try #require(await reopened.currentRetentionClaim(claimID: claimID))
        #expect(retained.revision == physicalReceipt.candidateRevision && retained.ownerSubjectScopeID == scope)
        #expect(retained.generation == 1 && retained.state == .active)
        let retainedSnapshot = try await reopened.openSnapshot(at: retained.revision)
        defer { _ = await retainedSnapshot.close() }
        #expect(try await reader.readState(from: retainedSnapshot, budget: exactBudget) == current)
        #expect(await retainedSnapshot.close() == .closed)
        await authorizer.setReadAllowed(false)
        do {
            _ = try await reopened.openSnapshot(at: retained.revision)
            Issue.record("Revoked Physical read admission opened a new snapshot.")
        } catch DesignDatabaseError.unauthorized {}
        #expect(await reopened.close() == .closed)
        #expect(await reopenedProvider.close() == .closed)
    }

    private func plan(_ mutation: PhysicalRuntimeMutation, at revision: DesignRevisionReference,
        handle: any DesignDatabaseHandle) async throws -> DesignMutationPlan {
        let snapshot = try await handle.openSnapshot(at: revision)
        defer { #expect(await snapshot.close() == .closed) }
        return try await mutation.compile(at: snapshot)
    }

    private func submission(_ plan: DesignMutationPlan, operation: String) throws -> DesignCommitSubmission {
        let operationID = try DesignDatabaseOperationID(rawValue: operation)
        return DesignCommitSubmission(operationID: operationID, plan: plan,
            requestDigest: try DesignMutationPlanDigest.request(operationID: operationID,
                planDigest: plan.planDigest, using: SHA256ContentDigester()))
    }

    private func publish(_ mutation: PhysicalRuntimeMutation, at revision: DesignRevisionReference,
        operation: String, handle: any DesignDatabaseHandle) async throws -> DesignCommitReceipt {
        let result = try await handle.submit(submission(plan(mutation, at: revision, handle: handle), operation: operation))
        guard case .committed(let receipt) = result else { throw PhysicalRuntimeTestError.unexpectedCommitResult(result) }
        return receipt
    }

    private func expectRefusal(_ mutation: PhysicalRuntimeMutation, at revision: DesignRevisionReference,
        operation: String, code: String, handle: any DesignDatabaseHandle) async throws {
        let request = try await submission(plan(mutation, at: revision, handle: handle), operation: operation)
        guard case .rejected(let rejection) = try await handle.submit(request),
              case .validationFailed(let diagnostics, _) = rejection.reason else { throw PhysicalRuntimeTestError.expectedRejection }
        #expect(diagnostics.contains { $0.code.rawValue == code })
        #expect(try await handle.commitStatus(operation: rejection.operation, requestDigest: request.requestDigest) == .rejected(rejection))
    }

    private func root(_ facet: DesignFacetID, in receipt: DesignCommitReceipt) throws -> ContentDigest {
        guard let root = receipt.facetRoots.first(where: { $0.facetID == facet })?.digest else { throw PhysicalRuntimeTestError.expectedRoot }
        return root
    }
}
