# Keystone

A native macOS app in SwiftUI. It runs on this Mac only, with a local
SwiftData database and no server.

## Where this sits

- Keystone itself, in `src/KeystoneMac/` of the repo. The `CLAUDE.md` at the repo root has the Swiss rules and how to
  work with the owner. The earlier .NET app was removed; `git show c1ed251:CLAUDE.md` describes it.
- `README.md` at the repo root lists every feature for people; update it with each story that adds or changes one.
- The plan: `docs/STORIES.md` (backlog, milestones M1–M7), `docs/GLOSSARY.md` (one name per thing),
  `docs/screens/INDEX.md` (every screen of the earlier app; the PNGs are local only).
- Bundle id `ch.keystone.native`, data in `~/Library/Application Support/KeystoneMac/`, installed to
  `~/Applications/Keystone.app`. The earlier app was `ch.keystone.app` in `/Applications`.
- No real names or financial data in code, tests or snapshots: seed data is the fictional Meier family.

## Layout

- `ARCHITECTURE.md`: targets, seams, the inspector form, threading.
- `Sources/Keystone/` the app. `App.swift` has the window, menus, and the database location.
- `Sources/KeystoneKit/` rules and data logic with no SwiftUI. Tests in `Tests/KeystoneKitTests/`.
- `Package.swift` a Swift package. There is no Xcode project.
- `build.sh` builds, signs, and installs `~/Applications/Keystone.app`.
- `Icon/AppIcon.icon` the app icon, an Icon Composer file (JSON plus SVG layers). `build.sh` compiles it with `tools/make_icon.sh`; `tools/icon_review.sh` renders every look into one PNG.
- `docs/` the brief, the screen index, and the user stories, when they exist.

## Build and check

- Build and install: `./build.sh`. Add `--open` to restart the app with the new build. The build shows warnings; fix them.
- For other people: raise the version in `Info.plist.in`, then `./build.sh --dmg` makes `artifacts/Keystone-<version>.dmg`
  (Apple silicon and Intel, signed ad hoc, not notarized; `tools/dmg-readme.txt` goes into it). Check the app in it with
  `APP_BIN=<app>/Contents/MacOS/Keystone tools/selftest.sh`.
- Unit tests: `swift test --scratch-path ~/Library/Developer/Keystone/test-build`.
- Self-test (the app's real functions on a /tmp store): `tools/selftest.sh`. Exit 0 when every check passes. Add a check for every story with logic in `SelfTest.swift`.
- After every UI change, take snapshots with sample data and look at them: `tools/snap.sh`.
  It writes `/tmp/Keystone-shots/<page>-light.png` and `-dark.png` for every sidebar page, and `settings-<tab>-light.png` and `-dark.png` for every Settings tab, then quits. `APP_SNAPSHOT_PAGES=all,settings tools/snap.sh` limits the pages.
  For a panel, sheet, or popover, add a capture to `Snapshot.swift` like the Settings loop.
- Snapshots, seed data, and the self-test refuse to run without `APP_STORE` in /tmp.
- Never test against the real database in `~/Library/Application Support/KeystoneMac/`, and never touch the earlier Keystone's data in `~/Library/Application Support/Keystone/` (S-008 only reads a copy).
- Then check the grid: `tools/grid-lint.sh` and `swift tools/check-layout.swift /tmp/Keystone-shots/*-layout.json`. Both print PASS.
- A change is done when the build has no errors, the grid checks pass, and you looked at the light and dark snapshots.

## Translations

- Every UI text needs German in `Resources/Localizable.xcstrings`. After changing texts, run `tools/strings.sh`; it lists
  texts without German. `TranslationTests` fail until each has one (Swiss spelling: ss, «», du).
- Counted texts (`^[\(n) entry](inflect: true)`) need German `one`/`other` plural forms: Foundation doesn't inflect German.
- In a ternary, keep both branches `String(localized:)` or both literals; one plain `String` makes the other untranslated.
- See German: `tools/snap.sh -AppleLanguages "(de-CH)" -AppleLocale de_CH`.

## Design rules

- Design rules: `design/DESIGN-SYSTEM.md`. Use its tokens; never raw colors, radii, or durations. The plan (shell, menus, empty states): `docs/DESIGN.md`.

- Use Apple's controls and system styles. Only the accent color is custom: `UI/Theme.swift` (`ThemeStore.defaultID`). People change it, and light or dark mode, in Settings > Appearance.
- Views use `.tint`, `Palette.accent`, `Palette.accentText` (accent-colored text), and `Palette.onAccent` (text on an accent fill). Never hard-code colors, radii, or durations in views.
- Compare accents: add `APP_ACCENT=<id>` to the snapshot command.
- Spacing comes from `Space` in `UI/Grid.swift`, on a 4 pt grid. Mark custom pages and cards with `.gridArea` and `.gridProbe`.
- Windows open calm: `.noInitialFocus()` on every window and sheet (no focus ring or selected text on open), `.fitsContent()` on sheets and Settings tabs (no scroll bar with nothing to scroll). System scroll bars. Both in `UI/WindowBehavior.swift`.
- Settings: one tab per topic in `SettingsView.swift`, one grouped Form per tab. Add a case to `SettingsTab` for a new tab.
- Window chrome (title bar, toolbar, sidebar, menus, sheets) stays system. Buttons use system styles, like `.borderedProminent`.
- Colors: `.primary`, `.secondary`, `.tint`, and system colors. Never fixed grays or white for text.
- Every action has a menu bar item and a keyboard shortcut.
- `Label` for icon and text pairs. SF Symbols for icons.
- `ContentUnavailableView` for empty states.
- Liquid Glass belongs to floating controls only, never to content.

## Skills

The bama plugin has a skill for each step: `mac-design` (design rules),
`design-system` (accent and tokens), `layout-grid`, `ux-design`,
`swift-swiftui`, `os-integrations`, `performance`, `build-and-verify`,
`test-mac-app`, `app-icon`, `user-stories`, and `improve-loop`. Use them.

## Git

- Commit after each working change, with a message that says what the user can now do.
