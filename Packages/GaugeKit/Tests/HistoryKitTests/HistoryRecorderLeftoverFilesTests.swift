import Foundation
import GaugeCore
import Testing

@testable import HistoryKit

/// Pins that turning history off deletes the files even when the store never opened, and that a
/// failed delete leaves history off.
@MainActor
@Suite struct HistoryRecorderLeftoverFilesTests {
    private struct DeleteFailed: Error {}

    /// Leaves a history file with one row in `directory`, as an earlier run would.
    private func leaveHistory(in directory: URL) async throws {
        let store = try HistoryStore(directory: directory)
        let point = HistoryPoint(time: recorderTestStart, min: 1, average: 1, max: 1, count: 1)
        try await store.write(
            [SeriesBucket(seriesKey: uploadKey, point: point)], flushedThrough: recorderTestStart,
            now: recorderTestStart)
    }

    private func fileExists(_ directory: URL, _ suffix: String = "") -> Bool {
        FileManager.default.fileExists(atPath: historyFile(in: directory).path + suffix)
    }

    @Test func turningOffDeletesLeftoverFilesWhenTheStoreNeverOpened() async throws {
        try await withTemporaryDirectory { directory in
            try await leaveHistory(in: directory)
            #expect(fileExists(directory))
            let recorder = HistoryRecorder(
                sources: [], clock: ManualClock(now: recorderTestStart).historyClock, isEnabled: false,
                openStore: { nil },
                deleteFiles: { try HistoryStore.deleteFiles(in: directory) })

            await recorder.setEnabled(true)
            #expect(!recorder.isAvailable)
            await recorder.setEnabled(false)

            for suffix in ["", "-wal", "-shm"] {
                #expect(!fileExists(directory, suffix))
            }
        }
    }

    @Test func aFailedDeleteKeepsHistoryOff() async {
        let recorder = HistoryRecorder(
            sources: [], clock: ManualClock(now: recorderTestStart).historyClock, isEnabled: true,
            openStore: { nil },
            deleteFiles: { throw DeleteFailed() })

        await recorder.setEnabled(false)

        #expect(!recorder.isEnabled)
        #expect(!recorder.isAvailable)
    }

    @Test func deletingFilesThatCantBeRemovedThrows() async throws {
        try await withTemporaryDirectory { directory in
            try await leaveHistory(in: directory)
            let permissions = [FileAttributeKey.posixPermissions: 0o555]
            try FileManager.default.setAttributes(permissions, ofItemAtPath: directory.path)
            defer {
                try? FileManager.default.setAttributes(
                    [.posixPermissions: 0o755], ofItemAtPath: directory.path)
            }
            #expect(throws: (any Error).self) { try HistoryStore.deleteFiles(in: directory) }
            #expect(fileExists(directory))
        }
    }

    @Test func storeDeleteFilesThrowsWhenTheFilesCantBeRemoved() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            try await store.write([], flushedThrough: 0, now: 0)
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
            defer {
                try? FileManager.default.setAttributes(
                    [.posixPermissions: 0o755], ofItemAtPath: directory.path)
            }
            await #expect(throws: (any Error).self) { try await store.deleteFiles() }
        }
    }
}
