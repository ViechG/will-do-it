# Will Do It (public preview)

Menu-bar floating task panel for macOS. No Dock icon. Open from the menu-bar icon or with ⌥X.

This is a **sanitized preview** of Will Do It. It does **not** replace the installed app at `/Applications/Will Do It.app`, and the build script never copies into `/Applications`.

Preview data is isolated from the official app:

- Bundle ID: `local.willdoit.preview`
- Local store: `~/Library/Application Support/WillDoItPreview/tasks.json`

The official app continues to use `local.floatingnotes` and `~/Library/Application Support/FloatingNotes/`. Building or opening this preview will not read or write that live store.

## What was removed

- Personal task data and backups
- Calendar / schedule fixtures that contained real events
- Password, secret, or credential files

## Sample data

Synthetic demo data lives at:

- `SampleData/tasks-demo.json`
- `Tests/fixtures/tasks-demo.json` (same content; for unit tests)

Titles are fictional (`Demo: …`). Calendar-sync arrays in the sample file are empty. Dates are arbitrary demo timestamps, not real schedules.

To try the sample data, copy `SampleData/tasks-demo.json` to `~/Library/Application Support/WillDoItPreview/tasks.json` after the first launch creates that folder, or create the folder and copy it there before launching.

## Build (Apple silicon Mac + Command Line Tools)

```bash
bash scripts/build.sh
open build/FloatingNotes.app
```

If Gatekeeper blocks the first open, Control-click the app in Finder and choose Open (ad-hoc signature).

## Behavior notes

- Calendar access is **read-only** (EventKit). Completion state for calendar rows is stored locally only, in the preview directory.
- Launch at login defaults to off in preview workflows.

## License

This preview is provided for demonstration and portfolio use.
