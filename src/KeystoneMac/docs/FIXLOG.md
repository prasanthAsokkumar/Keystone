# Fix log

Bugs fixed in the native Keystone: what showed, why, the fix, and the rule that keeps it from coming back.

## Add Documents sheet crashed while closing (S-014)

- Symptom: the app quit with a trap (exit 133) when the Add Documents list closed.
- Cause: each table cell read its row through a binding that force-unwrapped `model.bulkImport`; SwiftUI redraws
  the cells once more after the list is set to nil.
- Fix: the binding falls back to the row value the cell was drawn with.
- Rule: never force-unwrap model state inside a sheet's or table's bindings; it can be nil while the view goes away.

## Undo of one instalment undid two (S-013, self-test only)

- Symptom: the self-test's Undo after ticking two parts unticked both.
- Cause: `UndoManager` groups everything registered in one run-loop pass, and the self-test ticks with no event in between.
- Fix: the self-test clears the undo stack before the action it undoes. In the app each click is its own group.
- Rule: in the self-test, undo only the last action of a clean undo stack.

## Warranty form crashed on open (S-022)

Symptom: opening Add Warranty killed the app: "keypath date not found in entity Document".
Cause: `@Query(sort: \Document.date)` — `Day` is a Codable struct, stored as a composite, and SwiftData can't sort a fetch by it.
Fix: fetch without a sort and sort the array in Swift.
Rule: never sort or filter a `@Query`/`FetchDescriptor` by a `Day` field; sort in Swift (or by a plain stored type like `createdAt`).

## Undo read a deleted debt (S-024)

Symptom: none seen yet; found while adding debt payments. Deleting a debt built its Undo closure from the debt object itself.
Cause: the closure read `d.name`, `d.payments`… when Undo ran, after the object had been deleted and saved.
Fix: read every value into locals before deleting; the closure only uses those.
Rule: an Undo closure never touches a model object that the action deleted; copy its values first.

## Deleting a member left items pointing at it (S-034)

Symptom: after deleting a household member, their entries still had the member set.
Cause: the `member` relationships are declared on the items only, with no inverse on `Member`, so SwiftData's
nullify rule never ran for them.
Fix: `delete(_ member:)` clears `member` on every model that has one before deleting the member.
Rule: When deleting a model that others reference without an inverse, clear those references yourself; add new
member-holding models to `delete(_ member:)`.

## Counts showed "^[3 member](inflect: true)" (S-008, found in S-036)

Symptom: the import summary would show the raw markup instead of "3 members".
Cause: `String(localized:)` does not apply automatic grammar agreement; only `AttributedString(localized:)` does.
Fix: `Formats.inflected(AttributedString(localized: "^[\(n) day](inflect: true)"))`, used by the import sheet and the sick days.
Rule: Never put `inflect: true` markup in `String(localized:)`; go through `Formats.inflected`.

## Appointments page drew blank (S-043)

Symptom: Agenda ▸ Appointments came out empty, its content 350–750 pt above the window.
Cause: a `Text` with `.fixedSize(horizontal: false, vertical: true)` in an HStack of cards, on a page that isn't in a
ScrollView. Measured at a narrow width it asked for a huge height, and the page grew past the window.
Fix: `.lineLimit(3)` instead. A fixed-size HStack (to make the cards equally tall) did the same, so the cards keep their own heights.
Rule: Use `fixedSize(vertical:)` only inside a ScrollView; on a page that fills the window, use `lineLimit`.

## Search results drew as an empty page in snapshots (S-046)
Symptom: the search page's title said "11 results" but the window capture showed nothing under it, at any delay.
Cause: a `List` of plain `Button` rows inside the searchable detail column did not draw in the window capture.
Fix: a `ScrollView` with a `LazyVStack` of rows and dividers.
Rule: when a page captures blank but its title is right, try the rows in a ScrollView before changing waits.

## The calendar self-test failed late in the evening (S-044)
Symptom: "a later change in Keystone wins" failed after 23:00, passed earlier in the day.
Cause: the test event ran from now to an hour later, so after 23:00 it ended after midnight; the appointment form
keeps one day and refuses an end before the start, so the edit was never saved. Real appointments that cross
midnight hit the same limit (open, not fixed here).
Fix: the test event starts at 10:00.
Rule: never build test times from the current time of day; fix the hour.

## German counts read "2 Eintrag" (S-055)

