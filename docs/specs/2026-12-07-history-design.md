# Gauge Long-Term History — Design

- **Date:** 2026-12-07
- **Status:** Approved direction (see §3); the choices in §5 are designer calls, pending review
- **Extends:** [`2026-12-07-menubar-monitor-design.md`](2026-12-07-menubar-monitor-design.md), which listed "Long-term history database" as a v1 non-goal. This document lifts it.
- **Style authority:** [`2026-12-07-native-ui-design.md`](2026-12-07-native-ui-design.md). Nothing here overrides it.

---

## 1. Intent

Today each dropdown graph shows about the last 10 minutes, held in memory, and starts empty after every launch. People want to answer questions like "what was hammering the network last night?" or "how hot did it get during yesterday's export?". Gauge already reads these values every tick for the menu bar. Keeping them costs a few megabytes and almost no CPU.

## 2. Goals, non-goals, anti-goals

**Goals**
1. Every shown item keeps up to 30 days of history across relaunches, at the resolutions in §3.
2. Short spikes stay visible at every zoom level.
3. A larger, native history window opens from the graph that is already in each dropdown.
4. Recording adds no system reads beyond what the menu bar already does. The budget from the parent spec (< 1 % average CPU, < 60 MB RSS) still holds.
5. Feature modules stay decoupled. A feature declares what it records, and one shared recorder stores it.

**Non-goals**
- Export (CSV and so on), sync, iCloud, or any sharing.
- Per-process history (needs process enumeration in the background; see §5.4).
- History for items that are hidden from the menu bar (see §5.4 and §8).
- Annotations, alerts or statistics derived from history.
- Zooming or panning inside a range. The four fixed ranges are the whole navigation.

**Anti-goals: failure even if it works**
- Any network traffic. History never leaves the Mac.
- A history window that looks like another app's or like a web dashboard (gradients, glows, custom fonts, dark "pro" themes).
- Lines drawn across time when nothing was recorded (sleep, Gauge not running).
- A recorder that wakes the disk every tick or makes Gauge show up in Energy.

## 3. Approved decisions (binding, verbatim from the user)

- **Recording:** every item records in the background all the time, from launch until quit, not only while a dropdown is open. The data is stored locally in one small database file in Gauge's Application Support folder and is never sent anywhere.
- **Tiers:** each bucket stores min/avg/max, so short spikes survive downsampling.

  | Tier | Resolution | Retention |
  |---|---|---|
  | 1 h | 2 s | 1 h |
  | 24 h | 1 min | 24 h |
  | 7 d | 5 min | 7 d |
  | 30 d | 30 min | 30 d |

  Expected total: a few MB. Low CPU, because Gauge already reads these values for the menu bar.
- **Settings:** a "Keep history" toggle in General, on by default, plus a Clear History button.
- **Series per item:**
  - Network: upload drawn above the zero line and download below it, mirrored.
  - CPU: total usage.
  - Memory: used and pressure.
  - Temperature: the user-selected sensors.
  - Fans: speed per fan.
  - Disk: read and write throughput.
  - Battery: charge level and power.
- **Viewing:** clicking the small graph already in each dropdown opens a larger history window beside it, with a 1 Hour / 24 Hours / 7 Days / 30 Days picker.
  - Draw it with Swift Charts in Gauge's own native style. It must not imitate any other app's look.
  - Hovering over the chart shows the time and value.
- **Delivery:** two stages. Stage 1: recorder, store, settings and the Network chart. Stage 2: the other six items.

## 4. Approaches considered

### 4.1 Storage engine

| | Approach | Crash safety | Write cost (≈ 16 series every 2 s) | Reading 30 days | Decision |
|---|---|---|---|---|---|
| **A** | **SQLite through the system `libsqlite3`** (`import SQLite3`), WAL journal, one `WITHOUT ROWID` table keyed by (tier, series, time) | Atomic transactions; a crash loses at most the unflushed batch. Corruption is detectable (`quick_check`, `SQLITE_CORRUPT`) | One small transaction every 30 s (≈ 240 rows). `synchronous=NORMAL` in WAL mode, so a commit doesn't `fsync` | One indexed range scan: 1 440 rows per series | **Chosen** |
| B | A compact append-only binary ring file per tier, fixed-size slots per series | Torn writes on crash need our own checksums and recovery. Ring position must be persisted too | Cheapest writes (`pwrite` of a few bytes) | Trivial: read one file | Rejected: series are dynamic (fans, sensor groups), so fixed slots need a layout and its own migration story. We would hand-write what SQLite already gives: atomicity, corruption detection, schema versioning |
| C | Core Data / SwiftData, or GRDB | Good | More overhead per row; model versioning ceremony | Fine | Rejected: a framework stack or a third-party dependency for one table. The parent spec limits runtime dependencies to Sparkle and swift-collections |

