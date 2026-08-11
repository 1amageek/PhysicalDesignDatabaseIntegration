import PhysicalDesignDatabaseSchema

public struct PhysicalSnapshotState: Sendable, Hashable, Codable {
    public let physical: PhysicalDatabaseState?
    public let invalidation: PhysicalFacetInvalidation?
    public var isSemanticallyCurrent: Bool { invalidation == nil }

    public init(physical: PhysicalDatabaseState?, invalidation: PhysicalFacetInvalidation?) {
        self.physical = physical
        self.invalidation = invalidation
    }
}
