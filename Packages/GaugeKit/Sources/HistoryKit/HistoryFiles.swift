import Foundation
import GaugeCore
import os

/// Opens the history database file, and replaces or moves it aside when it can't be used (spec §5.7).
enum HistoryFiles {
    private static let logger = Log.logger(category: "history")

    static func openDatabase(at url: URL) throws -> SQLiteDatabase {
        do {
            let database = try SQLiteDatabase(url: url)
            switch try HistorySchema.open(database) {
            case .ready:
                return database
            case .newer(let version):
                database.close()
                logger.notice("History schema \(version, privacy: .public) is newer than this Gauge; moving it aside")
                moveAside(url)
            }
        } catch let error as HistoryStoreError where error.isCorruption {
            logger.error("History database is damaged, starting fresh: \(String(describing: error), privacy: .public)")
            removeFiles(of: url)
        }
        return try freshDatabase(at: url)
    }

    static func freshDatabase(at url: URL) throws -> SQLiteDatabase {
        let database = try SQLiteDatabase(url: url)
        guard try HistorySchema.open(database) == .ready else {
            throw HistoryStoreError.cantOpen("A fresh history database reports a newer schema")
        }
        return database
    }

    /// The database file and SQLite's companion files.
    private static func fileSet(of url: URL) -> [URL] {
        ["", "-wal", "-shm"].map { URL(fileURLWithPath: url.path + $0) }
    }

    static func removeFiles(of url: URL) {
        for file in fileSet(of: url) where FileManager.default.fileExists(atPath: file.path) {
            do {
                try FileManager.default.removeItem(at: file)
            } catch {
                logger.error("Couldn't delete \(file.lastPathComponent, privacy: .public): \(error, privacy: .public)")
            }
        }
    }

    /// Moves the file set to `History.unsupported.sqlite`, replacing any earlier one.
    private static func moveAside(_ url: URL) {
        let aside = url.deletingLastPathComponent().appendingPathComponent(HistoryStore.unsupportedFileName)
        removeFiles(of: aside)
        for (source, target) in zip(fileSet(of: url), fileSet(of: aside))
        where FileManager.default.fileExists(atPath: source.path) {
            do {
                try FileManager.default.moveItem(at: source, to: target)
            } catch {
                let name = source.lastPathComponent
                logger.error("Couldn't move \(name, privacy: .public) aside: \(error, privacy: .public)")
            }
        }
    }
}