SQLite ships with macOS, needs no new dependency and is the standard answer to "small, crash-safe, local, queryable". The raw C API is wrapped in one small file so no other code sees it.

### 4.2 How features feed the recorder

| | Approach | Decision |
|---|---|---|
| **A** | **Pull after each tick.** Each `Feature` declares its series and answers `historyValues()` from its model's latest fresh values. The recorder subscribes to the shared `Sampler` in a new *after-sample* phase, so it reads once every feature has sampled that tick | **Chosen**: no extra reads, one place that timestamps, features stay ignorant of storage |
| B | Push: each model calls a history sink whenever it records a value | Rejected: every model needs a new dependency and an injection path, timestamps differ per feature, and a model that forgets to push fails silently |
| C | The recorder reads `SystemKit` itself | Rejected: duplicates every reader and doubles the system reads, against Goal 4 |

### 4.3 Where the recorder lives

| | Approach | Decision |
|---|---|---|
| **A** | **A new `HistoryKit` module** (store, recorder, tier maths), depending only on `GaugeCore` and linking `sqlite3`. The small shared value types live in `GaugeCore` | **Chosen**: keeps SQLite out of the module every feature imports, and gives history its own test target |
| B | Everything in `GaugeCore` | Rejected: `GaugeCore` is the vocabulary every feature imports. A database layer there grows it for every contributor and every test run |

The cost of A is a one-time Xcode project edit: the app links a fourth package product, `HistoryKit`. Feature modules never import `HistoryKit`.

## 5. The design

### 5.1 Modules and types

```
GaugeCore   HistoryRange (the four tiers), HistoryValue, HistoryPoint, HistorySource,
            HistorySegments (gap splitting), HistoryFreshness, Sampler after-sample phase,
            SettingsStore.keepsHistory
HistoryKit  HistoryStore (actor, SQLite), HistoryRecorder (@MainActor), Bucket maths,
            Downsampler, HistoryClock, HistoryLocation
GaugeUI     Feature gains historyCharts; HistoryChartSpec, HistoryChartView, HistoryWindowView,
            OpenHistoryAction + .opensHistory(of:) on dropdown graphs, panel placement maths
App         HistoryPanelController (NSPanel), wiring in AppDelegate, General settings rows
```

- `HistorySource` (`GaugeCore`, `@MainActor`) has `historySourceID: FeatureID` and `historyValues() -> [HistoryValue]`. `Feature` refines it, with a default that returns `[]`, so a feature without history needs no code.
- A `HistoryValue` is a series key and a `Double`. Series keys are `<item>.<name>`, for example `network.upload`, and never change once shipped (like settings keys).
- A feature returns values only when its model has a **fresh, OK** sample since the last call (`HistoryFreshness`), so a failed read records nothing rather than repeating the last value.

### 5.2 Storage

