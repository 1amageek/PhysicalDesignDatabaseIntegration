import Foundation

public enum PhysicalDatabaseCanonicalCodec {
    public static func encode(_ state: PhysicalDatabaseState) throws(PhysicalDatabaseSchemaError) -> Data {
        try state.validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        do { return try encoder.encode(state) }
        catch { throw .encodingFailed(reason: String(describing: error)) }
    }

    public static func decode(
        _ data: Data,
        requireCanonicalEncoding: Bool = true
    ) throws(PhysicalDatabaseSchemaError) -> PhysicalDatabaseState {
        let state: PhysicalDatabaseState
        do { state = try JSONDecoder().decode(PhysicalDatabaseState.self, from: data) }
        catch { throw .decodingFailed(reason: String(describing: error)) }
        try state.validate()
        if requireCanonicalEncoding, try encode(state) != data { throw .nonCanonicalPayload }
        return state
    }
}
