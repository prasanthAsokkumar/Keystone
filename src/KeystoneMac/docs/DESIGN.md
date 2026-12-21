# Design plan

How the native Keystone is put together on macOS 26. The earlier app's look (screens/INDEX.md) is a reference
for what each page holds, not for its chrome: the native app uses Apple's parts and keeps custom design for
the content (money tiles, the week strip, charts).

## 1. Archetype

**Sidebar window, two columns**: `NavigationSplitView` with the sidebar and one detail column that shows the
current page. Pages are dashboards and tables, not list-then-detail, so there is no middle column.

- **Forms** (add or edit an entry, document, policy, contract, member…) open in the **inspector** on the
  trailing side: the native form of the earlier app's right-hand panel. People can resize it, the page stays
  visible beside it, and View > Show Inspector (⌃⌘I) toggles it. The stories' word "panel" means this.
  An inspector, not a custom floating panel: it is less code and resizable; the flat column next to the
  floating sidebar is accepted (app-shell.md, "Pick the right side").
- **Short tasks** that must finish first open as a **sheet**: Add Account, Import from Earlier Keystone,
  Import Bank Statement (review list), Restore Backup.
- **One value on screen** gets a **popover**: Match Bank Balance, Extra Payment, Borrowed More, refill a
  medicine.
- **Settings** is the standard Settings window (⌘,).
- **Entry points outside the window** (later milestones): the Desktop widget (Later), notifications with
  actions (M3), drag and drop of files onto the window and the Dock icon (M2), the scan inbox folder (M5).
  There is no quick-capture panel in version one: adding happens where the numbers are visible.

## 2. Information architecture

Sidebar, two levels at most: section headers and places. Tabs of a place are a segmented control in the
toolbar's centre (`.principal`), not sidebar rows, so the sidebar stays as short as the earlier app's.

| Section | Place (SF Symbol) | Tabs |
| --- | --- | --- |
| — | Overview (`square.grid.2x2`) | — |
| Money | Transactions (`list.bullet.rectangle`) | Income · Expenses · Recurring · Transfers · Year |
| | Debts (`creditcard`) | — |
| | Assets (`chart.pie`) | — |
| | Net Worth (`chart.line.uptrend.xyaxis`) | — |
| | Retirement (`shield.lefthalf.filled`) | Accounts · Plan for 65 · Retire Early |
| | Planning (`target`) | Savings Goals (What If is Later) |
| Paperwork | Documents (`doc.text`) | — |
| | Insurance (`umbrella`) | — |
| | Taxes (`building.columns`) | — |
| | Contracts & Dates (`calendar.badge.clock`) | Contracts · Important Dates · Warranties |
| Home | Household (`person.2`) | one tab per member |
| | Agenda (`checklist`) | Tasks · Appointments |
| | Notes (`note.text`) | — |

- The earlier app's Entries | Year tabs and the Income/Expenses/Recurring/Transfers sub-tabs become one
  segmented control: one level of tabs per place.
- The **person view** (S-037) is a menu in the sidebar's bottom inset ("Everyone" / a member), mirrored in
  View > Show. A bar under the toolbar says who is shown, with "Show Everyone".
- **Search** (S-046): `.searchable` in the toolbar's trailing area, global across places; results replace the
  page while there is text, best match first (people, insurance and contracts before the many entries), each with
  a kind chip, and a count. ⌘F (Edit ▸ Search Everything) focuses it; Return opens the first, Escape clears.
- The window title is the place ("Transactions"), the subtitle the tab or the year.

## 3. Command map

Every action has a menu bar item; frequent ones have a shortcut. Toolbar items repeat menu items, never the
reverse. Labels follow GLOSSARY.md (Title Case in English).

| Menu | Item | Shortcut | Notes |
| --- | --- | --- | --- |
| Keystone | About Keystone, Settings… | ⌘, | |
| File | New Entry | ⌘N | Type preset from the current tab (Expense on Expenses…) |
| | New ▸ Account, Debt, Asset, Pension Account, Pension Statement, Savings Goal, Document…, Insurance, Contract, Important Date, Warranty, Member, Medicine, Job, Task, Appointment, Note | ⇧⌘N = the current place's main thing, shown by name above New ▸ (New Document… on Documents, New Task on Agenda…) | Replaces the earlier app's "+ New" menu (S-047) |
| | Add Documents… | ⌘O | Takes over ⌘O: Keystone has no documents of its own (rule 46) |
| | Import Bank Statement… | ⇧⌘I | |
| | Import from Earlier Keystone… | | S-008 |
| | Export ▸ Entries as CSV…, Year as CSV…, Year Summary as PDF… | ⇧⌘E (current page's export) | |
| | Close | ⌘W | |
| Edit | Undo <action> / Redo <action> | ⌘Z / ⇧⌘Z | "Undo Delete Entry" |
| | Cut, Copy, Paste, Delete, Select All | standard | Delete removes the selected rows |
| | Search Everything | ⌘F | Focuses the toolbar's search field (S-046) |
| | Copy Summary | ⇧⌘C | Taxes summary, health summary of a member |
| View | Show/Hide Sidebar | ⌃⌘S | `SidebarCommands()` |
| | Show/Hide Inspector | ⌃⌘I | Keystone's own (see FIXLOG) |
| | Show ▸ Everyone, <each member> | ⌥⌘0, ⌥⌘1… | Person view |
| | Show/Hide Debt Names | ⇧⌘H | “Debt 1” instead of the name, everywhere |
| | Previous Tab / Next Tab | ⌘[ / ⌘] | |
| | Show/Hide Toolbar, Customize Toolbar…, Enter Full Screen | system | `ToolbarCommands()` |
| Go | Handle It | ⌘0 | Keeps ⌘1 … ⌘9 as they were |
| | Overview, Transactions, Debts, Retirement, Planning, Documents, Insurance, Taxes, Contracts & Dates | ⌘1 … ⌘9 | Sidebar order |
| | Household, Agenda, Notes, Assets, Net Worth, Shopping | ⌃⌘1 … ⌃⌘6 | the last three came later, so the others kept theirs |
| Item | Handle It ▸ Cancel, Query a Bill, Pay in Instalments, Claim on a Warranty, More Time for the Tax Return | | The same menu as New Case on Cases (S-066) |
| | Edit | ⌘E or Return | Acts on the selection on any page |
| | Mark Paid / Mark Done | ⌘K | Bills, instalments, tasks |
| | Change One Time… | | Recurring entries (S-041) |
| | Match Bank Balance… | | Accounts |
| | Ill Today, Back at Work | | Household |
| Window | Minimize, Zoom, Bring All to Front | system | |
| | Lock Keystone, or Sign Out with sign-ins on | ⌘L | S-051, S-071 |
| Help | Keystone Help, Keyboard Shortcuts | | Shortcut list |

- Context menus on every row repeat that row's Item and Edit commands (Edit, Mark Paid, Change One Time…,
  Copy, Delete), without shortcuts.
