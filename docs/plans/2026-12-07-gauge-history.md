# Gauge Long-Term History Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Tasks run **in order** on the single branch `feat/foundation`; each task depends on the Interfaces of the ones before it.

**Goal:** Record every shown item's values in the background into a local SQLite file with four min/avg/max tiers (2 s for 1 h, 1 min for 24 h, 5 min for 7 d, 30 min for 30 d), and show them in a native Swift Charts history window opened from each dropdown's graph.

**Architecture:** `GaugeCore` gains the shared value types (`HistoryRange`, `HistoryValue`, `HistoryPoint`, `HistorySource`) and an after-sample phase on `Sampler`. A new `HistoryKit` module holds the `HistoryStore` actor (system `libsqlite3`) and the `@MainActor` `HistoryRecorder`, which pulls `historyValues()` from every running feature after each tick and flushes every 30 s. `GaugeUI` gets the generic history window and `HistoryChartSpec`. Each feature declares its charts and values, and the app hosts the window in an `NSPanel`.

**Tech Stack:** Swift 6 (strict concurrency), SwiftUI, Swift Charts (`AXChartDescriptorRepresentable`), SQLite3 from the macOS SDK, AppKit `NSPanel`, Swift Testing, SwiftPM.

**Spec:** `docs/specs/2026-12-07-history-design.md` (§3 is binding). The style authority is `docs/specs/2026-12-07-native-ui-design.md`; never edit it.

## Global Constraints

- Apple Silicon only, macOS 14+, Swift 6 language mode, strict concurrency, no compiler warnings.
- Stay on the branch `feat/foundation`: no other branches, no worktrees, no push.
- Other agents commit on this branch at the same time. Stage only your own paths with explicit `git add <path>`; never `git add -A`/`-a`, `stash` or `reset`. If `.git/index.lock` exists, wait and retry.
- No new third-party dependency. SQLite comes from the SDK (`import SQLite3`, `linkerSettings: [.linkedLibrary("sqlite3")]`) and only `HistoryKit` imports it.
- History never leaves the Mac: no network code in `HistoryKit` or the history UI.
- Record only values the running features already read every tick (spec §5.4). Never record anything that needs Location or another permission (Wi-Fi name, public address, process lists).
- Tiers (raw values are stored and never change): `hour = 0` 2 s / 3 600 s; `day = 1` 60 s / 86 400 s; `week = 2` 300 s / 604 800 s; `month = 3` 1 800 s / 2 592 000 s. Gap threshold `max(3 × resolution, 15 s)`.
- Series keys never change once shipped: `network.upload`, `network.download`, `cpu.total`, `memory.used`, `memory.pressure`, `temperature.hottest`, `temperature.<category rawValue>`, `fans.<index>`, `disk.read`, `disk.write`, `battery.charge`, `battery.power`. Settings key: `history.enabled` (default `true`).
- Store file: `<Application Support>/<bundle id>/History.sqlite`. Schema version 1 in `PRAGMA user_version`.
- Dependency rules from `docs/ARCHITECTURE.md` still hold: `GaugeCore` and `HistoryKit` import no SwiftUI or AppKit; feature modules never import `HistoryKit` or each other.
- User-facing strings go in the module's String Catalog (`bundle: .module`, or the feature's `.<name>Feature` helper). Every `public` symbol has a `///` doc comment.
- Swift Testing, TDD. Inject the clock everywhere (`HistoryClock`). Tests that touch disk use a per-test temporary directory removed in `defer`; settings tests use the stable `test.gauge.<Suite>.<test>` suite and `removePersistentDomain` in `defer`. No test writes to `~/Library/Application Support` or leaves a `test.gauge.<UUID>` defaults domain.
- Files under 400 lines, functions under 50, named constants rather than magic numbers. `scripts/lint.sh` passes.
- Commit messages follow Conventional Commits and carry no attribution or `Co-Authored-By` lines.

## Review Focus

1. **Sleep, wake and gaps.** After a Mac sleeps for 20 minutes the chart shows a break, not a line across it, and the first rate after wake is not an average spread over the sleep. The same holds for each sampling interval (1, 2 and 5 s). Tests: `skipsFirstTickAfterWake` (Task 3), `fiveSecondTicksDoNotSplitSegments` and `sleepGapSplitsSegments` (Task 1).
2. **Clock set backward or time zone changed.** Setting the clock back an hour, or relaunching after the clock moved back while Gauge was quit, neither duplicates nor mixes buckets. Times are labelled in local time. Tests: `backwardClockJumpPurgesFutureRows`, `launchAfterClockMovedBackPurges` (Task 3), `purgeRemovesRowsAfterNowInEveryTier` (Task 2).
3. **Bad store file or bad disk.** A garbage file, a file from a newer Gauge, or a store whose writes fail must never crash Gauge or block the main actor. It starts fresh (or keeps a bounded buffer) and logs. Tests: `garbageFileIsReplacedWithFreshStore`, `newerSchemaIsMovedAside` (Task 2), `bufferIsCappedWhileWritesFail` (Task 3).
4. **Stale, hidden or failing features.** A feature whose read failed, or which isn't running because its item is hidden, records nothing, rather than repeating its last value. Tests: `staleSourcesRecordNothing` (Task 3), `historyValuesAreEmptyWhileStopped` and `historyValuesAreEmptyWhenStale` (Task 6, and the same per feature in Tasks 7–8).
5. **Turning history off or clearing it mid-flight.** Nothing written before Clear History or "Keep history" off survives it, including buckets still in memory and a flush already in flight. Tests: `clearDropsBufferedBuckets`, `disablingDeletesHistoryAndStopsRecording` (Task 3).

---

## Stage 1: recorder, store, settings and the Network chart

### Task 1: History vocabulary in GaugeCore, after-sample phase, settings key

**Files:**
- Create: `Packages/GaugeKit/Sources/GaugeCore/History/HistoryRange.swift`, `History/HistoryValue.swift` (`HistoryValue`, `HistoryPoint`), `History/HistorySource.swift` (`HistorySource`, `HistoryFreshness`), `History/HistorySegments.swift`
- Modify: `Packages/GaugeKit/Sources/GaugeCore/Sampler.swift`, `Packages/GaugeKit/Sources/GaugeCore/SettingsStore.swift`, `Packages/GaugeKit/Sources/GaugeUI/Feature.swift`
- Test: `Packages/GaugeKit/Tests/GaugeCoreTests/HistoryRangeTests.swift`, `HistorySegmentsTests.swift`, `HistoryFreshnessTests.swift`; add to `SamplerTests.swift` and `SettingsStoreTests.swift`

