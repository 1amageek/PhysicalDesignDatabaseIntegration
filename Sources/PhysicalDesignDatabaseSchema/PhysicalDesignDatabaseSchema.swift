import CircuiteFoundation
import DesignDatabaseCore

public enum PhysicalDesignDatabaseSchema {
    public static let adapterVersion = "1.0.0"
    public static let bindingManifest = """
    lsi.physical-design-database-schema/v1
    entity=PhysicalDatabaseFacetPage
    directory=design-database/physical-facets/{facetID}/{documentDigest}/pages
    fields=id,facetID,ordinal,pageCount,documentByteCount,documentDigest,payload
    facets=physical.implementation
    sourceBinding=exact-gate+pdk+standard-cell
    canonicalState=floorplan+placement+cts+route+power+eco
    proofAndVerdict=evidence-only
    pageByteCount=65536
    """

    public static var schemaID: DesignSchemaID {
        get throws { try DesignSchemaID(rawValue: "lsi.physical") }
    }
}