- **File:** `~/Library/Application Support/<bundle id>/History.sqlite` (plus SQLite's `-wal` and `-shm` files). Gauge isn't sandboxed, so this is the real Application Support folder.
- **Schema v1:**
  ```sql
  CREATE TABLE series(id INTEGER PRIMARY KEY, key TEXT NOT NULL UNIQUE);
  CREATE TABLE sample(tier INTEGER NOT NULL, series INTEGER NOT NULL, t INTEGER NOT NULL,
                      min REAL NOT NULL, avg REAL NOT NULL, max REAL NOT NULL, n INTEGER NOT NULL,
                      PRIMARY KEY (tier, series, t)) WITHOUT ROWID;
  CREATE TABLE meta(key TEXT PRIMARY KEY, value INTEGER NOT NULL) WITHOUT ROWID;
  ```
  `t` is the bucket start in Unix seconds (UTC), aligned to the tier's resolution. `n` is the number of raw samples in the bucket, which weights averages when buckets merge. `meta` holds the rollup watermarks and the last write time.
- **Pragmas:** `journal_mode=WAL`, `synchronous=NORMAL`, `busy_timeout=2000`.
- **Size:** about 16 series at steady state × (1 800 + 1 440 + 2 016 + 1 440) rows ≈ 107 000 rows of ≈ 45 bytes, so **5–7 MB** with index pages. Fewer series (a desktop with no battery or fans) means less.

### 5.3 Recording, downsampling and retention

1. **Tick.** After every feature has sampled, the recorder asks each running source for `historyValues()` and stamps them with one wall-clock time.
2. **2-second buckets in memory.** Values fold into the open 2 s bucket per series (min, max, running sum, count). At a 1 s interval two samples share a bucket; at 5 s some buckets are simply absent.
3. **Flush every 30 s,** and also on sleep, on quit, before a history query, and when history is switched off. A flush writes closed buckets and the open bucket's partial contents, then resets the open accumulator. Tier-0 writes are a **merge-upsert**: `min(min)`, `max(max)`, `avg` weighted by `n`, `n` summed, so a bucket written in two parts (or across a relaunch) is still right.
4. **Rollups, in the same transaction.** Each coarser tier is computed from the next finer tier, never from raw samples: tier 1 from tier 0, tier 2 from tier 1, tier 3 from tier 2. Each tier has a watermark. Buckets in `[watermark, horizon)` are recomputed and replaced, where tier 1's horizon is the flushed-through time rounded down to a minute, and each coarser horizon is the finer tier's horizon rounded down to its own resolution. Merging is min of mins, max of maxes and the `n`-weighted mean, so **a 2-second spike survives into the 30-minute tier as that bucket's max**. Because rollups read stored rows, a crash loses only the last unflushed ≤ 30 s.
5. **Retention.** After rollups, each tier deletes rows older than `now − retention − resolution` (one bucket of margin so the left edge of the chart is full). Rollup always runs before trim, so after Gauge has been quit for days the old 2 s rows are rolled up before they are deleted.

### 5.4 What is recorded in the background

Recording uses only values the running features already read every tick. Nothing new is read, and nothing that needs Location or another permission is ever sampled for history (the Wi-Fi name, the public address and process lists are never recorded).

| Item | Series (keys) | Already read every tick? | Unit / scale |
|---|---|---|---|
| Network | `network.upload`, `network.download` | Yes (`getifaddrs` counters) | bytes/s, mirrored, peak-scaled with the 1 MB/s floor |
| CPU | `cpu.total` | Yes (`host_processor_info`); processes are not recorded | 0–100 % |
| Memory | `memory.used`, `memory.pressure` | Yes (`host_statistics64`); the pressure fraction is the existing (Wired + Compressed) ÷ physical | 0–100 % |
| Temperature | `temperature.hottest` and `temperature.<category>` for each of the CPU, GPU and SoC groups the user hasn't hidden | Yes: HID sensors plus the SMC keys of those categories (`smcKeysToRead(includeAll: false)`). Other categories are read only while the dropdown is open, so they are not recorded | °C stored; shown in the user's unit |
| Fans | `fans.<index>` per fan | Yes (SMC fan keys) | rpm |
| Disk | `disk.read`, `disk.write` | Yes (IOKit block storage counters); volume capacity is not recorded | bytes/s, mirrored like the dropdown |
| Battery | `battery.charge`, `battery.power` | Yes (power sources + smart battery) | 0–100 %; watts, signed (+ charging, − discharging) |

**Scope of "all the time":** a feature records whenever it runs, and a feature runs while one of its items is shown in the menu bar (the existing `StatusBarController` rule). A hidden item has no dropdown to open history from, so recording it would cost reads for data nobody can see. Showing it again starts recording from that moment. See §8.

### 5.5 Gaps, sleep and Gauge not running

- Nothing is stored for time when nothing was recorded. Gaps are inferred when reading: two consecutive buckets further apart than the range's **gap threshold**, `max(3 × resolution, 15 s)` (15 s, 3 min, 15 min, 90 min), start a new segment. The 15 s floor covers the 5 s sampling interval.
- The chart draws each segment as its own Swift Charts series, so lines and bands stop at the gap edge and resume after it. Nothing is interpolated.
- **Sleep:** the app forwards `NSWorkspace.willSleepNotification` and `didWakeNotification`. On sleep the recorder flushes. On wake it **skips the next tick**, because rate series (CPU, Network, Disk) would otherwise record one average spread over the whole sleep.
- **Gauge not running:** simply no rows; the next launch's first flush rolls up whatever is pending.

### 5.6 Clock changes and time zones

- Everything is stored as UTC Unix seconds from the injected `HistoryClock`, which also gives a monotonic instant.
- **Forward jump** (wall clock moved ahead faster than the monotonic clock by more than 60 s): just a gap.
- **Backward jump** (wall clock moved back by more than 60 s, detected per tick from wall delta vs monotonic delta, or at launch when `now` is earlier than the stored last-write time): the present clock is taken as the truth. Rows with `t > now` in every tier are deleted, watermarks are pulled back to `now`, and this is logged. Without this, buckets recorded under the wrong clock would overlap and corrupt averages. Small NTP slews (< 60 s) are ignored.
- **Time zones and DST:** storage doesn't care. The axis is a Swift Charts `Date` axis formatted with `.autoupdatingCurrent`, so a time-zone change relabels the axis at the next refresh. Time is plotted linearly, so on the DST "fall back" night the 01:00–02:00 labels appear twice with data under both, and on "spring forward" the axis jumps from 02:00 to 03:00 with no gap in the data. Buckets are aligned to UTC multiples, which match local half-hours everywhere except zones offset by 15 or 45 minutes (for example Nepal), where 30-minute buckets start at :15 and :45. That is accepted.

### 5.7 Versioning, migration and corruption

- `PRAGMA user_version` holds the schema version, 1 for now. On open:
  - 0 and no tables: create schema v1.
  - Lower than current: run each migration in order inside one transaction, then set `user_version`.
  - Higher than current (a newer Gauge wrote it, then the user downgraded): rename the file set to `History.unsupported.sqlite` (replacing any earlier one), log, start fresh. The newer data is kept on disk in case the user upgrades again.
- **Corruption:** `PRAGMA quick_check` runs at open (milliseconds at this size). If open fails, the check isn't `ok`, or any later statement returns `SQLITE_CORRUPT` or `SQLITE_NOTADB`: close, delete `History.sqlite`, `-wal` and `-shm`, recreate, and log an error with the SQLite message. History is a convenience, so starting fresh is right.
- **Other failures** (disk full, folder not writable): log once per kind, keep the in-memory buffer bounded at 10 minutes, retry at the next flush. If the store can't be opened at all, the recorder disables itself and the history window says "History isn't available right now". Gauge itself keeps running.

### 5.8 Settings

- **General → History section:** a "Keep history" switch (key `history.enabled`, default on) with the footnote "Stored only on this Mac, for up to 30 days.", and a "Clear History…" button. The button asks with a standard confirmation dialog ("Clear all recorded history? This can't be undone.", destructive "Clear History", "Cancel").
- **Turning "Keep history" off** stops recording and **deletes the history file**, so "off" means nothing is kept. The footnote says so while it is off. Dropdown graphs stop opening the history window. See §8.
- **Clear History** drops the in-memory buckets, closes the store, deletes the file set and reopens an empty store. An open history window shows its empty state.

### 5.9 The history window

- **Container: an `NSPanel`, not a popover.** A popover anchored to a transient popover closes with it and can't be resized. The panel is titled ("Network History"), closable and resizable, uses the standard window material, and has `hidesOnDeactivate = false`. One panel is reused: opening another item's history replaces its content.
- **Placement:** beside the dropdown, top edges aligned, 8 pt gap, on the left if it fits in the screen's visible frame, else on the right, else clamped inside the visible frame. The dropdown stays open when the panel appears (the panel is ordered front without stealing key). Clicking into the panel closes the transient dropdown as usual, and the panel stays.
- **Size:** default 600 pt wide; 320 pt tall for one chart plus 200 pt for each extra chart (Sensors and Battery have two); minimum 480 × 300. The size is kept for the session.
- **Dismissal:** close button, Esc, ⌘W. It stays open when the dropdown closes.
- **Content:** a segmented `Picker` ("1 Hour", "24 Hours", "7 Days", "30 Days", default 24 Hours, remembered for the session) at the top, then one section per chart (no boxes or cards): a `.headline` title and a Swift Charts chart.
  - **Marks:** the average as a `LineMark` (1.5 pt) in the series' `GaugeColor`, and the min–max band as an `AreaMark` at 0.2 opacity of the same colour, so spikes show as the band's top edge. Network and Disk use the mirrored layout with a zero `RuleMark` in `separatorColor`. Battery power is signed with a zero rule.
  - **Colours:** the existing `GaugeColor` meanings (upload red, download blue, disk read green and write orange, memory used blue and pressure green, battery charge green, hottest temperature orange). The history window adds a few lines the dropdowns never draw, so `GaugeColor` gains system colours for them: CPU, GPU and SoC temperature groups `.blue`, `.purple` and `.teal`; fans `.cyan`, `.mint` and `.indigo` in turn; battery power `.yellow`.
  - **Axes:** standard Swift Charts axes with `.secondary` labels, the system font and grid lines from the chart defaults. The y-axis uses the existing formatters (`Formatters`, `RateFormat`, the temperature unit).
  - **Legend:** the existing `LegendRow` beneath each chart, showing each series' value at the hovered time, or the latest value.
  - **Hover:** `chartOverlay` plus `onContinuousHover` finds the nearest bucket (binary search), only within the gap threshold. It draws a vertical `RuleMark` and a small annotation with the time (hour and minute; weekday and day added for 7 and 30 days) and each series' average, adding "min–max" for buckets coarser than 2 s.
  - **Empty state:** `ContentUnavailableView` "No History Yet" when the range has no points; "History Is Off" with a button to General when history is off.
  - **Refresh:** every 10 s for 1 Hour, every 60 s otherwise, while the panel is visible.
- **Accessibility:**
  - Each chart is one element: label "Network history, last 24 hours", value a summary per series ("Upload: average 120 KB/s, peak 8.4 MB/s at 14:05").
  - Each chart supplies `accessibilityChartDescriptor` (`AXChartDescriptorRepresentable`): a date x-axis, a value y-axis and one `AXDataSeriesDescriptor` per series of averages. This gives VoiceOver's Audio Graph for little code, so it is in.
  - The picker is a standard control; the panel title names the item.
  - Range changes animate only when Reduce Motion is off.
- **Opening it:** the dropdown's graph view gets `.opensHistory(of: FeatureID)`. When the app provides an `OpenHistoryAction` in the environment (history on and the store open), the graph becomes a plain button with `.help("Show History")`, the accessibility hint "Shows history", the button trait, and a small `arrow.up.left.and.arrow.down.right` glyph in `.secondary` at its top-right corner while hovered. Otherwise the graph is unchanged.

### 5.10 Tests

- Pure maths in `GaugeCore` and `HistoryKit`: bucket alignment, folding, merge (weighted mean, min, max), rollup horizons, retention cutoffs, gap splitting with the 1 s / 2 s / 5 s intervals, nearest-point lookup.
- Store round-trips in a **per-test temporary directory** (`FileManager.default.temporaryDirectory/gauge-history-tests/<test name>-<UUID>`), removed in `defer`. They cover the schema, migration from v0, a newer `user_version`, a garbage file, merge-upsert, rollup, trim, clear and backward clock purge.
- The recorder with fake sources, a manual `HistoryClock` and an in-memory or temporary store: flush cadence, freshness, sleep and wake, clock jumps, switching off, clearing.
- No test writes to `~/Library/Application Support`. Settings tests reuse the stable-suite pattern from `SettingsStoreTests` (`test.gauge.<Suite>.<test>`, `removePersistentDomain` in `defer`) so no `test.gauge.<UUID>` domain is left behind.

## 6. Delivery

- **Stage 1:** `GaugeCore` additions, `HistoryKit` (store and recorder), settings, app wiring, the generic history window, and Network adopting it.
- **Stage 2:** CPU, Memory, Disk, Temperature, Fans and Battery adopt it; the docs are updated.

## 7. Decided vs left to the builder

**Decided by the user:** everything in §3.

**Designer calls (this document):** SQLite (§4.1); pull after tick (§4.2); `HistoryKit` (§4.3); the schema, flush cadence and rollup-from-finer-tier (§5.2, §5.3); the background series table (§5.4); gap threshold and skipping the first tick after wake (§5.5); backward-jump purge (§5.6); rename-aside on newer schema and delete-on-corruption (§5.7); "off" deletes the file (§5.8); `NSPanel` placement and dismissal (§5.9).

**Left to the builder:** exact paddings and annotation layout inside the ranges above; axis tick counts; the empty-state symbols.

## 8. Points for the user to confirm

1. **Hidden items don't record.** "Every item records all the time" is read as every *shown* item (§5.4). The alternative keeps every available feature running while history is on, at the cost of background reads for items the user hid (Disk and Fans are hidden by default).
2. **"Keep history" off deletes the file** (§5.8). The alternative keeps old data until Clear History or until it ages out, with no new recording.
3. **"The user-selected sensors"** is read as the hottest sensor plus the CPU, GPU and SoC groups the user shows in the Sensors settings (§5.4). Gauge has no per-sensor picker; recording other groups would mean reading their SMC keys in the background.
4. **Network orientation differs from the dropdown.** The approved history puts upload above and download below; the dropdown's graph (native-ui §5.2) puts download above. The plan follows the approval. Disk keeps the dropdown's read-above, write-below.