**Interfaces:**
- Consumes: `FeatureID`, `Sampler`, `SamplerSubscription`, `SettingsStore`.
- Produces:
  ```swift
  public enum HistoryRange: Int, CaseIterable, Sendable, Identifiable {  // raw value = stored tier
      case hour = 0, day = 1, week = 2, month = 3
      public var id: Int { get }
      public var resolution: Int64 { get }     // 2, 60, 300, 1800
      public var retention: Int64 { get }      // 3600, 86_400, 604_800, 2_592_000
      public var gapThreshold: Int64 { get }   // max(3 * resolution, 15)
      public var finer: HistoryRange? { get }  // nil, .hour, .day, .week
      public var title: LocalizedStringResource { get } // "1 Hour", "24 Hours", "7 Days", "30 Days" (GaugeCore catalog)
      public func bucketStart(_ time: Int64) -> Int64   // floor to a multiple of resolution
  }
  public struct HistoryValue: Sendable, Equatable { public let seriesKey: String; public let value: Double
      public init(_ seriesKey: String, _ value: Double) }
  public struct HistoryPoint: Sendable, Equatable {
      public let time: Int64          // bucket start, Unix seconds UTC
      public let min, average, max: Double
      public let count: Int
      public var date: Date { get }
      public init(time: Int64, min: Double, average: Double, max: Double, count: Int) }
  @MainActor public protocol HistorySource: AnyObject {
      var historySourceID: FeatureID { get }
      /// Fresh values since the last call; [] when not running, stale or unavailable.
      func historyValues() -> [HistoryValue] }
  public struct HistoryFreshness: Sendable { public init()
      public mutating func isFresh(_ stamp: Int) -> Bool }  // true once for each new stamp
  public enum HistorySegments {
      public static func split(_ points: [HistoryPoint], gapThreshold: Int64) -> [[HistoryPoint]] }
  public enum SamplerPhase: Sendable { case sample, afterSample }
  // Sampler: subscribe(phase: SamplerPhase = .sample, _ handler:) -> SamplerSubscription
  // SettingsStore: public var keepsHistory: Bool   // "history.enabled", default true
  // GaugeUI: public protocol Feature: HistorySource; extension default
  //   historySourceID == Self.id and historyValues() == []
  ```
  GaugeCore has no String Catalog today. Add `Sources/GaugeCore/Resources/Localizable.xcstrings` and `resources: [.process("Resources/Localizable.xcstrings")]` to the `GaugeCore` target for the four range titles.

- [ ] **Step 1: Write the failing tests**
  - `HistoryRangeTests`:
    - `tiersMatchTheSpec`: resolution, retention and gapThreshold for all four as in Global Constraints; `HistoryRange.allCases.map(\.rawValue) == [0, 1, 2, 3]`; `.hour.finer == nil`, `.month.finer == .week`.
    - `bucketStartFloorsToResolution`: `.day.bucketStart(119) == 60`, `.day.bucketStart(120) == 120`, `.hour.bucketStart(-1) == -2`.
  - `HistorySegmentsTests` (points built with a helper `point(_ time: Int64)`):
    - `contiguousPointsStayInOneSegment`: times 0, 2, 4 with threshold 15 give 1 segment of 3.
    - `fiveSecondTicksDoNotSplitSegments`: times 0, 6, 12, 18 (tier-0 buckets at a 5 s interval) with `.hour.gapThreshold` give 1 segment.
    - `sleepGapSplitsSegments`: times 0, 2, 1_202, 1_204 with threshold 15 give segments of 2 and 2.
    - `emptyInputGivesNoSegments`.
  - `HistoryFreshnessTests`: `sameStampIsFreshOnce`: `isFresh(1) == true`, then `isFresh(1) == false`, then `isFresh(2) == true`.
  - `SamplerTests`: `afterSampleHandlersRunAfterEverySampleHandler`: subscribe an `.afterSample` handler first, then two `.sample` handlers that append to a log; after one tick the log is `["a", "b", "after"]` with `"a"`/`"b"` in either order and `"after"` last.
  - `SettingsStoreTests`: `keepsHistoryDefaultsToOnAndPersists`: `true` by default; after setting `false`, a new `SettingsStore` on the same suite reads `false` and the key is `"history.enabled"`.
- [ ] **Step 2: Run** `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-history-1 --filter GaugeCoreTests`. Expected: build fails, `HistoryRange` undefined.
- [ ] **Step 3: Implement** the types above. `split` starts a new segment whenever `next.time - previous.time > gapThreshold`. In `Sampler`, keep two handler dictionaries and have `fireAll()` run every `.sample` handler, then every `.afterSample` handler. Add `Feature: HistorySource` and its default extension in `Feature.swift`.
- [ ] **Step 4: Run** `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-history-1` (all targets, since `Feature` changed). Expected: all tests pass. Then run `scripts/lint.sh`. Expected: no violations.
- [ ] **Step 5: Commit**
  ```bash
  git add Packages/GaugeKit/Package.swift Packages/GaugeKit/Sources/GaugeCore Packages/GaugeKit/Sources/GaugeUI/Feature.swift Packages/GaugeKit/Tests/GaugeCoreTests
  git commit -m "feat(core): add history ranges, values, sources and an after-sample phase"
  ```

### Task 2: HistoryKit store (SQLite), bucket maths and rollups

**Files:**
- Modify: `Packages/GaugeKit/Package.swift` (adds the `HistoryKit` library product, the target with `dependencies: ["GaugeCore"]` and `linkerSettings: [.linkedLibrary("sqlite3")]`, and `HistoryKitTests`)
- Create: `Packages/GaugeKit/Sources/HistoryKit/Bucket.swift`, `Downsampler.swift`, `SQLiteDatabase.swift` (the only file that imports `SQLite3`), `HistorySchema.swift`, `HistoryStore.swift`, `HistoryLocation.swift`
- Test: `Packages/GaugeKit/Tests/HistoryKitTests/Support/TemporaryDirectory.swift`, `BucketTests.swift`, `DownsamplerTests.swift`, `HistoryStoreTests.swift`, `HistoryLocationTests.swift`

**Interfaces:**
- Consumes: `HistoryRange`, `HistoryPoint` (Task 1); `Log`.
- Produces:
  ```swift
  struct Bucket: Sendable, Equatable {            // internal
      var min, max, sum: Double; var count: Int
      init(_ value: Double); mutating func fold(_ value: Double)
      func merged(with other: Bucket) -> Bucket; var average: Double { get }
      init(_ point: HistoryPoint); func point(at time: Int64) -> HistoryPoint }
  enum Downsampler {                              // internal
      /// Groups finer rows by `range.bucketStart`, merging min, max and the count-weighted mean.
      static func rollUp(_ rows: [HistoryPoint], to range: HistoryRange) -> [HistoryPoint]
      /// Per coarser tier: day = day.bucketStart(flushedThrough); week from day's; month from week's.
      static func horizons(flushedThrough: Int64) -> [HistoryRange: Int64]
      static func trimCutoff(for range: HistoryRange, now: Int64) -> Int64  // now - retention - resolution
  }
  public struct SeriesBucket: Sendable, Equatable { public let seriesKey: String; public let point: HistoryPoint
      public init(seriesKey: String, point: HistoryPoint) }
  public protocol HistoryStoring: Actor {
      func write(_ buckets: [SeriesBucket], flushedThrough: Int64, now: Int64) throws
      func points(seriesKeys: [String], range: HistoryRange, from: Int64, to: Int64) throws -> [String: [HistoryPoint]]
      func purge(after now: Int64) throws
      func lastWriteTime() throws -> Int64?
      func clear() throws }
  public actor HistoryStore: HistoryStoring {
      public static let currentSchemaVersion: Int32 = 1
      public static let fileName = "History.sqlite"
      public static let unsupportedFileName = "History.unsupported.sqlite"
      /// Opens or creates the store; replaces a corrupt file and moves a newer one aside (logged).
      /// Throws `HistoryStoreError` only if even a fresh store can't be created.
      public init(directory: URL) throws }
  public enum HistoryStoreError: Error, Equatable { case sqlite(code: Int32, message: String) }
  public enum HistoryLocation {
      /// `<applicationSupport>/<bundleID ?? "Gauge">`
      public static func directory(applicationSupport: URL, bundleID: String?) -> URL }
  ```
  Schema, pragmas and the `meta` keys (`rollup.<tier>` watermarks, `lastWrite`) are exactly spec §5.2. `write` runs in one transaction:
  1. Merge-upsert the tier-0 rows (`ON CONFLICT(tier, series, t) DO UPDATE SET min = min(min, excluded.min), max = max(max, excluded.max), avg = (avg * n + excluded.avg * excluded.n) / (n + excluded.n), n = n + excluded.n`).
  2. For `.day`, `.week`, `.month` in order: read the finer rows in `[watermark, horizon)`, `Downsampler.rollUp`, then `INSERT OR REPLACE`, and set the watermark to `horizon` (never lower it).
  3. Delete each tier's rows with `t < trimCutoff`.
  4. Set `lastWrite = now`.

  Any `SQLITE_CORRUPT`/`SQLITE_NOTADB` from any call closes the database, deletes the three files, recreates the schema and logs; the failing call then throws.

