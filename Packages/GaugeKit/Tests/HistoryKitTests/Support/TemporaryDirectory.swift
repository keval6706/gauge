import Foundation

/// Runs `body` with a fresh directory under the system temporary folder and removes the
/// directory afterwards, even when `body` throws, so no test touches Application Support.
/// It runs on the caller's actor, so `@MainActor` tests can use main-actor types in `body`.
func withTemporaryDirectory<T>(
    isolation: isolated (any Actor)? = #isolation, _ test: String = #function, _ body: (URL) async throws -> T
) async throws -> T {
    let name = String(test.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("gauge-history-tests", isDirectory: true)
        .appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    return try await body(directory)
}