- Items that don't apply stay visible and disabled (selection passed to the commands from the App).

## 4. Empty states

`ContentUnavailableView` with one sentence and the first action as a button. Filters, totals and sort
controls appear only once there is content. Texts come from the earlier app (screens 56–62), shortened.

| Page | Title | Description | Action |
| --- | --- | --- | --- |
| Overview, no accounts | Add Your First Account | Keystone shows your money once it knows the account your salary arrives in. | Add Account |
| Overview cards | This week: "A quiet week." · Attention: "All clear." · Coming up: "Nothing in the next 3 weeks." | inline, no button | |
| Income / Expenses / Recurring / Transfers | No Income / No Expenses / No Recurring Expenses / No Transfers | One line on what goes on this tab | New Income / New Expense / New Recurring Expense / New Transfer |
| Year | No Entries in <year> | — | New Entry |
| Debts / Assets | No Debts / No Assets | Loans and things of value count in your net worth. | Add Debt / Add Asset |
| Retirement | No Pension Accounts | Add the AHV, pension fund and 3a accounts from your yearly letters. | Add Pension Account |
| Planning | No Savings Goals | | Add Savings Goal · Add Emergency Fund |
| Documents | No Documents | Drop a bill, letter or notice here. | Add Documents… |
| Insurance | No Policies | Your cover still lists what most Swiss households have. | Add Insurance |
| Taxes | Nothing for <year> Yet | Income and deductions appear as you add entries. | — |
| Contracts & Dates | No Contracts / No Dates / No Warranties | | Add Contract / Add Date / Add Warranty |
| Household | Who Lives With You? | Each member gets contacts, health basics, medicines and work. | Add Member |
| Agenda | No Tasks / No Upcoming Appointments | | (task field stays) / New Appointment |
| Notes | No Notes | | New Note |
| Search | No Results for “<text>” | Check the spelling or search all years. | — |

## 5. Feeling

**Calm and in order.** Keystone is opened to check that nothing is slipping, often on a Sunday evening.

- Motion: short, quiet, system animations; nothing bounces. Numbers change in place, no counting up.
- Words: plain, specific, never alarming. "Cancel Swiss Mobile by 12 Dec" rather than "Urgent!". Red only for
  money below zero and things overdue, always with a word.
- Colour: one green accent (the earlier app's, tuned in DESIGN-SYSTEM.md), everything else system colours.
  Money in is green with "+", money out stays primary (not red), so a normal month doesn't look alarming.
- Content first: the page is the numbers and lists; chrome stays system and quiet. Cards on dashboards are
  plain grouped backgrounds, never glass.

## 6. Shared patterns

- **Tables**: SwiftUI `Table` with sortable columns (S-049), multi-selection, context menu, Delete key,
  double-click/Return to edit. Amounts right-aligned in monospaced digits.
- **Dashboard cards**: a `Card` view (grouped background, continuous corners from the design tokens) in an
  adaptive grid; headline figure in `.title2` with monospaced digits, label `.subheadline .secondary`.
- **Undo**: every delete and bulk change goes through the window's `UndoManager` (⌘Z, named actions) and also
  shows a small notice at the bottom with "Undo" for 12 seconds (rule 43, one-click trash buttons).
- **Swiss guide notes**: a footnote style (`.footnote .secondary` with `info.circle`) under any Swiss rule,
  text "A guide, not advice." in each.
- **Money and dates**: one formatter each (CHF 1'234, "3 Jan 2027" / "3. Jan. 2027").
- **Languages**: English and German (Swiss) from a String Catalog; German labels are longer, so tiles and
  table columns size to content and are checked in German snapshots.

## Departures from the earlier app

- Sentence-case buttons become Title Case (English).
- The "+ New" button and its ⌘N menu become File > New Entry (⌘N) and File > New ▸ (S-047 updated).
- The sidebar search field becomes toolbar search; the person picker moves to the sidebar's bottom.
- Settings loses its Household tab (members live on the Household page) and its swapped cards.
- Move-and-fold card tools on Overview/Insurance are Later (S-063).
