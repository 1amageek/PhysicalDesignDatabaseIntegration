import PDKDesignDatabaseSchema

enum PhysicalTransitivePDKCompatibility {
    static func matches(
        physical: PDKDatabaseFacetSourceBinding,
        library: PDKDatabaseFacetSourceBinding
    ) -> Bool {
        physical.sourceRevision.databaseID == library.sourceRevision.databaseID
            && physical.sourceRootDigest == library.sourceRootDigest
    }
}