- [ ] **Step 1: Write the test helper.** `func withTemporaryDirectory<T>(_ test: String = #function, _ body: (URL) async throws -> T) async throws -> T` creates `FileManager.default.temporaryDirectory/gauge-history-tests/<letters and digits of test>-<UUID>` and removes it in `defer`, even when `body` throws.
- [ ] **Step 2: Write the failing pure tests**
  - `BucketTests`:
    - `foldTracksMinMaxAndMean`: fold 1, 3, 2 gives min 1, max 3, average 2, count 3.
    - `mergeWeightsMeanByCount`: a bucket of average 10 with n = 1 merged with one of average 1 with n = 9 gives average 1.9 and n = 10.
  - `DownsamplerTests`:
    - `spikeSurvivesIntoThirtyMinuteTier`: 900 tier-0 points (every 2 s from t = 0, value 1, one of them 100) rolled to `.day` and then to `.week` and `.month` give one month bucket with `max == 100`, `min == 1` and `count == 900`.
    - `rollUpGroupsByCoarserBucket`: points at 0, 30, 60, 90 into `.day` give 2 buckets at 0 and 60.
    - `horizonsCascade`: `horizons(flushedThrough: 3_725)` gives day 3_720, week 3_600, month 3_600.
    - `trimCutoffKeepsOneBucketOfMargin`: `trimCutoff(for: .hour, now: 10_000) == 6_398`.
