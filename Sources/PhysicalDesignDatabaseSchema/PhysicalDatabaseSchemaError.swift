public enum PhysicalDatabaseSchemaError: Error, Sendable, Hashable {
    case unsupportedSchemaVersion(Int)
    case invalidSourceBinding(reason: String)
    case invalidSourceArtifactDescriptor
    case executionEvidenceMustRemainExternal
    case invalidSnapshot([String])
    case nonCanonicalOrdering
    case encodingFailed(reason: String)
    case decodingFailed(reason: String)
    case nonCanonicalPayload
    case invalidPageByteCount(Int)
    case pageCountOverflow
}
