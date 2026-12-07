# Gauge Native UI — Design

- **Date:** 2026-12-07
- **Status:** Draft, pending approval
- **Extends:** [`2026-12-07-menubar-monitor-design.md`](2026-12-07-menubar-monitor-design.md) §7 *Native look*. That rule still holds. This document says what the native look actually is.
- **Mockups:** `.superpowers/brainstorm/42761-1796640696/content/` (local, git-ignored): `dropdown-family.html`, `dropdown-family-2.html`, `menubar-items.html`, `settings-window.html`.

---

## 1. Intent

The first CPU dropdown (Task 8) met the native-look rule, but the user found it **generic**. It was a grouped `Form` of label/value rows: it looked like a settings page that happened to contain numbers. On a 14-core Mac it was mostly 14 identical bar rows.

The goal is a UI that looks **professional and like a first-party Mac app**. It should feel like something Apple would ship next to Control Center and Activity Monitor, not a generic SwiftUI form.

The user picked every direction below from mockups:
- Dropdowns: the **Control Center tile** style (option A), with the **real menu items** at the bottom from option C.
- Menu bar: **every style is available, and the user chooses one per item**.
- Settings: System Settings layout with **picture-tile style pickers and a live preview**.

## 2. Goals, non-goals, anti-goals

**Goals**
1. One dropdown pattern used by all six features, so the app looks like one product and contributors have a template to copy.
2. The headline number is readable in under a second. History is visible without opening anything else.
3. Dense data (14 cores, 46 sensors) is summarised, not listed in full.
4. Every menu bar item offers every display style. The user picks one per item in Settings and sees a live preview.
5. Everything adapts automatically to light/dark mode, accent colour, Increase Contrast, Reduce Transparency and Reduce Motion.

**Non-goals (this design)**
- A custom theme or colour picker.
- Rearranging items inside Gauge. The standard macOS ⌘-drag in the menu bar is the only way to reorder.
- Notifications. The warning colour is in scope; alerts are not (already Plan 2).
- Fan control, GPU, or any data the parent spec defers.

**Anti-goals: failure even if it works**
- Anything that looks like a web dashboard: gradients on controls, glows, custom fonts, card shadows inside the popover, emoji.
- A colourful menu bar. Apple's own menu bar extras are single-colour templates.
- Copying another app's layouts, wording or visuals. Gauge must not look like a clone.
- Bigger popovers than the content needs. The fixed 320×480 frame goes.

## 3. Constraints
- Inherits all of the parent spec §3 and the global constraints: macOS 14+, standard SwiftUI/AppKit, SF Symbols, system colours and materials, Swift Charts for graphs.
- Popovers stay `NSPopover` hosting SwiftUI (parent spec §5.3).
- macOS 14 has no SwiftUI Liquid Glass API. Tiles use a semantic fill (`.fill.quaternary` or equivalent) on the popover's own material, which reads correctly on macOS 14 through 27.

## 4. Approaches considered

### 4.1 Dropdown

| | Approach | Trade-off | Decision |
|---|---|---|---|
| **A** | Control Center tiles: header with big number, then rounded tiles for graph and detail | Most like current macOS; compact; room for a graph and a list | **Chosen** (user) |
| B | Graph first, like Activity Monitor: large axis graph, big figures, heat-map grid, table | Strongest "pro tool" feel, but taller and denser; heat maps are harder to read exactly | Rejected |
| C | A real `NSMenu`-style menu | The most Apple-like, but too little room for graphs and detail | Rejected as the body; its **menu items** are kept for the bottom of A (user) |

### 4.2 Menu bar presentation