Symptom: with `^[\(n) entry](inflect: true)` translated as `^[%lld Eintrag](inflect: true)`, German showed "2 Eintrag".
Cause: Foundation's automatic grammar agreement doesn't make German noun plurals on this macOS.
Fix: counted texts carry plural variations (one/other) in the String Catalog; TranslationTests check each has both.
Rule: never rely on `inflect: true` for German; give every counted text German plural forms.

## "Turns 65 in 2051" stayed English in German (S-055)

Symptom: one line of Plan for 65 showed English in the German app.
Cause: `Text(c ? "Turns 65 in \(y)…" : String(localized: "…"))`: the plain `String` branch made the literal a `String`
too, so it was neither extracted nor translated.
Fix: both branches `String(localized:)`.
Rule: in a ternary inside `Text`, `Button` or `Section`, keep both branches literals or both `String(localized:)`.

## Undoing a filed policy crashed the Insurance page (S-061, found in S-062)

Symptom: Undo after a paper added a policy, with Insurance open, stopped Keystone ("backing data was detached from a
context without resolving attribute faults", in `InsurancePolicy.kind`).
Cause: the row of the deleted policy redrew before the page's `@Query` dropped it, and read a property of a model
that no longer had a context.
Fix: `PolicyRow` draws nothing for a policy without a context or marked deleted.
Rule: a row view for a model that Undo can delete checks `modelContext != nil && !isDeleted` before reading it.

## Builds took hours (S-064)

Symptom: `./build.sh` and `swift test` ran for an hour or more.
Cause: the Mac was swapping (11 GB), and two expressions made the type checker work for seconds each: one
`WidgetData(...)` call with nested closures and maps, and the What If chart's `chartForegroundStyleScale` with ternaries
of array literals.
Fix: built in small typed steps (`widgetTasks`, `widgetBills`…; the chart's `domain` and `range` properties).
Rule: keep big initialisers and chart modifiers free of nested closures and ternaries over literals; check with
`-Xswiftc -Xfrontend -Xswiftc -warn-long-expression-type-checking=500` when a build gets slow.

## A form opened right after another closed vanished (found in S-065)

Symptom: the document form (or any form) opened while the side panel of the form before was still closing disappeared
at once; on a busy Mac it happened when filing from Insurance.
Cause: `NSSplitViewController` reports "collapsed" when its closing animation ends. SwiftUI passes that to the
inspector's `isPresented` binding as `false`, which called `closeForms()` and closed the new form.
Fix: `ContentView.inspectorShown` ignores a `false` within a second of a form opening (`AppModel.formOpenedAt`) and
opens the now collapsed panel again by reading as closed for 50 ms (`reopeningPanel`). The self-test forces the race
and checks the panel is expanded on screen, not only that the model has a form.
Rule: a binding SwiftUI writes back (inspector, sheet) must not undo a newer model change; check what is on screen,
not only the model.

## The form-panel fix above still failed at random on a busy Mac

Symptom: the S-065 self-test checks failed now and then: a form closed by itself ("no form"), or the form stayed
open with its side panel shut ("panel hidden"). It showed only while other heavy work (a build) ran.
Cause: both parts of the earlier fix were timing guesses. The late "collapsed" report arrived 0.3–0.5 s after the
next form opened on a quiet Mac, and past the 1 s limit on a busy one. And closing the binding for 50 ms to reopen the
panel was lost while the panel was still animating.
Fix: Keystone has its own View ▸ Show/Hide Inspector (⌃⌘I, `AppModel.toggleInspector`) instead of SwiftUI's
`InspectorCommands`, so the binding's `false` only ever comes from the panel. `AppModel.panelReported` treats it as a
request only while the mouse button is down (dragging the panel shut); otherwise the form stays and
`InspectorPanel.show()` expands the panel through AppKit. Each opened form also checks once, 0.7 s later, that its
panel really is expanded (`checkPanelShown`). The panel is opened again at most twice per form, so macOS shutting it
for good (a window too narrow for it) can't make the two take turns forever. The self-test now waits up to 2 s for the panel to settle, and sends a
late report on purpose.
Rule: don't tell a system report from a user request by how late it comes; route the user's request through your own
command, and fix what is on screen by asking AppKit directly.

## A click in another app could close Keystone's form (S-065)

Symptom: run from the 2.5.0 DMG while the Mac was in use, the S-065 self-test checks failed again now and then ("no form").
Cause (found by reading, not reproduced on purpose): the panel's "collapsed" counts as a request while the mouse button is down,
and `NSEvent.pressedMouseButtons` is the state for the whole Mac, so a click in another app at that moment closed the new form.
Fix: it counts only while Keystone is the active app.
Rule: `NSEvent.pressedMouseButtons` and `NSEvent.modifierFlags` say nothing about which app the user is in; ask `NSApp.isActive` too.

## A self-test run hung for half an hour

Symptom: one self-test run never finished; the app sat mostly idle but redrew all the time, and the loop of runs
waited on it forever.
Cause: most likely the form-panel fix above before it had its cap: Keystone expanding the panel and SwiftUI shutting
it again took turns without end. Lifting the cap again brought back panel failures in 3 of 10 busy runs; with the cap,
35 busy runs passed and none hung. The hang itself didn't come back, so this is not proven.
Fix: the cap (two reopens per form), and `tools/selftest.sh` now stops a run still going after 5 minutes
(`SELFTEST_LIMIT`), prints "SELFTEST STUCK" after the last check that passed, writes the main thread's stack to
`/tmp/Keystone-selftest-hang.txt`, and exits 2.
Rule: anything that answers a system report by changing the same state again needs a limit; a test loop needs a timeout.

## Undo after deleting a case ended the app

Symptom: settle a case, delete it, undo twice: "This model instance was invalidated" (found by the self-test).
Cause: the brought-back case is a new model, but the older undo step still held the deleted one's identifier, and
`context.model(for:)` hands out deleted models too. A case also kept its link to a deleted warranty.
Fix: undo steps of cases look the case up by its uuid and everything else through `AppModel.live(_:)`, which answers
nil once a model is gone; the linked models declare the inverse relationship.
Rule: in undo steps use `live(_:)`, never `context.model(for:)`; give every link to a deletable model its inverse.

## Undoing past a delete ended the app, everywhere

Symptom: mark a bill paid, delete it, undo twice: the app quits ("This model instance was invalidated").
Cause: the same as for cases, in every older area: their lookups (`document(_:)`, `policy(_:)`, …) used `context.model(for:)`.
Fix: all of them go through `AppModel.live(_:)`, which fetches and answers nil for a deleted model. The self-test undoes
past a deleted bill.
Rule: `context.model(for:)` never appears in the app; `live(_:)` is the only way from an identifier to a model.

## The local AI saw contracts in invoices and confirmations

Symptom: with the real model, a bike shop's invoice became a monthly leasing contract, a gym's confirmation that a
contract ended became a new one, and "Velo Basel" matched a case with "Fitnesspark Basel".
Cause: the canned answers in the self-test were all correct ones; names matched on any shared word, a town too.
Fix: `MailRules.record` wants the paper's type to fit and nothing from an answer to a case; towns don't identify a company.
Rule: try every new question to the model on the real one, with made-up papers, and turn its mistakes into tests.

## Self-test checks that passed without testing anything

Symptom: "no link of someone else's opens" passed, and "every link of their own opens" failed.
Cause: the test took `persistentModelID` before saving; SwiftData replaces that temporary id, so every link was dead.
Fix: save first, and check that all links open without sign-ins before checking that some don't.
Rule: take identifiers after `save()`, and pair every "doesn't open" check with one that shows it otherwise does.

## A new enum field was empty in an older database

Symptom: after opening a 2.1.0 database, every member's new `accessRole` was NULL, not `none` (seen before release).
Cause: SwiftData's lightweight migration doesn't fill in an enum's default.
Fix: the role is stored as text with a default, and read through a computed enum with a fallback.
Rule: store a new enum field as its raw text; check new columns in a database made by the last published version, not only that it opens.

## The iPhone's lock would not have covered an open sheet

Symptom: found in review: the cover lay over the pages, but a form or document open in a sheet stayed visible above it.
Cause: an overlay on the root view is below every sheet, and `quickLookPreview` shows above everything.
Fix: every sheet has `.coveredWhenLocked()`, and documents open in a sheet of our own.
Rule: on the iPhone, give every new sheet `.coveredWhenLocked()`.

## The tests hung on GitHub until its 6-hour limit

Symptom: every test started and none finished on GitHub's 3-core Macs; here they passed.
Cause: Vision's text recognition blocks its thread while other threads work for it. Run in Swift tasks, a few at once
take every thread of the small pool and wait forever. The app read scans the same way.
Fix: `VisionQueue` runs Vision on a thread of its own, one file at a time. The GitHub job stops after 30 minutes.
Rule: never call Vision, or anything else that blocks, inside a Swift task; use `VisionQueue`. To imitate a small machine:
`LIBDISPATCH_COOPERATIVE_POOL_STRICT=1 swift test`.
