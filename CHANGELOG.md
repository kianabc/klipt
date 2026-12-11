# Changelog

All notable changes to Klipt. Newest first.

## [1.10.0] — 2026-12-10

### Changed
- Updates now show up in the menu bar instead of interrupting you. When Klipt
  finds a new version, the menu item becomes "Update to x.y.z…" with a New
  badge, and waits until you look. It no longer puts an alert in front of you
  for something you did not ask about.
- Checking from the menu still answers immediately, since a button that does
  nothing visible reads as broken.

## [1.9.9] — 2026-11-10

### Fixed
- 1.9.8 said it would clear the oversized cache on launch. It could not: macOS
  refuses the app access to that folder. The claim is withdrawn rather than
  left to fail silently every launch.

## [1.9.8] — 2026-11-10

### Fixed
- Sync re-downloaded every synced image and file once a minute, filling
  macOS's CloudKit cache with hundreds of gigabytes. It now fetches only the
  details it needs to spot a new clip, and downloads the actual contents once,
  for clips it is actually taking.
- Klipt cannot reclaim that space itself, despite 1.9.8 claiming it would.
  macOS protects the cache folder, so the app is refused access to it even
  though you own it. Clearing it is a one-time manual step; the leak itself is
  fixed, so it will not come back.

## [1.9.6] — 2026-10-07

### Added
- Choose how often Klipt checks for updates, daily or weekly, in Settings.
  Daily stays the default.

## [1.9.5] — 2026-10-07

### Added
- Klipt starts automatically when you log in, and there's a switch for it in
  Settings. It's on by default — a clipboard manager that isn't running does
  nothing — but turning it off sticks.

## [1.9.4] — 2026-10-05

### Fixed
- Pinned text could quietly lose its pin and disappear days later. Copying the
  same text again replaced the pinned clip with a fresh unpinned one — and
  re-copying is exactly what you do with text worth pinning. Once unpinned it
  was no longer protected from the 100-per-type limit or from expiry. Only text
  was affected, since only text is deduplicated.

## [1.9.3] — 2026-10-04

### Fixed
- Klipt only looked for updates when it launched. Since it lives in the menu
  bar and is rarely quit, that meant it checked once and then never again, and
  new versions could sit unnoticed for weeks. It now checks every day while
  running.
- The update offer no longer appears while the tray is open, where it would
  steal focus and close what you were looking at.

## [1.9.2] — 2026-10-03

### Fixed
- The Mac you copied *on* also turned orange, as if the clip had arrived from
  somewhere else. Klipt keeps 100 clips per type but nothing was removed from
  iCloud, so trimmed clips were re-downloaded and announced again as new.
- Clicking the menu bar icon now clears the orange. Previously you had to open
  the tray, copy or paste something, or wait five minutes.

## [1.9.1] — 2026-10-03

### Changed
- The menu bar icon now turns orange when a clip arrives from another Mac,
  instead of showing a small dot. It goes back to normal when you open the
  tray, copy or paste anything, or after five minutes.

### Fixed
- Nothing visibly changed in the menu bar when a clip arrived. The dot was
  being drawn, but in the same colour as the icon and on top of it, so it was
  invisible.

## [1.9.0] — 2026-10-03

### Added
- Screenshots, images and files now sync between your Macs too, not just text.
  Files up to 25 MB travel; anything larger stays on the machine you copied it
  on, since it would be your own iCloud storage being spent.

### Fixed
- Clips created by dropping onto the tray, or captured as screenshots, were
  never synced — only ones copied to the clipboard were.

## [1.8.0] — 2026-10-03

### Added
- Sync between your Macs. Turn it on in Settings and text clips travel to
  your other Macs through your own iCloud, encrypted end to end so that not
  even Apple can read them. Off by default; files and images stay on the
  machine you copied them on.
- The menu bar icon pulses and keeps a small dot when a clip arrives from
  another Mac, so you know it landed without opening the tray. The dot clears
  when you open the tray, copy or paste anything, or after five minutes.
- Clips show which Mac they came from.

## [1.7.0] — 2026-10-03

### Changed
- Klipt now updates itself from GitHub Releases instead of Sparkle. The app
  checks once a day, shows you what changed, and installs on request —
  verifying the signature, the developer and Apple's notarisation before it
  replaces anything.

### Removed
- Sparkle and the appcast feed it polled.

## [1.6.0] — 2026-08-17

### Added
- Press space on a file clip for a full Quick Look preview. Images, PDFs and
  documents render properly instead of showing a generic icon.
- Double-click a file clip to open it in its default app, or hold Option to
  reveal it in Finder.
- Settings shows the exact build you're running.

### Changed
- Klipt is signed and notarised by Apple, so it opens with a single click.

## [1.5.0] — 2026-07-27

### Changed
- Klipt is now free. Clipboard history up to 30 days is unlocked for everyone.

### Removed
- License activation and the in-app purchase flow.