- [ ] **Step 3: Write the failing store tests** (each inside `withTemporaryDirectory`)
  - `freshStoreHasSchemaVersionOne`: after `init`, the file exists and `PRAGMA user_version` (read with the test's own `sqlite3_open`) is 1.
  - `writtenBucketsRoundTrip`: write 3 tier-0 buckets for `network.upload`, then `points(.hour, 0, 10)` returns them in time order with the same min/avg/max/count.
  - `writesToTheSameBucketMerge`: two writes to t = 100 (avg 2, n 1) then (avg 4, n 3) give avg 3.5, n 4, and min/max across both.
  - `rollupFillsEveryTier`: two hours of tier-0 buckets with `flushedThrough` = end give `.day` rows for each closed minute, `.week` rows for each closed 5 min and `.month` rows for each closed 30 min.
  - `retentionTrimsEachTier`: with `now` = 2 h after the first row, no `.hour` row is older than `now - 3_602`.
  - `reopeningKeepsData`: write, release the store, a new `HistoryStore(directory:)` reads the same rows.
  - `purgeRemovesRowsAfterNowInEveryTier`: rows at 100 and 10_000 in all tiers; `purge(after: 5_000)` leaves only the row at 100 and lowers the watermarks to ≤ 5_000.
  - `clearRemovesEverything`: after `clear()` every query is empty and `lastWriteTime() == nil`.
  - `garbageFileIsReplacedWithFreshStore`: write 4 KB of random bytes to `History.sqlite` first; `init` succeeds and queries are empty.
  - `newerSchemaIsMovedAside`: create a database with `user_version = 99`; `init` succeeds, `History.unsupported.sqlite` exists and the new store is empty.
  - `migrationFromEmptyFileCreatesSchema`: an empty zero-byte file gets the v1 schema.
  - `HistoryLocationTests.directoryUsesBundleIDOrGauge`: `directory(applicationSupport: /tmp/AS, bundleID: "io.x.gauge")` is `/tmp/AS/io.x.gauge`, and with `nil` it is `/tmp/AS/Gauge`.
- [ ] **Step 4: Run** `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-history-2 --filter HistoryKitTests`. Expected: build fails, `HistoryStore` undefined.
- [ ] **Step 5: Implement** the interfaces above. `SQLiteDatabase` is a small non-`Sendable` final class owned by the actor: `open(url)` with `SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX`, `execute(_ sql:)`, `prepare` returning a statement wrapper that binds `Int64`, `Double` and `String` and is finalized in `deinit`, and `transaction { }`. Errors carry `sqlite3_errcode` and `sqlite3_errmsg`. Look series ids up through the `series` table, inserting new keys, and cache them in a dictionary.
- [ ] **Step 6: Run** the same command. Expected: all HistoryKit tests pass. Then run `ls /private/tmp` or `ls $TMPDIR/gauge-history-tests` and check that no test directories are left. Then `scripts/lint.sh`. Expected: clean.
- [ ] **Step 7: Commit**
  ```bash
  git add Packages/GaugeKit/Package.swift Packages/GaugeKit/Sources/HistoryKit Packages/GaugeKit/Tests/HistoryKitTests
  git commit -m "feat(history): add the SQLite history store with min/avg/max tiers"
  ```

### Task 3: HistoryRecorder

**Files:**
- Create: `Packages/GaugeKit/Sources/HistoryKit/HistoryClock.swift`, `HistoryRecorder.swift`, `PendingBuckets.swift` (the in-memory 2 s accumulator)
- Test: `Packages/GaugeKit/Tests/HistoryKitTests/Support/ManualClock.swift`, `Support/FakeSource.swift`, `Support/FailingStore.swift`, `HistoryRecorderTests.swift`, `PendingBucketsTests.swift`

**Interfaces:**
- Consumes: Task 1 (`HistorySource`, `HistoryValue`, `HistoryRange`, `Sampler.subscribe(phase: .afterSample, _:)`), Task 2 (`HistoryStoring`, `SeriesBucket`).
- Produces:
  ```swift
  public struct HistoryClock: Sendable {
      public var now: @Sendable () -> Int64                     // wall clock, Unix seconds
      public var uptime: @Sendable () -> ContinuousClock.Instant
      public init(now: @escaping @Sendable () -> Int64, uptime: @escaping @Sendable () -> ContinuousClock.Instant)
      public static let system: HistoryClock }
  public enum HistoryLoadFailure: Error, Sendable { case off, unavailable }
  @MainActor public final class HistoryRecorder {
      public static let flushEveryTicks = 15                 // 30 s at the default 2 s interval
      public static let maxBufferedSeconds: Int64 = 600
      public static let clockJumpTolerance: Int64 = 60
      public init(sources: [any HistorySource], store: (any HistoryStoring)?, clock: HistoryClock = .system,
                  isEnabled: Bool)
      public var isAvailable: Bool { get }                   // store != nil
      public private(set) var isEnabled: Bool
      public func start(sampler: Sampler)                    // .afterSample subscription
      public func stop()
      func tick() async                                      // internal; the subscription calls it
      public func flush() async
      public func systemWillSleep() async                    // flush
      public func systemDidWake()                            // the next tick is skipped
      public func setEnabled(_ isOn: Bool) async             // off: drop buffer and store.clear()
      public func clear() async                              // drop buffer and store.clear()
      public func points(seriesKeys: [String], range: HistoryRange) async
          -> Result<[String: [HistoryPoint]], HistoryLoadFailure>   // flushes first; window [now - retention, now]
  }
  struct PendingBuckets {                                    // internal
      mutating func add(_ values: [HistoryValue], at time: Int64)   // drops non-finite values
      mutating func drain(through time: Int64) -> [SeriesBucket]    // closed buckets + the open bucket's partial, then resets it
      mutating func removeAll(); mutating func dropOlder(than time: Int64); var isEmpty: Bool { get } }
  ```
  At launch, `start` calls `store.lastWriteTime()`. If it is later than `now + clockJumpTolerance`, it calls `purge(after: now)` and logs. On each tick it compares `wallDelta` with `uptimeDelta` since the previous tick. A wall clock that moved back by more than the tolerance triggers `purge(after: now)` and clears pending buckets newer than `now`. Failed writes keep the buffer, `dropOlder(than: now - maxBufferedSeconds)` and log once per error kind. A `clear` or `setEnabled(false)` that arrives during an in-flight flush wins: the recorder increments a `generation` counter and a flush whose generation is stale writes nothing.

- [ ] **Step 1: Write the support types.**
  - `ManualClock` is a final class with `OSAllocatedUnfairLock` state (`now`, `uptime`) and `advance(by seconds: Int64, wall: Int64? = nil)`; `var historyClock: HistoryClock`.
  - `FakeSource` is a `@MainActor` class with `id` and a queue of `[HistoryValue]` to return.
  - `FailingStore` is an actor conforming to `HistoryStoring` whose `write` throws until `failing = false`, and which records what it accepted.
- [ ] **Step 2: Write the failing tests** (`HistoryRecorderTests` use a real `HistoryStore` in `withTemporaryDirectory` unless noted; drive ticks with `await recorder.tick()`)
  - `PendingBucketsTests`:
    - `foldsOneSecondTicksIntoTwoSecondBuckets`: values 1 at t = 100 and 3 at t = 101 drain as one bucket at 100: min 1, avg 2, max 3, count 2.
    - `drainResetsTheOpenBucket`: a second drain with no new values returns `[]`.
    - `nonFiniteValuesAreDropped`: `.nan` and `.infinity` add nothing.
  - `HistoryRecorderTests`:
    - `flushesEveryFifteenTicks`: after 14 ticks 2 s apart the store has no rows; after the 15th it has 15 tier-0 rows for `network.upload`.
    - `staleSourcesRecordNothing`: a source that returns `[]` leaves the store empty after `flush()`.
    - `skipsFirstTickAfterWake`: tick, `systemDidWake()`, tick (value 99), tick (value 5), `flush()`; the store has no 99.
    - `flushesOnSleep`: 3 ticks, then `systemWillSleep()` writes 3 rows.
    - `backwardClockJumpPurgesFutureRows`: 20 ticks from wall 10_000, flush; set wall to 5_000 while uptime advances 2 s; tick; flush. No row has `t > 5_002`, and a row at 5_000 exists.
    - `launchAfterClockMovedBackPurges`: write rows at 10_000, then a new recorder with wall 5_000 purges them on `start`.
    - `forwardJumpLeavesAGap`: ticks at 1_000 and 1_002, then wall +3_600 with uptime +2 s; rows at 1_000, 1_002 and 4_602, and `HistorySegments.split(.., gapThreshold: 15)` gives 2 segments.
    - `bufferIsCappedWhileWritesFail` (`FailingStore`): 400 ticks 2 s apart while failing give `PendingBuckets` covering no more than 600 s; after `failing = false` and `flush()` the store accepted only rows with `t >= lastTick - 600`.
    - `disablingDeletesHistoryAndStopsRecording`: write rows, `setEnabled(false)`, tick 20 times; the store is empty and `points` returns `.failure(.off)`.
    - `clearDropsBufferedBuckets`: 5 ticks without a flush, `clear()`, `flush()`; the store is empty.
    - `pointsFlushesFirstAndLimitsToTheRange`: 3 ticks, then `points(["network.upload"], .hour)` returns 3 points without an explicit flush.
    - `noStoreMeansUnavailable`: `store: nil` gives `isAvailable == false` and `points` returns `.failure(.unavailable)`.
- [ ] **Step 3: Run** `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-history-3 --filter HistoryKitTests`. Expected: build fails, `HistoryRecorder` undefined.
- [ ] **Step 4: Implement** the interfaces. Store calls are `await`ed actor calls, so the main actor never blocks on SQLite.
- [ ] **Step 5: Run** the same command. Expected: all pass. Then run `scripts/lint.sh`. Expected: clean.
- [ ] **Step 6: Commit**
  ```bash
  git add Packages/GaugeKit/Sources/HistoryKit Packages/GaugeKit/Tests/HistoryKitTests
  git commit -m "feat(history): record feature values every tick and flush every 30 seconds"
  ```

### Task 4: App wiring and the History settings

**Files:**
- Modify: `App/Gauge.xcodeproj/project.pbxproj` (link the `HistoryKit` package product to the Gauge target: a `XCSwiftPackageProductDependency`, a `PBXBuildFile` and a Frameworks phase entry, mirroring `GaugeFeatures`), `App/Gauge/AppDelegate.swift`, `App/Gauge/SettingsModel.swift`, `App/Gauge/GeneralSettingsPane.swift`, `App/Gauge/Localizable.xcstrings`
- Test: none new in the package (the App target has no unit tests); verification is a build plus the manual checks below.

**Interfaces:**
- Consumes: `HistoryStore(directory:)`, `HistoryLocation.directory(applicationSupport:bundleID:)`, `HistoryRecorder` (Tasks 2–3), `SettingsStore.keepsHistory` (Task 1).
- Produces (later tasks use these):
  - `AppDelegate.historyRecorder: HistoryRecorder`. It is created with `FeatureRegistry.makeAll()`'s features as sources. The store is opened with `FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)` and `Bundle.main.bundleIdentifier`. When the store throws, log and pass `store: nil`.
  - `SettingsModel.keepsHistory: Bool` (`didSet` persists and `await recorder.setEnabled`) and `SettingsModel.clearHistory()`.
  - The General pane's "History" `Section` (after the interval/unit section):
    - `Toggle("Keep history", isOn: $model.keepsHistory)`.
    - The footnote `Text` in `.callout` and `.secondary`: "Stored only on this Mac, for up to 30 days." while on; "History is off. Recorded history was deleted." while off.
    - `Button("Clear History…")` opening `.confirmationDialog("Clear all recorded history?", …)` with message "This can't be undone." and buttons "Clear History" (`role: .destructive`) and "Cancel". It is disabled while history is off or the recorder is unavailable.
  - App lifecycle:
    - `applicationDidFinishLaunching` calls `historyRecorder.start(sampler:)` after `sampler.start()`.
    - `NSWorkspace.shared.notificationCenter` `willSleepNotification` → `Task { await recorder.systemWillSleep() }`; `didWakeNotification` → `recorder.systemDidWake()`.
    - `applicationShouldTerminate` returns `.terminateLater`, awaits `flush()` with a 2 s timeout (`withTaskGroup` racing a `Task.sleep`), then `NSApp.reply(toApplicationShouldTerminate: true)`.

- [ ] **Step 1: Link the product and wire the recorder** as above. Run `xcodebuild -project App/Gauge.xcodeproj -scheme Gauge -configuration Debug -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO -derivedDataPath /private/tmp/gauge-dd build`. Expected: `** BUILD SUCCEEDED **` with no warnings from Gauge sources.
- [ ] **Step 2: Add the History section and strings.** Run the same build. Expected: success.
- [ ] **Step 3: Manual check.**
  - Run `/private/tmp/gauge-dd/Build/Products/Debug/Gauge.app/Contents/MacOS/Gauge &` and wait 35 s.
  - `ls ~/Library/Application\ Support/*/History.sqlite` shows the file.
  - `sqlite3 <that file> 'PRAGMA user_version; SELECT count(*) FROM sample;'` prints `1` and `0`. It is 0 because no feature reports values until Task 6.
  - In Settings → General, turn "Keep history" off; the file set is gone. Turn it on again; Clear History… asks first.
  - Quit with ⌘Q from a dropdown; Gauge exits within 2 s.
- [ ] **Step 4: Run** `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-history-4` and `scripts/lint.sh`. Expected: all pass, lint clean.
- [ ] **Step 5: Commit**
  ```bash
  git add App/Gauge.xcodeproj/project.pbxproj App/Gauge/AppDelegate.swift App/Gauge/SettingsModel.swift App/Gauge/GeneralSettingsPane.swift App/Gauge/Localizable.xcstrings
  git commit -m "feat(app): record history in the background with Keep history and Clear History settings"
  ```

### Task 5: The history window in GaugeUI

**Files:**
- Create in `Packages/GaugeKit/Sources/GaugeUI/History/`: `HistoryChartSpec.swift`, `HistoryChartMath.swift`, `HistoryChartView.swift`, `HistoryAudioGraph.swift`, `HistoryWindowView.swift`, `OpenHistoryAction.swift`, `HistoryPanelPlacement.swift`, `HistoryPreviews.swift`
- Modify: `Packages/GaugeKit/Sources/GaugeUI/Feature.swift` (adds `historyCharts`), `GaugeUI/Dropdown/GaugeColor.swift`, `GaugeUI/Resources/Localizable.xcstrings`
- Test: `Packages/GaugeKit/Tests/GaugeUITests/HistoryChartMathTests.swift`, `HistoryPanelPlacementTests.swift`, `HistoryAudioGraphTests.swift`

**Interfaces:**
- Consumes: `HistoryRange`, `HistoryPoint`, `HistorySegments`, `FeatureID` (Task 1); `LegendRow`, `LegendItem`, `GaugeColor`, `Tile`.
- Produces:
  ```swift
  public struct HistoryLine: Sendable { public let seriesKey: String; public let label: LocalizedStringResource
      public let color: Color; public init(seriesKey:label:color:) }
  public enum HistoryScale: Sendable, Equatable {
      case fixed(ClosedRange<Double>), peak(floor: Double), signedPeak(floor: Double) }
  public struct HistoryChartSpec: Identifiable, Sendable {
      public enum Layout: Sendable { case lines([HistoryLine]); case mirrored(up: HistoryLine, down: HistoryLine) }
      public let id: String; public let title: LocalizedStringResource; public let layout: Layout
      public let scale: HistoryScale; public let format: @Sendable (Double) -> String
      public var lines: [HistoryLine] { get }; public var seriesKeys: [String] { get }
      public init(id: String, title: LocalizedStringResource, layout: Layout, scale: HistoryScale,
                  format: @escaping @Sendable (Double) -> String) }
  public typealias HistoryLoader = @Sendable ([String], HistoryRange) async -> HistoryLoadResult
  public enum HistoryLoadResult: Sendable { case points([String: [HistoryPoint]]), off, unavailable }
  public struct HistoryWindowView: View {
      public init(charts: [HistoryChartSpec], load: @escaping HistoryLoader,
                  openSettings: @escaping @MainActor () -> Void) }
  public struct OpenHistoryAction: Sendable {
      public init(_ action: @escaping @MainActor @Sendable (FeatureID) -> Void)
      @MainActor public func callAsFunction(_ feature: FeatureID) }
  extension EnvironmentValues { public var openHistory: OpenHistoryAction? }   // nil by default
  extension View { public func opensHistory(of feature: FeatureID) -> some View }
  public enum HistoryPanelPlacement {
      public static let gap: CGFloat = 8
      public static func frame(size: CGSize, beside anchor: CGRect, in visible: CGRect) -> CGRect }
  enum HistoryChartMath {   // internal, nonisolated, tested
      static func domain(_ scale: HistoryScale, layout: HistoryChartSpec.Layout,
                         points: [String: [HistoryPoint]]) -> ClosedRange<Double>
      static func nearest(_ points: [HistoryPoint], to time: Int64, within: Int64) -> HistoryPoint?
      static func summary(_ spec: HistoryChartSpec, points: [String: [HistoryPoint]]) -> [String]
      static func timeStyle(for range: HistoryRange) -> Date.FormatStyle }
  struct HistoryAudioGraph: AXChartDescriptorRepresentable { /* title, range, spec, points */ }
  // Feature gains: var historyCharts: [HistoryChartSpec] { get }   default []
  // GaugeColor gains: temperatureCPU (.blue), temperatureGPU (.purple), temperatureSoC (.teal),
  //   fans: [Color] = [.cyan, .mint, .indigo], batteryPower (.yellow)
  ```
  Rendering follows spec §5.9:
  - **Range picker:** a segmented picker of `HistoryRange.allCases` titled with `.title`, default `.day`.
  - **Charts:** one section per spec with a `.headline` title. Each segment from `HistorySegments.split` is its own `series:` value (`"<key>#<n>"`). The average is a 1.5 pt `LineMark` and the min–max band an `AreaMark` at 0.2 opacity. A mirrored layout negates the `down` line and adds a zero `RuleMark` in `separatorColor`; `signedPeak` also adds the zero rule.
  - **Legend and hover:** a `LegendRow` sits under each chart. Hover uses `chartOverlay` and `onContinuousHover` with `HistoryChartMath.nearest` to draw a `RuleMark` and an annotation.
  - **Empty states:** `ContentUnavailableView` "No History Yet", "History Is Off" (with an "Open Settings…" button calling `openSettings`) and "History Isn't Available".
  - **Refresh and motion:** refresh with `.task(id:)` every 10 s for `.hour` and every 60 s otherwise. Animate range changes only when `accessibilityReduceMotion` is false.
  - **Accessibility:** each chart has `.accessibilityChartDescriptor(HistoryAudioGraph(...))` and an accessibility label "<title> history, last <range>" with the summary as its value.
  - **`.opensHistory(of:)`:** when `openHistory` is nil it returns the view unchanged. Otherwise it wraps the view in a plain `Button` calling the action, with `.help("Show History")`, `.accessibilityHint("Shows history")`, and on hover an `arrow.up.left.and.arrow.down.right` glyph (caption, `.secondary`) in the top-trailing corner.

- [ ] **Step 1: Write the failing tests**
  - `HistoryChartMathTests`:
    - `fixedScaleIsUsedAsIs`: `.fixed(0...1)` gives `0...1`.
    - `peakScaleUsesTheLargestMaxWithAFloor`: maxima 200 and 3e6 with `peak(floor: 1e6)` give `0...3e6`; all maxima 10 give `0...1e6`.
    - `mirroredDomainIsSymmetric`: a mirrored layout with peak 4e6 gives `-4e6...4e6`.
    - `signedPeakCoversNegativeValues`: min −30, max 12, floor 10 give `-30...30`.
    - `nearestFindsTheClosestPointWithinTheThreshold`: points at 0, 60, 120; time 70 with `within: 180` gives the point at 60; time 1_000 gives `nil`.
    - `summaryReadsAverageAndPeakPerLine`: in `en_US` with a percent format the summary is `["CPU: average 25%, peak 90%"]`. Peak is the largest `max`.
    - `timeStyleAddsTheDayForWeekAndMonth`: formatting a fixed date in `en_US`/UTC gives "14:05" for `.hour` and contains a weekday for `.week`.
  - `HistoryPanelPlacementTests`:
    - `placesLeftWhenItFits`: anchor x = 1_000, w = 320, y = 400, h = 500; visible `0,0,1_600,1_000`; size `600×320` gives `x == 392` with the top aligned (`maxY == 900`).
    - `placesRightWhenLeftIsTooNarrow`: anchor x = 100 gives `x == 428`.
    - `clampsInsideVisibleFrameWhenNeitherFits`.
  - `HistoryAudioGraphTests.descriptorHasOneSeriesPerLine`: a mirrored spec gives 2 `series`, and the x-axis range spans the first to the last point.
- [ ] **Step 2: Run** `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-history-5 --filter GaugeUITests`. Expected: build fails, `HistoryChartMath` undefined.
- [ ] **Step 3: Implement** the interfaces and views. Add `#Preview`s in `HistoryPreviews.swift` with fake points, including a gap, for 1 Hour and 30 Days, light and dark.
- [ ] **Step 4: Run** the same command, then the full `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-history-5` and `scripts/lint.sh`. Expected: all pass, lint clean.
- [ ] **Step 5: Commit**
  ```bash
  git add Packages/GaugeKit/Sources/GaugeUI Packages/GaugeKit/Tests/GaugeUITests
  git commit -m "feat(ui): add the history window with range picker, hover and audio graph"
  ```

### Task 6: Network history, the panel and the clickable graph

**Files:**
- Modify: `Packages/GaugeKit/Sources/NetworkFeature/NetworkMonitor.swift`, `NetworkFeature/Model/NetworkModel.swift`, `NetworkFeature/Views/NetworkHistoryTile.swift`, `NetworkFeature/Resources/Localizable.xcstrings`
- Create: `App/Gauge/HistoryPanelController.swift`
- Modify: `App/Gauge/StatusBarController.swift`, `App/Gauge/PopoverContent.swift`, `App/Gauge/AppDelegate.swift`, `App/Gauge/Localizable.xcstrings`
- Test: `Packages/GaugeKit/Tests/NetworkFeatureTests/NetworkHistoryTests.swift`

**Interfaces:**
- Consumes: Tasks 1–5.
- Produces:
  - `NetworkModel.sampleStamp: Int`, incremented each time `usage` is recorded.
  - `NetworkMonitor` provides:
    - `historyValues()`: `[HistoryValue("network.upload", u), HistoryValue("network.download", d)]` only while subscribed, when `status == .ok` and `HistoryFreshness.isFresh(model.sampleStamp)`; otherwise `[]`.
    - `historyCharts`: one spec, id `"network"`, title "Network", `.mirrored(up: upload line (GaugeColor.upload, "Upload"), down: download line (GaugeColor.download, "Download"))`, scale `.peak(floor: NetworkModel.chartFloor)`, format `RateFormat.rate`.
  - `NetworkHistoryTile` applies `.opensHistory(of: NetworkMonitor.id)` to its `MirroredChart`.
  - `HistoryPanelController` (`@MainActor final class`):
    - `init(recorder: HistoryRecorder, openSettings: @escaping @MainActor () -> Void)`.
    - `func show(feature: any Feature, beside anchor: NSWindow?)`. It creates or reuses one `NSPanel` (`[.titled, .closable, .resizable]`, `hidesOnDeactivate = false`, `isReleasedWhenClosed = false`, `minSize 480×300`) titled "<displayName> History", hosting `HistoryWindowView` with a loader that maps `recorder.points` to `HistoryLoadResult`.
    - The default height is 320 + 200 × (chart count − 1) unless the user resized it this session. The frame comes from `HistoryPanelPlacement.frame(size:beside:in:)` using the anchor window's frame and its screen's `visibleFrame`.
    - The panel is shown with `orderFrontRegardless()` so the popover stays open. Esc (`cancelOperation`) and ⌘W close it.
  - `PopoverContent` gains `openHistory: OpenHistoryAction?` and sets `.environment(\.openHistory, openHistory)`. `StatusBarController` builds it per popover. It is `nil` when `!recorder.isEnabled || !recorder.isAvailable || feature.historyCharts.isEmpty`, and refreshed in `reload()`. Otherwise its action calls `panelController.show(feature:beside: popover.contentViewController?.view.window)`.

- [ ] **Step 1: Write the failing tests** (`NetworkHistoryTests`, using the existing fake network reader and a test `Sampler`)
  - `historyValuesReportUploadAndDownloadOncePerSample`: after start and two successful samples, `historyValues()` returns both keys with the second usage's rates; an immediate second call returns `[]`.
  - `historyValuesAreEmptyWhileStopped`: after `stop()` and a further sample, `[]`.
  - `historyValuesAreEmptyWhenStale`: a failed read after a good one gives `[]`.
  - `historyChartIsMirroredUploadAboveDownload`: `historyCharts.count == 1`; the layout's `up.seriesKey == "network.upload"` and `down.seriesKey == "network.download"`; `scale == .peak(floor: 1_000_000)`.
- [ ] **Step 2: Run** `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-history-6 --filter NetworkFeatureTests`. Expected: the new tests fail.
- [ ] **Step 3: Implement** the Network changes. Run the same command. Expected: all pass.
- [ ] **Step 4: Implement** the panel controller and the popover wiring. Run the xcodebuild command from Task 4. Expected: `** BUILD SUCCEEDED **`.
- [ ] **Step 5: Manual check.**
  - Launch the built app and leave it running 2 minutes while downloading something.
  - Open the Network dropdown and hover the graph: the expand glyph appears and the tooltip reads "Show History".
  - Click it. The panel opens left of the dropdown, top-aligned, and the dropdown stays open. The 1 Hour range shows upload above the zero line and download below.
  - Hover the chart: the time and both rates show. Switch to 30 Days: a short line, no crash.
  - Esc closes the panel.
  - With VoiceOver on, the chart reads "Network history, last 1 hour" and a summary, and the VoiceOver rotor offers the chart's Audio Graph.
  - Turn "Keep history" off; the graph is no longer a button.
- [ ] **Step 6: Run** the full `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-history-6` and `scripts/lint.sh`. Expected: all pass, lint clean.
- [ ] **Step 7: Commit**
  ```bash
  git add Packages/GaugeKit/Sources/NetworkFeature Packages/GaugeKit/Tests/NetworkFeatureTests/NetworkHistoryTests.swift App/Gauge/HistoryPanelController.swift App/Gauge/StatusBarController.swift App/Gauge/PopoverContent.swift App/Gauge/AppDelegate.swift App/Gauge/Localizable.xcstrings
  git commit -m "feat(network): record network history and open it from the dropdown graph"
  ```

---

## Stage 2: the other six items

Each feature copies Task 6's Network pattern. That means a `sampleStamp` on the model, a `HistoryFreshness` in the monitor, `historyValues()` that is empty while unsubscribed or not `.ok`, `historyCharts`, and `.opensHistory(of:)` on the dropdown's graph view.

### Task 7: CPU, Memory and Disk

**Files:**
- Modify: `Sources/CPUFeature/CPUMonitor.swift`, `CPUFeature/Model/CPUModel.swift`, the CPU graph tile in `CPUFeature/Views/CPUDetailView.swift`; `Sources/MemoryFeature/MemoryMonitor.swift`, `MemoryFeature/Model/MemoryModel.swift`, `MemoryFeature/Views/MemoryPressureTile.swift`; `Sources/DiskFeature/DiskMonitor.swift`, `DiskFeature/Model/DiskModel.swift`, `DiskFeature/Views/DiskActivityTile.swift`; each module's `Localizable.xcstrings`. All paths are under `Packages/GaugeKit/`.
- Test: `Tests/CPUFeatureTests/CPUHistoryTests.swift`, `Tests/MemoryFeatureTests/MemoryHistoryTests.swift`, `Tests/DiskFeatureTests/DiskHistoryTests.swift`

**Interfaces:**
- Consumes: Tasks 1, 5 and 6's pattern.
- Produces:
  - **CPU:** `cpu.total` = `load.total`. Spec id `"cpu"`, title "CPU", `.lines([cpu.total, GaugeColor.userLoad, "Total"])`, `.fixed(0...1)`, `Formatters.percent`.
  - **Memory:** `memory.used` = `usage.usedFraction`, `memory.pressure` = `usage.pressureFraction`. Spec id `"memory"`, title "Memory", lines Used (`GaugeColor.memoryApp`) and Pressure (`GaugeColor.memoryPressure`), `.fixed(0...1)`, `Formatters.percent`.
  - **Disk:** `disk.read`, `disk.write` from `rates`. Spec id `"disk"`, title "Disk", `.mirrored(up: read (GaugeColor.diskRead), down: write (GaugeColor.diskWrite))`, `.peak(floor: DiskActivityTile.peakFloor)` (make it internal-visible to the monitor), the Disk rate formatter used by `DiskActivityTile`. Volume reads are never recorded.

- [ ] **Step 1: Write the failing tests.** For each feature, write `historyValuesReportOncePerSample`, `historyValuesAreEmptyWhileStopped`, `historyValuesAreEmptyWhenStale` and `historyChartMatchesSpec`, with each spec's keys, layout and scale as above. For CPU, the first sample (a baseline) gives `[]`; the second gives `cpu.total`.
- [ ] **Step 2: Run** `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-history-7 --filter "CPUFeatureTests|MemoryFeatureTests|DiskFeatureTests"`. Expected: the new tests fail.
- [ ] **Step 3: Implement.** Run the same command. Expected: all pass.
- [ ] **Step 4: Run** the full package tests, `scripts/lint.sh` and the xcodebuild command. Expected: all green. Manual: each of the three dropdowns' graphs opens its history; Disk shows read above, write below.
- [ ] **Step 5: Commit**
  ```bash
  git add Packages/GaugeKit/Sources/CPUFeature Packages/GaugeKit/Sources/MemoryFeature Packages/GaugeKit/Sources/DiskFeature Packages/GaugeKit/Tests/CPUFeatureTests/CPUHistoryTests.swift Packages/GaugeKit/Tests/MemoryFeatureTests/MemoryHistoryTests.swift Packages/GaugeKit/Tests/DiskFeatureTests/DiskHistoryTests.swift
  git commit -m "feat(history): record CPU, memory and disk history"
  ```

### Task 8: Temperature, Fans and Battery

**Files:**
- Modify: `Sources/SensorsFeature/SensorsMonitor.swift`, `SensorsFeature/Model/SensorsModel.swift`, `SensorsFeature/Views/SensorsDetailView.swift` (the temperature graph), `SensorsFeature/Views/SensorsFansTile.swift` (if it has a graph; otherwise only the temperature graph opens history); `Sources/BatteryFeature/BatteryMonitor.swift`, `BatteryFeature/Model/BatteryModel.swift`, the Battery graph tile; each module's `Localizable.xcstrings`. All paths are under `Packages/GaugeKit/`.
- Test: `Tests/SensorsFeatureTests/SensorsHistoryTests.swift`, `Tests/BatteryFeatureTests/BatteryHistoryTests.swift`

**Interfaces:**
- Consumes: Tasks 1, 5 and 6's pattern; `SensorsPreferences.hiddenGroups`, `SensorCategory.hottestCategories`, `SettingsStore.currentTemperatureUnit(in:)`.
- Produces:
  - **Temperature:**
    - `temperature.hottest` = `hottest.celsius`.
    - `temperature.<category.rawValue>`: the mean °C of that category's sensors, for each category in `hottestCategories` that has sensors and isn't in `hiddenGroups`.
    - Spec id `"temperature"`, title "Temperature": Hottest (`GaugeColor.temperature`), CPU (`temperatureCPU`), GPU (`temperatureGPU`), SoC (`temperatureSoC`), covering only the lines present on this Mac. `.peak(floor: 50)`, with format °C converted to the current unit at format time.
  - **Fans:** `fans.<index>` = `rpm` for every fan. Spec id `"fans"`, title "Fans", one line per fan labelled "Fan <index + 1>" with `GaugeColor.fans[index % 3]`, `.peak(floor: 1_000)`, an rpm formatter (the one `SensorsFansTile` uses). Omitted when the Mac has no fans.
  - The Sensors monitor reports both charts, so either item's dropdown opens a window with both; the panel title is the feature's display name, "Sensors". Values are only those the closed-dropdown read (`includeAll: false`) provides.
  - **Battery:**
    - `battery.charge` = `charge`; `battery.power` = `batteryWatts` (omitted when `nil`).
    - Specs: `"battery.charge"` "Charge" with `.lines([charge, GaugeColor.battery])` and `.fixed(0...1)`; `"battery.power"` "Power" with `.lines([power, GaugeColor.batteryPower])`, `.signedPeak(floor: 10)` and a watts formatter (`Measurement<UnitPower>` formatted, one decimal).

- [ ] **Step 1: Write the failing tests**
  - Sensors:
    - `historyValuesCoverHottestAndShownGroups`: a fake snapshot with CPU sensors 50 and 60 and GPU 40 gives `temperature.hottest == 60`, `temperature.cpu == 55` and `temperature.gpu == 40`. With `hiddenGroups = [.gpu]` there is no `temperature.gpu` key.
    - `fanValuesUseStableIndexKeys`: two fans give `fans.0` and `fans.1`.
    - `historyValuesAreEmptyWhileStopped` and `historyValuesAreEmptyWhenStale`.
    - `chartsOmitFansOnFanlessMacs`.
    - `temperatureFormatFollowsTheUnit`: with Fahrenheit stored in a test suite, `format(100)` contains "212".
  - Battery:
    - `historyValuesReportChargeAndSignedPower`: charge 0.8 and watts −7.5 give both values; watts `nil` gives only `battery.charge`.
    - `historyValuesAreEmptyWhileStopped` and `historyValuesAreEmptyWhenStale`.
    - `chargeAndPowerAreSeparateCharts`: 2 specs, power scale `.signedPeak(floor: 10)`.
- [ ] **Step 2: Run** `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-history-8 --filter "SensorsFeatureTests|BatteryFeatureTests"`. Expected: the new tests fail.
- [ ] **Step 3: Implement.** Run the same command. Expected: all pass.
- [ ] **Step 4: Run** the full package tests, `scripts/lint.sh` and the xcodebuild command. Expected: all green. Manual: the Sensors history shows Temperature and Fans stacked (panel 520 pt tall); switching °C/°F changes the axis at the next refresh; Battery power crosses the zero line when the adapter is unplugged.
- [ ] **Step 5: Commit**
  ```bash
  git add Packages/GaugeKit/Sources/SensorsFeature Packages/GaugeKit/Sources/BatteryFeature Packages/GaugeKit/Tests/SensorsFeatureTests/SensorsHistoryTests.swift Packages/GaugeKit/Tests/BatteryFeatureTests/BatteryHistoryTests.swift
  git commit -m "feat(history): record temperature, fan and battery history"
  ```

### Task 9: Documentation

**Files:**
- Modify: `README.md` (Privacy), `docs/ARCHITECTURE.md`, `docs/ADDING_A_FEATURE.md`, `CHANGELOG.md`

**Interfaces:**
- Consumes: everything above. Produces: no code.

- [ ] **Step 1: README → Privacy.** Add a paragraph: Gauge keeps up to 30 days of readings for the items shown in the menu bar, in `~/Library/Application Support/<bundle id>/History.sqlite` on this Mac only. It is never uploaded or sent anywhere. Settings → General → "Keep history" turns it off (which deletes the file), and "Clear History…" deletes it at any time.
- [ ] **Step 2: ARCHITECTURE.**
  - Add `HistoryKit` to the layer diagram, beside `GaugeCore`, with "no SwiftUI/AppKit; the only importer of SQLite3".
  - Add to the target dependency list: `HistoryKit` depends on `GaugeCore` and links `sqlite3`. The app now links four products.
  - Add dependency rule 6: feature modules never import `HistoryKit`.
  - Extend the data-flow diagram with the after-sample recorder pull and the `HistoryStore` actor in the threading model.
  - Under Settings keys, add `history.enabled`.
  - Add a "History" subsection: the tiers, series keys (never change), flush cadence, gaps, clock handling and the corrupt-file policy, linking the spec.
- [ ] **Step 3: ADDING_A_FEATURE.** Add a "History" step: declare `historyCharts`, implement `historyValues()` with `sampleStamp` + `HistoryFreshness`, choose stable series keys, record only values the closed dropdown already reads, apply `.opensHistory(of:)` to the graph, and write the four standard tests.
- [ ] **Step 4: CHANGELOG** under `[Unreleased]` → Added: "Long-term history: every shown item records in the background, locally, at 2 s / 1 min / 5 min / 30 min resolution for 1 h / 24 h / 7 d / 30 d, keeping min, average and max. Click a dropdown's graph to open the history window (1 Hour, 24 Hours, 7 Days, 30 Days, with hover and VoiceOver audio graphs). Settings → General → Keep history and Clear History."
- [ ] **Step 5: Verify.** `grep -n "History.sqlite" README.md docs/ARCHITECTURE.md` shows both. Run `scripts/lint.sh`. Expected: clean (docs are not linted, but nothing else changed).
- [ ] **Step 6: Commit**
  ```bash
  git add README.md docs/ARCHITECTURE.md docs/ADDING_A_FEATURE.md CHANGELOG.md
  git commit -m "docs: describe local history storage, HistoryKit and adding history to a feature"
  ```

If Stage 1 ships on its own, run Task 9 Steps 1, 2 and 4 for Network only before release, so the README never lags behind what Gauge stores.

---

## Self-review

- **Spec coverage:**
  - §3 recording (Tasks 3, 4, 6–8), tiers (1, 2), settings (1, 4), series per item (6–8), viewing (5, 6), delivery stages (the section split).
  - §5.2–5.3 store and rollups (2, 3); §5.4 background table (6–8); §5.5 gaps and sleep (1, 3, 5); §5.6 clock (2, 3); §5.7 versioning and corruption (2).
  - §5.8 settings (4); §5.9 window, placement and accessibility (5, 6); §5.10 tests and hygiene (Global Constraints, 2, 3).
  - README, ARCHITECTURE and CHANGELOG (9). No gaps found.
- **Type consistency:** checked across tasks:
  - `HistoryRange` (`hour`/`day`/`week`/`month`), `HistoryValue(_:_:)`, `HistoryPoint.time`, `HistoryStoring`, `SeriesBucket`.
  - `HistoryRecorder.points(seriesKeys:range:)` returning `Result<_, HistoryLoadFailure>`, mapped to `HistoryLoadResult` in Task 6.
  - `HistoryChartSpec.Layout.mirrored(up:down:)`, `HistoryScale.peak(floor:)`, `OpenHistoryAction`, `.opensHistory(of:)`, `sampleStamp`.
- **Review Focus:** each of the five lines names its test in its owning task.
- **Proportion:** the plan carries signatures, test names and assertions; bodies appear only for the SQL merge and the rollup order, which the signatures don't determine.
