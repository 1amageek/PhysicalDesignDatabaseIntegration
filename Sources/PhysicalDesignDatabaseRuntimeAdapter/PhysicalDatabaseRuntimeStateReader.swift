import CircuiteFoundation
import CircuiteFoundationCrypto
import Database
import DatabaseTypesFoundation
import DesignDatabaseRuntime
import Foundation
import PhysicalDesignDatabaseSchema

public struct PhysicalDatabaseRuntimeStateReader: Sendable {
    public init() {}

    public func read(
        expectedRoot: ContentDigest,
        from reads: DesignDatabaseRuntimeReadSnapshot,
        budget: PhysicalDatabaseReadBudget
    ) async throws -> PhysicalDatabaseState {
        var partition = DirectoryPath<PhysicalDatabaseFacetPage>()
        partition.set(PhysicalDatabaseFacetPage.fields.facetID, to: PhysicalDatabaseFacet.implementation.rawValue)
        partition.set(PhysicalDatabaseFacetPage.fields.documentDigest, to: expectedRoot.hexadecimalValue)
        var pages: [PhysicalDatabaseFacetPage] = []
        var continuation: DatabaseScanContinuation?
        repeat {
            let page = try await reads.scan(
                PhysicalDatabaseFacetPage.self,
                in: partition,
                after: continuation,
                limit: budget.pageFetchLimit
            )
            pages.append(contentsOf: page.items)
            guard pages.count <= budget.maximumPageCount else {
                throw PhysicalDatabaseReadError.pageBudgetExceeded(limit: budget.maximumPageCount)
            }
            continuation = page.continuation
        } while continuation != nil
        guard let first = pages.first else { throw PhysicalDatabaseReadError.missingFacetPages }
        let ordered = pages.sorted { $0.ordinal < $1.ordinal }
        guard first.pageCount == UInt64(ordered.count),
              ordered.allSatisfy({
                  $0.facetID == PhysicalDatabaseFacet.implementation.rawValue
                    && $0.pageCount == first.pageCount
                    && $0.documentByteCount == first.documentByteCount
                    && $0.documentDigest == first.documentDigest
              }) else { throw PhysicalDatabaseReadError.inconsistentPageMetadata }
        for (index, page) in ordered.enumerated() where page.ordinal != UInt64(index) {
            throw PhysicalDatabaseReadError.nonContiguousPages
        }
        var data = Data()
        if let capacity = Int(exactly: first.documentByteCount) { data.reserveCapacity(capacity) }
        else { throw PhysicalDatabaseReadError.inconsistentPageMetadata }
        for page in ordered {
            page.payload.withUnsafeBytes { data.append($0.bindMemory(to: UInt8.self)) }
        }
        guard UInt64(data.count) == first.documentByteCount else {
            throw PhysicalDatabaseReadError.byteCountMismatch(expected: first.documentByteCount, actual: UInt64(data.count))
        }
        let actual = try SHA256ContentDigester().digest(data: data)
        guard actual == expectedRoot else {
            throw PhysicalDatabaseReadError.facetRootMismatch(expected: expectedRoot, actual: actual)
        }
        do { return try PhysicalDatabaseCanonicalCodec.decode(data) }
        catch let error { throw PhysicalDatabaseReadError.decodeFailed(error) }
    }
}
