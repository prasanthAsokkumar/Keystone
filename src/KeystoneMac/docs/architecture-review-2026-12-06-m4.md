# Architecture review, 6 December 2026 (end of M4)

M4 added five stories; the package is about 20'400 lines. No file passes 1'000 lines (largest: `Models.swift` 728,
`SelfTestM2.swift` 605, `AppModel+Documents.swift` 574). New pure modules in `KeystoneKit` (Search, NewThing,
BankStatement, StatementImport, ListSort) carry the rules and are unit tested (157 tests). The fix log gained two
entries; neither points at one area of the app.

## "Open this thing" is named after one feature  [Strong]

Files: AppModel+Attention.swift (`AttentionTarget`, `open(_:)`), AppModel+Search.swift, Pages/SearchPage.swift.
Signal: one type, two features. `AttentionTarget` started as "what an Overview row opens"; search (S-046) added five
cases only it uses (`entry`, `note`, `member`, `debt`, `asset`) and opens documents through `.bill`.
Problem: a reader of search code meets "attention" and "bill" for things that are neither; the widget (M5) and
notification actions will be a third and fourth caller.
Proposal: rename to `ItemLink` with `document` in place of `bill`, and move it and `open(_:)` to `AppModel+Open.swift`:

```swift
/// Something Keystone can show: its place, and its form when it has one.
enum ItemLink: Equatable {
    case document(PersistentIdentifier), bills
    case entry(PersistentIdentifier), task(PersistentIdentifier), tasks, appointment(PersistentIdentifier)
    case policy(PersistentIdentifier), contract(PersistentIdentifier), date(PersistentIdentifier)
    case warranty(PersistentIdentifier), debt(PersistentIdentifier), asset(PersistentIdentifier)
    case member(PersistentIdentifier), medicine(PersistentIdentifier), sickLeave(PersistentIdentifier)
    case note(PersistentIdentifier)
}
func open(_ link: ItemLink)
```

Benefits: locality (one file says how anything opens); names match GLOSSARY.md (Document, not bill).
Proof of same behavior: 157 unit tests and the self-test (202 checks) the same before and after.
Plan: one commit, rename only.

## Self-test leftovers meet later checks  [Worth exploring]

Files: SelfTest*.swift.
Signal: S-049's check read an older check's "Selftest Gym" contract from the shared store and failed until it
filtered by its own items. Every check cleans up by hand, and a few leave items behind.
Proposal: `SelfTest.scratch(_ models: [any PersistentModel], body:)` that inserts, runs and deletes, so cleanup can't
be forgotten. Not now: the checks pass, and moving 200 checks is a large diff for no change in behavior; use it for
M5's new checks and move old ones when they're touched.

## Models.swift by area  [Speculative]

728 lines (708 at M3). Split into `Models/<Area>.swift` when it passes 1'000.

## Considered, not recommended

- One search index kept up to date instead of gathering items per keystroke: a household has hundreds of items, and
  gathering takes well under a frame; revisit if search ever feels slow.
- A shared `DueThing` list (M3 review): still four walkers with different windows; the widget in M5 is the time.
- Moving the statement readers to their own target: they are pure and tested in `KeystoneKit` already.

## Top recommendation

`ItemLink` (Strong): done in this check-in, one commit.