| | Approach | Decision |
|---|---|---|
| A | SF Symbol + value | Kept as a style, and is the **default** (designer call: calmest, narrowest, closest to Apple's own items) |
| B | Tiny caption over value | Kept as a style |
| C | Graph / ring / bar meters | Kept as styles |
| — | Pick one global look | Rejected: the user wants every style, chosen per item |

## 5. The design

### 5.1 Dropdown anatomy (all features)

```
┌────────────────────────────────────┐
│ CPU                          38%   │  ← Header
│ Apple M4 Max · 14 cores            │
│ ╭────────────────────────────────╮ │
│ │  ▁▂▃▅▄▆▅▇▆▅▆▇  (history graph)  │ │  ← Graph tile
│ │ ● System 11%  ● User 27%  Idle  │ │
│ ╰────────────────────────────────╯ │
│ ╭────────────────────────────────╮ │
│ │ CORES     Performance·Efficiency│ │  ← Detail tile(s), 1–2
│ │ ▇▆█▄▅▃▂▂▁▁   ▆▆▅▅               │ │
│ ╰────────────────────────────────╯ │
│ ╭────────────────────────────────╮ │
│ │ TOP PROCESSES                   │ │
│ │ [icon] Xcode             142%  │ │
│ ╰────────────────────────────────╯ │
│ ────────────────────────────────── │
│ Open Activity Monitor…             │  ← Menu items (hover highlight)
│ Gauge Settings…               ⌘,   │
└────────────────────────────────────┘
```

| Part | Spec |
|---|---|
| **Popover** | Width 320 pt. Height fits the content (no fixed height); capped at the screen height, after which the detail tiles scroll. Standard `NSPopover` material and arrow. |
| **Header** | Left: feature name (`.headline`) and a context line (`.caption`, `.secondary`), e.g. chip and core count, or "Hottest: CPU Die 4". Right: headline value in large light digits (≈ 26 pt, `.light`, monospaced digits) with the unit smaller and `.secondary`. Network shows two stacked values (↓/↑). |
| **Tile** | Rounded rectangle, ≈ 10 pt continuous corner radius, semantic quaternary fill, 10 pt horizontal inset, 8 pt gap between tiles, 10–12 pt inner padding. No shadows and no borders. |
| **Tile title** | Small caps-style caption (`.caption`, semibold, `.secondary`), optional right-aligned qualifier. |
| **Graph tile** | Swift Charts area + line, about 60 pt tall, last ~10 min. A legend row underneath shows coloured dots with live values. Two-way data (network, disk) uses a **mirrored** graph around a centre line. |
| **Rows** | Label leading, value trailing in monospaced digits and `.secondary`. Process rows show the app's real icon (`NSRunningApplication.icon`, or a generic icon for daemons) at 18 pt. |
| **Menu items** | Below a hairline separator: full-width rows with menu-style hover highlight (accent colour, white text) and a keyboard shortcut on the right where one exists. They act like `NSMenuItem`s: clicking runs the action and closes the popover. |
| **Unavailable** | Values show "—", and graphs and bars dim. This is the rule that already exists. |

**Colour use inside dropdowns.** Each series uses one system colour, the same everywhere, so a colour always means the same thing:

| Meaning | Colour |
|---|---|
| CPU user, memory "app", network download, generic capacity | `.blue` (system) |
| CPU system, network upload | `.red` / `.pink` (system) |
| Efficiency cores | `.cyan` (system) |
| Memory pressure, battery, disk read | `.green` (system); pressure goes `.yellow` / `.red` as Activity Monitor does |
| Temperature, disk write, wired memory | `.orange` (system) |
| Compressed memory | `.purple` (system) |

These are SwiftUI system colours, so they adapt to light, dark and Increase Contrast. Nothing in the dropdowns uses custom hex colours.

### 5.2 The six dropdowns

| Feature | Header | Graph tile | Detail tiles | Menu items |
|---|---|---|---|---|
| **CPU** | `CPU` / chip · N cores / total % | Stacked user + system area; legend with System, User, Idle | **Cores**: one bar chart, Performance group then Efficiency group with a small gap (not one row per core). **Top Processes**: 5 by default, with icons, % can exceed 100 | Open Activity Monitor… · Gauge Settings… |
| **Memory** | `Memory` / "X GB of Y GB used" / used % | Memory pressure, green → yellow → red, status word top-right | **Breakdown**: one stacked bar (App, Wired, Compressed) plus rows with sizes, then Swap Used. **Top Processes** by memory | Open Activity Monitor… · Gauge Settings… |
| **Sensors** | `Sensors` / "Hottest: <sensor>" / hottest °C/°F | Hottest-temperature history (orange) | **Temperatures**: grouped rows (CPU avg of N, GPU, Memory, Battery…), then a "Show all N sensors" disclosure that expands the full labelled list in place. **Fans**: per fan, rpm plus a bar from min to max | Gauge Settings… |
| **Network** | `Network` / active service and name / ↓ and ↑ rates stacked | Mirrored: download above, upload below; peak noted | **Interfaces**: per active interface, rates; local IP. **This Session**: downloaded and uploaded totals | Open Network Settings… · Gauge Settings… |
| **Disk** | `Disk` / startup volume and free space / startup volume used % | Mirrored: read above, write below | **Volumes**: name, "used of total", and a capacity bar for each mounted volume, with an "external" tag | Open Disk Utility… · Gauge Settings… |
| **Battery** | `Battery` / state and time ("Charging · Full in 38 min") / charge % | Charge history (green) | **Health**: Condition, Maximum Capacity, Cycle Count (same terms as System Settings). **Power**: adapter, charge/discharge watts, temperature | Open Battery Settings… · Gauge Settings… |

Sensors' Temperature and Fans menu bar items both open the Sensors dropdown (parent spec §2).

### 5.3 Menu bar items

**Five styles, each available on every item.** The user picks one per item.

| Style | Looks like | Notes |
|---|---|---|
| **Symbol & Value** (default) | `[cpu] 38%` | SF Symbol + number. Network: one symbol + the larger rate, or stacked ↑/↓ |
| **Label & Value** | small `CPU` caption above `38%` | Two lines in ~9 pt; Network shows ↑ and ↓ on its two lines |
| **Graph** | tiny sparkline ~34×16 pt | Optional "Show value next to graph" |
| **Ring** | 16 pt ring | Optional value next to it |
| **Bar** | thin vertical capacity bar; Network shows two (↑/↓) | Optional value next to it |

Rules:
- **Single-colour.** Everything in the menu bar renders in the menu bar's own foreground colour (template-style), so it follows light/dark wallpaper tinting like Apple's items. The current `MeterRing`/`MeterBar` `.tint(.accentColor)` changes to the primary foreground colour.
- **Warning colour is the only exception.** Each item with a meaningful limit has a "Highlight in red above" threshold (CPU %, memory pressure, temperature, low battery). Past it, the value turns system red.
- **Steady width.** Numbers use monospaced digits and a fixed-width slot for the expected range, so items don't jiggle as values change.
- **Value semantics** per item: CPU total %, Memory used % (or pressure), Temperature hottest, Fans fastest rpm, Network ↓/↑, Disk startup volume % (or activity), Battery %.
- `MenuBarStyle` today has four cases (`value`, `graph`, `ring`, `bar`). It gains **`labelValue`**, and **every item supports all five**. The per-item `supportedStyles` list stays for features where a style is meaningless, but the default expectation is "all five".

### 5.4 Settings window

System Settings layout (`NavigationSplitView`, sidebar + grouped `Form`), opened with **Gauge Settings…** or ⌘,.

**Sidebar**
- `General`
- *Menu Bar Items* section: one row per **menu bar item** (CPU, Memory, Temperature, Fans, Network, Disk, Battery), each with a coloured SF Symbol tile like System Settings rows. Items that are switched off show a trailing "Off" in `.secondary`. *(Changed from today's in-row mini switches, which System Settings doesn't use.)*
- *About* section: `About Gauge` (version, licence, GitHub link, Check for Updates…).

**Item page** (e.g. CPU)
1. **Header group**: large symbol tile, "Show in Menu Bar" title, one-line description, and the switch.
2. **Menu Bar Style** group:
   - A **live preview strip**: a miniature menu bar showing this item in the chosen style, with neighbouring items dimmed. It updates the moment a tile is clicked.
   - **Picture tiles**, one per style (Symbol & Value, Label & Value, Graph, Ring, Bar), in a row under the strip. The selected tile gets an accent-colour ring. This works the same way as the Appearance picker in System Settings.
   - "Show value next to graph/meter" switch, visible for Graph, Ring and Bar.
   - "Highlight in red above" slider with the value shown, where it applies.
3. **Dropdown** group: feature-specific options (CPU: Show cores, number of top processes; Sensors: which groups are shown; and so on). These come from each feature's `settingsView`.

**General page**: Launch at login, Update interval, Temperature unit. These exist today and are unchanged.

## 6. What changes in today's code (for the planner)

| Area | Today | Change |
|---|---|---|
| `CPUDetailView` | Grouped `Form`, fixed 320×480 | Rebuild with the shared dropdown parts (§5.1) |
| `GaugeUI` | `Sparkline`, `MeterRing`, `MeterBar` | Add shared dropdown building blocks: header, tile, tile title, legend, mirrored graph, process row, menu-item row. Every feature uses these, so the look is consistent and contributors can't drift from it |
| `PopoverContent` | Settings… / Quit button footer | The feature supplies its own menu items, and the app appends "Gauge Settings… ⌘,". Quit moves to Settings/About and stays reachable with ⌘Q while the popover is focused |
| `MenuBarStyle` | 4 cases | Add `labelValue`; display names and preview tiles |
| `MeterRing` / `MeterBar` | accent tint | Primary foreground (single-colour); red only past the threshold |
| `CPUMenuBarLabel` | 4 styles | 5 styles, threshold colour, steady width |
| `SettingsView` sidebar | Mini switches per feature | One row per menu bar item with "Off" status; About section |
| `FeatureSettingsPane` | Toggle + text `Picker` per item | Header group, preview strip, picture-tile style picker, threshold slider |
| `SettingsStore` | enabled, style per item | Add per-item `showValue` and `threshold` |

## 7. Scope and resolved details (designer calls after the builder check)

1. **Build scope.** Only CPU exists today, and the foundation plan leaves the other five features to Plan 2. The UI plan therefore builds: the shared `GaugeUI` dropdown parts, the CPU dropdown rebuilt on them, all five menu bar styles for CPU, and the new Settings window. Memory, Sensors, Network, Disk and Battery are built in Plan 2 directly to §5.2 using those parts. §5.2 is their contract.
2. **Ring and Bar scale.** Each item supplies a fraction from 0 to 1:
   - CPU, Memory, Disk and Battery use their natural percentage.
   - Fans use (rpm − min) ÷ (max − min) from the SMC.
   - Temperature uses a fixed 20–105 °C range.
   - Network auto-scales to the peak of the last ~10 minutes, with a floor of 1 MB/s so an idle line doesn't look full.

   `MenuBarItem` gains a `fraction` input alongside the value text. All five styles stay available on every item.
3. **What the menu bar value means.** There is one fixed choice per item and no user setting in v1:
   - Memory shows **used %**. Pressure appears through the warning colour, described in item 4.
   - Disk shows the **startup volume used %**.

   This replaces "(or pressure)" and "(or activity)" in §5.3.
4. **Warning colour.** The setting is optional per item and is either off or a comparison plus a value. Defaults:

   | Item | Control | Default |
   |---|---|---|
   | Temperature | slider, above | **on**, 95 °C (shown in the user's unit) |
   | Battery | slider, **below** | **on**, 20 %, not while charging |
   | Memory | switch: "Highlight when memory pressure is high" | **on** (red pressure level) |
   | CPU, Fans, Disk | slider, above | off (CPU suggests 90 %, Disk 90 %) |
   | Network | none | — |

   A fresh install only shows red for real trouble.

## 8. Decided vs left to the builder

**Decided by the user:** dropdown direction A with option C's menu items; all menu bar styles available and chosen per item in Settings; the Settings window with picture tiles and a live preview; the Network, Disk and Battery contents as shown in the mockups.

**Designer calls (stated to the user, not objected to):** the scope, scaling, value and warning-colour rules in §7; Symbol & Value is the default style; reordering uses ⌘-drag only; Disk is off by default; the colour-per-meaning table (§5.1); Quit moves out of the dropdowns; Sensors has no "Open Activity Monitor…".

**Left to the builder:** exact point sizes and paddings within the ranges above; the SF Symbol choice for each item and sidebar tile; how the "Show all sensors" disclosure animates (must respect Reduce Motion); the preview-strip implementation (rendering the real label views at menu bar size is preferred to images).
