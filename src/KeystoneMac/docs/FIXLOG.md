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
