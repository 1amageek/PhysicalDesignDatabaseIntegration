import CircuiteFoundation
import DesignDatabaseCore

public enum PhysicalDatabaseFacet: String, Sendable, Hashable, Codable, CaseIterable {
    case implementation = "physical.implementation"

    public var designFacetID: DesignFacetID {
        get throws { try DesignFacetID(rawValue: rawValue) }
    }
}
