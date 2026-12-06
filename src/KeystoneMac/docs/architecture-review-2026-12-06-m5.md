# Architecture review, 6 December 2026 (end of M5)

M5 added three stories (app lock, backups, inbox scans); the package is about 21'200 lines. No file passes 1'000
lines (largest: `Models.swift` 730, `SelfTestM2.swift` 605, `AppModel+Documents.swift` 577). New pure modules in
`KeystoneKit` (Backups, Inbox) carry the rules and are unit tested (168 tests). The fix log gained no entry in M5.

## What runs at launch, and in which mode  [Strong]

Files: ContentView.swift (`.task`), AppModel+Backup.swift, AppModel+Inbox.swift, AppModel+CalendarSync.swift,
AppModel+Lock.swift, SelfTest.swift, Snapshot.swift.
Signal: the same mode checks repeated in a view. ContentView's `.task` starts eight things, each behind its own test
(`SelfTest.requested`, `APP_SNAPSHOT`, `Store.isOverridden`); M5 added two (backups, inbox). M6 adds two more
(prices every 30 minutes in S-062, the widget file in S-064).
Problem: "does the self-test run the inbox watch?" is answered by reading a view. A new watcher has to copy the
right guard; a wrong one runs a timer against the self-test's store while it checks the same folder.
Proposal: one launch entry on the model, with the mode named once:

```swift
enum LaunchMode { case normal, selfTest, snapshot }   // from the environment, once
extension AppModel {
    /// Everything Keystone starts when its window opens, and what each mode leaves out.
    func start(_ mode: LaunchMode, openSettings: @escaping () -> Void)
}
```

Benefits: locality (one switch says what runs in each mode); ContentView's `.task` becomes one line; the next watcher
is one line in `start`.
Proof of same behavior: 168 unit tests, the self-test (216 checks) and the full snapshot set (124 PNGs, layout PASS)
before and after.
Plan: one commit, move only.

## Model state by area  [Worth exploring]

Files: AppModel.swift (346 lines, 69 stored properties, 7 background `Task`s).
Signal: a type near 400 lines. Each area adds a few stored properties to `AppModel` (the inbox two, backups four).
Proposal: group an area's state in a small struct (`var backup = BackupState()`), as the inspector did for forms.
Not now: the properties are commented by area and the file is under the limit; revisit at 400 lines.

## A shared list of things due  [Worth exploring, carried from M3]

The widget (S-064) needs "open tasks, bills to pay, next appointments", which the Overview's week, Needs Your
Attention, reminders and Coming Up each gather their own way. Decide when S-064 starts: the widget is the fifth caller.

## Models.swift by area  [Speculative]

730 lines. Split into `Models/<Area>.swift` when it passes 1'000.

## Considered, not recommended

- One timer for all watchers: backups (hourly), inbox (5 s) and calendar sync have different paces and stop
  conditions; one `Task` each stays simpler.
- Moving the inbox and backup folders into `DocumentFiler`: they are folders of the documents root, but neither files
  documents; separate small types read better.

## Top recommendation

`AppModel.start(_:)` (Strong): done in this check-in, one commit.
