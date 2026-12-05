# Architecture review, 5 December 2026 (end of M3)

M3 added eight stories; the package is about 18'500 lines. No file passes 1'000 lines (largest: `Models.swift` 708,
`SelfTestM2.swift` 605, `AppModel+Documents.swift` 572). New pure modules in `KeystoneKit` (Week, Attention, ComingUp,
CalendarSync, Reminders) carry the rules and are unit tested; two new seams (`CalendarStore`, `NotificationScheduler`)
have a real and an in-memory adapter each. One change pays off before M4.

## Cards that read the whole household redraw on one signal  [Strong]

Files: Pages/WeekCard.swift, Pages/AttentionCard.swift, Pages/ComingUpCard.swift, Pages/NetWorthPage.swift,
AppModel.swift (`save()`).
Signal: the same kind of bug twice. Each card computes from `AppModel` but holds `@Query` lists it never uses, only so
SwiftUI redraws it (`let _ = (documents.count, tasks.count, …)`). Each card lists a different set, by hand.
Problem: This Week reads contracts, policies and important dates but doesn't query them, so moving a notice deadline
leaves the card stale until something else changes. Every new source (S-053 inbox, M4 search) must be added to every
card's list, and nothing fails when one is forgotten.
Proposal:

```swift
// AppModel
/// Bumped after every save (ours, Undo's, the calendar sync's); views that compute from the whole household read it.
private(set) var dataVersion = 0
func save() { try context.save(); dataVersion += 1; scheduleReminders() }

// A card
var body: some View {
    let _ = model.dataVersion
    let plan = model.thisWeek()
```

Benefits: locality (one line per card, nothing to keep in step), and the stale This Week is fixed. Cards lose 5–10
unused queries each.
Proof of same behavior: unit tests (139) and self-test (177) the same before and after, plus a check that saving bumps
the version; Overview and Net Worth snapshots the same.
Plan: one commit.

## Things due, gathered four times  [Worth exploring]

Files: AppModel+Week.swift (`thisWeek`, `comingUp`), AppModel+Attention.swift, AppModel+Reminders.swift.
Signal: one source (bills, tasks, deadlines, dates, medicines) walked by four features with their own windows; M4's
search (S-046) and the widget will add more walkers.
Problem: a new dated thing (say instalments shown apart, or S-053's inbox) must be added in four places.
Proposal: `AppModel.dueThings(today:) -> [DueThing]` (kind, day, member, amount, target) built once; the four features
filter and word it. Not now: the wording and windows differ enough that the shared part is small; revisit when the
widget (M5) adds a fifth reader.

## Models.swift by area  [Speculative]

708 lines. Split into `Models/<Area>.swift` when it passes 1'000; still cheap.

## Considered, not recommended

- A view model per Overview card: the cards are thin; `AppModel` functions are what the self-test calls.
- Moving `HouseholdSettings` fields into UserDefaults: they belong with the data (test stores must not touch real ones).
- Splitting `SelfTestM2.swift`: M4 gets `SelfTestM4.swift`.

## Top recommendation

Cards redraw on one signal (Strong): done in this check-in, one commit.
