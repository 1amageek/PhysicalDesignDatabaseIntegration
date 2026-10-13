import DesignDatabaseCore

enum PhysicalRuntimeTestError: Error {
    case expectedCommit
    case expectedRoot
    case expectedRejection
    case unexpectedCommitResult(DesignCommitResult)
}
