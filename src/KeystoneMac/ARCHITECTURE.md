# Architecture

Keystone (native) is one Swift package with two targets. Read `CLAUDE.md` first for build and check commands.

## Targets and direction

```
Keystone (app, SwiftUI, @MainActor)  ──depends on──▶  KeystoneKit (pure logic, no SwiftUI or SwiftData)
```

- **KeystoneKit**: Swiss rules and calculations on plain values (`Day`, `Money`, runway, schedules, notice
  deadlines, QR-bills, taxes, retirement, medicines, sick pay, the person view rule…). Unit-tested with Swift
  Testing in `Tests/KeystoneKitTests`. New logic goes here first, taking plain values.
- **Keystone**: SwiftData models (`Models.swift`), one `@Observable @MainActor AppModel` split into
  `AppModel+<Area>.swift` (drafts, actions, undo per area), pages and forms in `Pages/`, design tokens in `UI/`.
  `Ledger` turns entries into Kit records once per refresh.

## Seams

- **Store location**: `APP_STORE` picks the SwiftData file; tests, snapshots and the self-test use /tmp.
- **Clipboard**: copy actions take an `NSPasteboard` (default `.general`); the self-test passes a private one.
- **Calendar** (`CalendarStore` in `MacCalendar.swift`): `MacCalendar` is EventKit; stores in /tmp get `MemoryCalendar`,
  so tests and snapshots never touch real calendars. The sync rules are pure (`KeystoneKit/CalendarSync.swift`).
- **Notifications** (`NotificationScheduler` in `MacNotifications.swift`): UserNotifications, or `MemoryNotifications`
  for stores in /tmp. When things are reminded is pure (`KeystoneKit/Reminders.swift`); `AppModel+Reminders` words it.
- **App lock** (`Authenticator` in `AppLock.swift`): `MacAuthenticator` is LocalAuthentication (Touch ID or the Mac
  password); stores in /tmp get `MemoryAuthenticator`, so tests and snapshots never show a prompt.
- **Who is signed in** (`AppModel+Access.swift`): `memberSession` is nil for an admin, else the member. It is an
  allow-list: places, tabs, cards and new things say `isOpenToMembers`, `permitted(_:)` lets a form open or not and sets
  its owner, `mayOpen(_:)` guards links, and `inView`/`mayRead` the lists. New code that fetches data for a page or card
  asks `mayRead(_:)`. Codes are PBKDF2 hashes (`KeystoneKit/Access.swift`).
- **Phones** (`AppModel+Phones.swift`): `PhoneServer` (Kit) answers paired phones on the Wi-Fi; `scope(of:)` says what a phone's
  person may see, separately from who is signed in on the Mac. `docs/PHONE-SYNC.md` is the format. The iPhone app
  (`../KeystonePhone`) builds KeystoneKit and `KindTitles.swift` from here, so both must compile for iOS.
  The Android app (`../KeystoneAndroid`) has its own copy of the link and the due dates in Kotlin (`core/`): change both together.
- **Snapshot mode** (`APP_SNAPSHOT`) and **self-test** (`APP_SELFTEST`) run inside the real app on a seeded /tmp store.

## The inspector

`AppModel.inspector: InspectorForm?` is the one form shown in the inspector (`InspectorForm.swift`). Each form
still has a `<name>Form` property, a view over `inspector`, so forms bind to `model.goalForm` as before.
Setting a form replaces the open one; the statement form is the one that opens over another (its pension account).
A new form: a draft type, a case, an accessor in `InspectorForm.swift`, the branch ContentView's switch asks for,
and a `NewThing` case (KeystoneKit) that File ▸ New lists and `AppModel.create` opens.

## Opening a thing

`ItemLink` (`AppModel+Open.swift`) names anything Keystone can show; `open(_:)` goes to its place and opens its
form. The Overview's Needs Your Attention rows and search's results use it; new ways in (the widget, notification
actions) should too, so "where does X open" stays in one switch.

## Backups and restore

`KeystoneKit/Backups.swift` copies the store with SQLite's backup API (safe while SwiftData has it open). A restore
can't replace an open store, so `AppModel.restore` writes `<store>.restore` naming the backup and relaunches;
`Store.makeContainer` calls `Backups.applyPending` before opening, which backs up the current data first.

## Redrawing what reads everything

Views that compute from many models through `AppModel` (the Overview cards, Net Worth) read `model.dataVersion`,
which `save()` bumps, instead of holding `@Query` lists they don't use. Every change goes through `save()`.

## Launch

`AppModel.start(_:)` (`AppModel+Launch.swift`) starts everything when the window opens: seed data, the import offer,
reminders and the background watchers (calendar, backups, inbox). `LaunchMode` (normal, self-test, snapshot) is read
once there; a new watcher is one line in `start`, with the modes it skips.

## Drag and drop

