# Changelog

## v1.4.2 Soundtrack Edition (pre-release)
- Initial folder selection before installation directories, logs or lock creation; A:\STALKER remains only the default.
- All component paths, archive search and free-space checks follow the chosen local drive/folder; spaces and Cyrillic are supported.
- Dedicated yes/no, file-source and manual-action dialogs with button consequence descriptions; no unnecessary text/numeric input or duplicated confirmation buttons.
- Music stays off until manually enabled; loop and initial volume 28% retained. Removed track/art picker controls.
- Windows tests cover safe cancellation at actual startup, path validation, component paths, dialog controls and manual music playback.

## v1.4.1 Soundtrack Edition (pre-release)
- Optional MP3 embedded byte-for-byte in the single executable.
- Autoplay, loop, volume slider (initial 28%), mute and track selection.
- Local build accepts an MP3 path. Music-free CI artifacts are kept separate from soundtrack releases.
- Windows playback, loop, controls and preview GUI verified; full game installation remains untested.
- Replaced the failing native wrapper with an in-process Windows PowerShell STA host; build needs no Python/MSVC.
- Added resource SHA256 validation, GUI-only preview and Windows smoke checks.

## v1.4.0 Portable
- Native Windows x64 executable with embedded PowerShell 5.1 script.
- Preserves PDA GUI, interactive questions, progress, first-launch initialization, log files and previous installation markers.
- Archive and music discovery includes EXE directory, even with temporary extraction.
- Source packaging, GitHub Actions CI and tag-triggered release workflow.
- No game files, original audio or external artwork redistributed.
