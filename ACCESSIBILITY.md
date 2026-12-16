# Accessibility

Gauge should be usable by everyone who uses a Mac, whether they work with VoiceOver, the
keyboard, Reduce Motion or other macOS accessibility settings. This page says what Gauge
supports today, what it doesn't yet, and how to tell us about a barrier.

## Supported environments

- Apple Silicon Macs running macOS 14 Sonoma or later.
- English is the only language for now.

## What Gauge supports

- **VoiceOver.** Every menu bar item has a label and a live value, for example "CPU, 12%" or
  "Battery, 80%, charging". Dropdown headers, tiles, rows and Settings controls have labels,
  and section titles are marked as headings.
- **Charts.** The history charts carry an Audio Graph description, so VoiceOver can play a
  chart as sound and read its range and values.
- **Alternatives to dragging.** Anything you can drag also has VoiceOver actions: Move Left
  and Move Right in Menu Bar Order and in a module's Menu Bar Items, Add on each available
  style, and Remove on each item in the menu bar.
- **Keyboard.** Each module's dropdown can have its own hotkey (Settings › General ›
  Hotkeys), so you can open it without the pointer. In Menu Bar Items, a focused item can be
  removed with the Delete key.
- **Reduce Motion.** With Reduce Motion on, the history window, the address copy feedback
  and the temperature tile skip their animations.
- **System appearance.** Gauge uses standard SwiftUI and AppKit controls, system fonts and
  semantic colours, so Light and Dark mode, the accent colour, Increase Contrast and Reduce
  Transparency apply as they do in Apple's own apps. Menu bar icons are drawn in the menu
  bar's own text colour.

## Known limitations

- **Not yet checked on screen with VoiceOver from end to end.** The labels and actions above
  are in the code and covered by tests, but a full pass with VoiceOver through every menu bar
  item, dropdown and Settings page is still open on our release checklist
  ([docs/RELEASING.md](docs/RELEASING.md)).
- **Warnings use colour.** When a reading crosses its warning level, the menu bar item turns
  red. The value itself stays visible, and VoiceOver reads it, but there is no second visual
  cue besides the colour yet.
- **Differentiate Without Colour.** Graphs tell their lines apart by colour; Gauge doesn't
  yet change them when Differentiate Without Colour is on.
- **Text size.** The menu bar uses the system's menu bar font, and dropdowns use fixed system
  text styles; macOS doesn't offer a larger text setting for menu bar apps.

## Report a barrier

If something in Gauge is hard or impossible to use with the way you work, please
[open an issue](https://github.com/kevalgangani/gauge/issues/new?template=bug_report.yml) and
put "Accessibility" in the title. Tell us:

- what you were trying to do and where (menu bar item, dropdown, Settings page);
- the assistive technology or setting you use (VoiceOver, Full Keyboard Access, Reduce
  Motion, Increase Contrast, and so on);
- your macOS version and Gauge version (Settings › About).

We treat accessibility problems as bugs, not feature requests.
