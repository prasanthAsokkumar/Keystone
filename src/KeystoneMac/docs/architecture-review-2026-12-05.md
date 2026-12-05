# Architecture review, 5 December 2026 (end of M2)

M2 added 28 stories to a Swift package of about 15'300 lines. No file passes 1'000 lines; the largest are
`Models.swift` (647) and `SelfTestM2.swift` (605). Logic sits in `KeystoneKit` (pure, tested with Swift Testing);
the app target has one `@MainActor` `AppModel` split into `AppModel+<Area>.swift` extensions. Slow work (PDF text,
QR scanning, the import) already runs in `Task.detached`. The code is in good shape; one change pays off before M3.

## The inspector holds one form  [Strong]

Files: Sources/Keystone/AppModel.swift (15 optional drafts, `isFormOpen`, `closeForms()`),
Sources/Keystone/ContentView.swift (15-branch if-chain), every `AppModel+<Area>.swift`.
Signal: one feature touched more than 6 files. S-036 had to add its two forms in five places: two properties, the
`isFormOpen` expression, `closeForms()`, the ContentView chain. M3 adds tasks, appointments and notes forms.
Problem: "one form at a time" is a convention, not a type. Forget a line in `closeForms()` and a form stays open
behind another; forget the ContentView branch and the form never shows. Nothing fails to compile. The statement
form opening over its pension account is the one real case of two forms open, and it is implicit.
Proposal:

```swift
enum InspectorForm: Equatable {
    case entry(EntryDraft), document(DocumentDraft), insurance(InsuranceDraft), contract(ContractDraft)
    case date(DateDraft), warranty(WarrantyDraft), debt(DebtDraft), asset(AssetDraft), goal(GoalDraft)
    case member(MemberDraft), medicine(MedicineDraft), job(EmploymentDraft), sickLeave(SickLeaveDraft)
    case pension(PensionDraft)
    /// A statement opens over its account's form and returns to it.
    case statement(StatementDraft, over: PensionDraft?)
}
var inspector: InspectorForm?          // the one stored property
var goalForm: GoalDraft? { get set }   // kept, as views over `inspector`, so callers don't change
```

`isFormOpen` is `inspector != nil`, `closeForms()` is `inspector = nil`, and ContentView switches over the enum,
so a new case that isn't shown fails to compile.
Benefits: locality (a new form is one case, one accessor, one switch branch the compiler asks for); the stacked
statement form is written down; setting any form replaces the open one, which is what every caller wants.
Proof of same behavior: unit tests (111), the self-test (144 checks, including S-027's statement-over-account
and every form's save path), page snapshots before and after.
Plan: 1) add `InspectorForm` and move AppModel's properties onto it; 2) ContentView switches over the enum.

## Things that belong to a member  [Worth exploring]

Files: AppModel+Household.swift (`delete(_ member:)` clears nine types), the person view in seven pages.
Signal: a fix-log rule ("clear references yourself") that every new member-owned model must remember.
Problem: a new model with a `member` must be added to `delete(_:)` by hand, and each page filters with `inView`.
Proposal: give `Member` inverse relationships with `.nullify` for the nine types (SwiftData then clears them), or a
`MemberOwned` protocol with one list of types. Needs a check that existing stores still open with the new inverses.
Not now: the self-test covers deletion, and the inverse change is a schema change better made with M5's migration work.

## Models.swift by area  [Speculative]

647 lines, but each model is short and they change together with their area. Splitting into `Models/<Area>.swift`
is cheap and can happen when the file passes 1'000.

## Considered, not recommended

- Splitting `AppModel` into area models: the extensions already give locality; the shared `context`, undo and
  ledger would need passing around for no gain yet.
- A protocol over `ModelContext` for tests: the self-test runs on a real /tmp store and catches what matters.
- `SelfTestM2.swift` at 605 lines: M3 gets its own `SelfTestM3.swift`, as M2 did.

## Top recommendation

The inspector holds one form (Strong): done in this check-in, in one commit; self-test (144) and unit tests (111) the same before and after.
