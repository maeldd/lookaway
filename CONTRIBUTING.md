# Contributing

Thanks for wanting to improve Lookaway! Issues and pull requests are welcome, in English or French.

## Development

```bash
swift build          # quick debug build
./build.sh           # release .app in build/
open build/Lookaway.app
```

Open `Package.swift` in Xcode if you prefer an IDE (note that CoreMotion's headphone permission only works from the bundled `.app`, so test head tracking with `./build.sh`).

Without AirPods, use the *Preview* button in Settings or `open --env LOOKAWAY_DEMO=1 build/Lookaway.app`.

## Guidelines

- Keep the app dependency-free and privacy-first: no network calls, no screen capture.
- New settings go in `Settings.swift` (with a default) and `SettingsView.swift`, and are documented in the README settings table.
- User-facing text goes through `L("English text")` / `LF(...)`; add the French translation to `Resources/fr.lproj/Localizable.strings`.
- Keep pull requests focused; describe what you tested (AirPods model, macOS version).