- `KeystoneKit/Drops.swift` decides every drop: what an entry becomes on a tab or place (`Drops.entry`), whether a
  paper is listed under Insurance or Taxes (`PaperSection` on `Document`; `auto` keeps the guess from type, title and
  sender), and which tasks may swap places (same due day, both open).
- A drag carries plain text, one `entry:<uuid>` or `document:<uuid>` line per row (`DragPayload`), so AppKit always
  has a pasteboard item; tasks and card lists carry their `dragKey`. Table rows build the text only when a drag starts
  (`TableRow.itemProvider`), and carry the whole selection when the row is in it.
- Targets are sidebar places (`SidebarItem.entryDropTarget`/`paperSection`). Tabs and the member change live in the
  rows' context menus (Move To, Member, List Under): a segmented picker and a menu can't take drops.
- `AppModel+Drops.swift` applies them, each with Undo through `registerUndo`.

## Local AI

- `KeystoneKit/LocalAI.swift`: `AIModel` is the seam. `Ollama` (http://localhost:11434, `keep_alive` 30m, context sized
  to the paper) in the app; `CannedAI` in the self-test and `FakeModel` in unit tests, so neither needs Ollama.
  `AIDocument.read` sends a PDF's text, or a picture (PNG, 1280 px) of a scan or photo, which the vision model reads.
- `PaperAI.swift` holds the questions (instructions + JSON schema) and reads the answers: paper details, entries,
  pension figures. `People.match` maps the name on a paper to a member (a shared family name alone means shared).
- `AppModel+AI.swift`: off unless Settings ▸ Documents & AI turns it on. Answers fill only fields the user left as
  they were; a QR-bill's amount, payee and due date always win. A live test runs with `KEYSTONE_LIVE_AI=1`.

## Threading

Everything in the app target runs on the main actor. Reading PDF text, scanning QR-bills and reading the earlier
app's database run in `Task.detached` and hand plain values back.

## Reviews

`docs/architecture-review-<date>.md` keeps each check-in's candidates; `docs/FIXLOG.md` keeps bugs and their rules.

## Desktop widget

- `Widget/WidgetMain.swift` (entry, timeline), `Sources/Keystone/Widget/WidgetViews.swift` (views) and
  `Sources/KeystoneKit/WidgetData.swift` (the summary and its dates) are compiled together by `build.sh` with
  `swiftc` into `Keystone.app/Contents/PlugIns/KeystoneWidget.appex` (bundle id `ch.keystone.native.widget`). A Swift
  package can't make an app extension. The views and data are compiled into the app too, so snapshots draw them
  (`widget-light.png`); `WidgetData.swift` therefore uses nothing else from KeystoneKit.
- The widget is sandboxed (`Widget/KeystoneWidget.entitlements`) and may read only
  `~/Library/Application Support/KeystoneMac/`. Keystone writes `widget.json` there with every reminder update
  (`AppModel+Widget.swift`); test and snapshot stores write next to their /tmp store. Titles are left out while the
  app lock is on. The widget reads it again every 15 minutes and at midnight.

## Cases and money found (S-066, S-067)

- `KeystoneKit/Cases.swift` (stages, follow-up dates), `Letters.swift` + `LetterNames.swift` (letters in German, French
  and English from `LetterFacts`; a letter speaks the recipient's language, so its words are not in the string catalog)
  and `MoneyFinder.swift` (one pure rule per finding) hold the logic.
- `HandledCase` is the stored case, `CaseDraft` the sheet's fields. `AppModel+Cases.swift` starts, sends and settles;
  `AppModel+CaseLetter.swift` makes the PDF from `LetterPage`. A case whose letter is out silences its deadline
  (`isCancelling`) in attention, week, coming up and reminders.
- The models a case links to carry the inverse relationship, so deleting them clears the link.
- `AppModel+MoneyFound.swift` words the findings. Their ids are stable: Not a Problem and a case both hide by id.

## Changing the documents folder (S-069)

`FolderTransfer` (Kit) copies and compares file by file; `changeDocumentsFolder` (`AppModel+Folder.swift`) repeats until
nothing new is left, switches the folder in the same turn, and only then removes the old files. Undo is cleared on a
switch, as its paths belong to the old folder. Stores in /tmp accept only temporary folders.

## The inbox reads itself (S-068)

- `checkInbox` (every 5 s) hands the scans to `readInbox` (`AppModel+Mail.swift`), which reads them one at a time: the
  QR-bill, the words (`DocumentText`), then two questions to the local AI (`PaperAI.describe`, `PaperAI.ask`). The
  `MailReading` is kept by file hash in the settings until the paper is approved, so nothing is read twice.
- `prepare` turns a reading into a `MailItem`: how it is filed plus ticked steps. `KeystoneKit/Mail.swift` decides what
  may be trusted: figures and dates must stand in the paper's text, a case is matched by sender or number only, and a
  yes needs the letter's own words.
- `approve` uses the forms' own saving, split from the forms as `store(_:)`, and `saveRecord`, `savePolicy`, `settle`.
