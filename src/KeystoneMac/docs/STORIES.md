# Keystone (native) — user stories

Source: [screens/INDEX.md](screens/INDEX.md) (62 screens of the current .NET/Avalonia Keystone) and the
feature table in its `CLAUDE.md` (`git show c1ed251:CLAUDE.md`; that app has since been removed). There is no BRIEF.md or research yet; the old app is the spec.

The user is the household's owner: one person on one Mac, keeping money, paperwork, deadlines, health and
retirement of a Swiss household in order. Everything stays on the Mac.

Rules that carry over from the old app and apply to every story:
- Every text in English and German (Swiss: ss not ß, «quotes», informal "du").
- Money as `CHF 1'234`, dates as "03 Jan 2027" / "3. Jan. 2027".
- Every Swiss rule shown in the UI carries a "guide, not advice" note.
- Seed data for snapshots is the fictional Meier family in Basel (Lukas, Anna, Sofia). Every field it
  sets is one a story lets the user enter.
- Snapshot pages are named after the reference screenshots (e.g. `overview`, `form-entry`); each panel
  or sheet has its own page.

## M1 Money core

One day of use: Keystone opens with the household's real accounts and entries from the old app, shows
cash today and how long the money lasts, and new income and spending can be entered. Data survives a
restart.

### S-001 Add a bank account
As the user, I add an account (current, savings, credit card, cash) with a name, IBAN, balance today and
overdraft limit.
Screens: 23-settings-accounts.png, 30-form-account.png
Acceptance:
- [snap] `form-account` matches 30: name, type, IBAN (optional), balance today, overdraft limit, Save/Cancel.
- [snap] `settings-accounts` lists each account with icon, kind, balance (red when negative) and limit.
- [unit] Balance today becomes the opening balance so that opening + entries up to today = balance entered.
- [self] The account is still there after quitting and reopening.
UX:
- Flow: Settings > Accounts "Add Account", + New > Account, or the "Add your first account" button on the empty Overview -> sheet, Name has focus -> Return adds, the row appears selected in the list -> Escape cancels at any step
- Surface: sheet (one short task that must finish or cancel)
- States: empty list "No accounts yet. Add the account your salary arrives in." + "Add Account"; error under Name "Give the account a name."; IBAN that fails the checksum: "This IBAN isn't valid. Check the last digits." (saving still allowed without it); long names truncate with a tooltip
- Words: title "Add Account" / "Edit Account"; fields Name, Type (Current Account, Savings Account, Credit Card, Cash), IBAN (optional), Balance Today, Overdraft Limit (optional); buttons "Add" / "Save", "Cancel"; IBAN hint "Used to recognise this account in bank statements."
- Access: Tab order Name > Type > IBAN > Balance Today > Overdraft Limit; Type is a picker read as "Type, Current Account"; negative balances show a minus sign and red, never red alone
Status: done

### S-002 Add a one-time income or expense
As the user, I add an entry with description, amount, date, category, person and account.
Screens: 28-form-entry.png, 02-transactions-income.png, 03-transactions-expenses.png
Depends: S-001
Acceptance:
- [snap] `form-entry` matches 28: Expense/Income/Transfer segments, account, description, amount, person, category (pick or type), how often, date.
- [self] After Add the panel stays open and empty, ready for the next entry; Escape closes it.
- [unit] Built-in categories are stored in English and shown translated; a typed new category is kept.
- [unit] An entry without an account belongs to the first account.
UX:
- Flow: Transactions header "New Expense"/"New Income" (follows the tab), + New, ⌘N > Entry -> panel slides in beside the list, Description has focus, type preset from the tab -> Return or "Add" adds, the row appears and flashes in the list, the panel empties and keeps focus for the next entry -> Escape or × closes
- Surface: panel (input people repeat while they watch the list) — the old app's right-hand panel, kept
- States: error inline under the field: "Enter an amount above zero.", "Give the entry a description."; category field shows matching categories as you type and offers "Add “<text>”" for a new one; done: the new row is highlighted for 1 s, footer totals update in the same frame
- Words: panel title "Add Entry" / "Edit Entry"; segments Expense · Income · Transfer; fields Account, Description, Amount, Member (default "Shared"), Category, How Often (One-Time · Monthly · Quarterly · Yearly), Date; button "Add"; hint "The panel stays open, so you can add several in a row."
- Access: whole form by keyboard, ⌘1–3 switch Expense/Income/Transfer; amount field accepts 1'234.50 and 1234,50; VoiceOver reads the segment as "Entry type, Expense, 1 of 3"
Note: ⌘1–3 for Expense/Income/Transfer is not added: ⌘1–⌘9 belong to the Go menu (DESIGN.md).
Status: done

### S-003 Add a repeating entry
As the user, I set an entry to repeat monthly, quarterly or yearly from a start date, with an optional end.
Screens: 28-form-entry.png, 05-transactions-recurring.png
Depends: S-002
Acceptance:
- [unit] Monthly from 31 Jan falls on the last day of shorter months; quarterly and yearly expand correctly; nothing after the end date.
- [snap] `form-entry` with Monthly selected shows "Starts on" and "Ends on (optional)".
- [unit] Totals sum each occurrence's own amount, never the source entry's amount.
UX:
- Flow: in Add Entry, How Often: Monthly/Quarterly/Yearly -> Date becomes "Starts On" and "Ends On (optional)" appears below -> Add -> the entry lands on the Recurring tab (expense) or Income tab, with "/ mo", "/ qtr", "/ yr" after the amount
- Surface: inline in the entry panel (one more value on screen)
- States: error "The end date is before the start." under Ends On; a summary line under the dates: "12 payments of CHF 110 until 31 Dec 2027" or "Every month from 15 Jan 2027"
- Words: How Often, Starts On, Ends On (optional); never "repeat" or "schedule" in labels (the filter is "Any Schedule" in the old app — rename to "How Often")
- Access: the summary line is read after the dates; date fields accept typing and ↑↓ to step days
Status: done

### S-004 Move money between accounts
As the user, I add a transfer from one account to another, once or repeating.
Screens: 28-form-entry.png, 04-transactions-transfers.png
Depends: S-001, S-003
Acceptance:
- [unit] A transfer changes both balances and counts neither as income nor as spending.
- [snap] `transactions-transfers` rows read "Household account → Savings"; the tab is hidden with one account.
UX:
- Flow: Add Entry > Transfer (or "New Transfer" on the Transfers tab) -> fields become From and To accounts, Amount, How Often, Date -> Add -> row on the Transfers tab "Household Account → Savings"
- Surface: the same entry panel (same task, different type)
- States: Transfer segment hidden with one account; error "Choose two different accounts." under To; Transfers tab appears when a second account is added
- Words: From, To; row detail "Transfer · Monthly · Household Account → Savings"; headline "CHF 800 a month moved between accounts"
- Access: the arrow is read as "to" by VoiceOver
Status: done

### S-005 See entries on Income, Expenses, Recurring and Transfers tabs
As the user, I switch between tabs that each list one kind of entry with its own headline total, filters and footer.
Screens: 02-transactions-income.png, 03-transactions-expenses.png, 04-transactions-transfers.png, 05-transactions-recurring.png
Depends: S-002, S-003
Acceptance:
- [snap] Each tab matches its screen: headline total ("CHF 11'300 a month coming in"), filter row (search, person, account, category, schedule, clear), table, footer count and totals.
- [unit] Expenses lists one-time expenses only; monthly/quarterly/yearly expenses are on Recurring.
- [self] "New …" in the header follows the tab; a saved entry opens the tab it belongs to.
UX:
- Flow: sidebar Transactions -> Entries tab -> segmented Income · Expenses · Recurring · Transfers (⌘[ / ⌘] step through) -> filter row narrows the table -> double-click or Return on a row opens Edit Entry in the panel
- Surface: sidebar page with a segmented control and a native Table (a place people come back to)
- States: empty per tab with its own sentence and button, e.g. Expenses "No one-time expenses yet. Add a purchase, a repair or a bill. Costs that come back go on the Recurring tab." + "New Expense"; filtered to nothing: "No entries match. Clear Filters"; too much: 5,000 rows scroll smoothly, descriptions truncate with a tooltip
- Words: tabs Income, Expenses, Recurring, Transfers; headlines "CHF 11'300 a month coming in", "CHF 1'730 one-time in 2026", "CHF 3'660 a month going out"; filters Search, Member, Account, Category, How Often, "Clear Filters"; footer "3 of 3 entries · One-time: CHF 1'730"
- Access: Table rows read "Groceries, Food, Monthly, Household Account, Shared, CHF 1'100 a month"; income amounts carry "+" and green, never green alone; icon buttons in rows have tooltips ("Edit this entry", "Change or skip one time", "Delete this entry")
Status: done

### S-006 Edit or delete an entry, with Undo
As the user, I edit an entry in the same panel, or delete it and undo within 12 seconds.
Screens: 03-transactions-expenses.png, 28-form-entry.png
Depends: S-005
Acceptance:
- [self] Delete shows a notice with Undo for 12 seconds; Undo brings the entry back unchanged; ⌘Z does the same.
- [snap] `form-entry-edit` shows the entry's values and "Save changes".
UX:
- Flow: row hover pencil / double-click / Return -> panel "Edit Entry" with values -> "Save" -> row updates in place; row trash / Delete key / context menu "Delete" -> row leaves at once, notice "Deleted “Groceries”" with "Undo" for 12 s; ⌘Z = Undo Delete Entry
- Surface: the entry panel for editing; no confirmation dialog for delete (Undo makes it safe)
- States: done: notice at the bottom of the window; after 12 s it fades; deleting a recurring entry says "Deleted “Rent” and its future times"
- Words: "Edit Entry", "Save", "Delete", notice "Deleted “<description>”" + "Undo", Edit menu "Undo Delete Entry"
- Access: Delete key works on the selected row; the notice is announced by VoiceOver and its Undo is reachable with Tab
Status: done

### S-007 See cash today and how long the money lasts
As the user, I open Keystone and see cash per account, "Money lasts" with its status, this month in/out and saving this year.
Screens: 01-overview.png, 56-empty-overview.png
Depends: S-001, S-003
Acceptance:
- [unit] Runway: the first day projected cash (with overdraft) goes below zero, or "Indefinitely"; status Healthy/Watch/Critical; months without income.
- [unit] Saving this financial year = income − spending from its start month; transfers excluded.
- [snap] `overview` Money card matches 01 (four tiles); with no data it matches 56 ("Out of cash", "Match my bank balance →").
UX:
- Flow: launch -> Overview -> Money card shows four tiles; clicking Cash Today opens Settings > Accounts, Money Lasts opens the cash chart, this month opens Transactions, Saving This Year opens the Year tab
- Surface: sidebar page (Overview), tiles inline
- States: no accounts: "Add the account your salary arrives in to see your money." + "Add Account"; no income: Money Lasts shows the date in red with "Critical" and "without income"; healthy: "Indefinitely" + "Healthy"; negative balances red with a minus sign
- Words: tiles "Cash Today", "Money Lasts", "<Month>" (in/out), "Saving <year>"; status words Healthy, Watch, Critical (always as words beside the colour); "Without income 16.4 months"
- Access: each tile is one VoiceOver element: "Money lasts, indefinitely, healthy"; status never by colour alone
Note: clicking Money Lasts (cash chart) and Saving (Year tab) waits for those screens; Cash Today opens Settings > Accounts, the month opens Transactions.
Status: done

### S-008 Bring in everything from the current Keystone
As the user, on first start I import my data from the old app's database so I can switch apps without retyping.
Screens: none (one-time sheet `import-old-keystone`)
Depends: S-001, S-002
Acceptance:
- [unit] Reading a copy of a `keystone.db` made by the old app's latest migration brings every table across (people, accounts, entries and entry changes, documents with paths and hashes, insurance, contracts, dates, warranties, goals, debts and payments, assets, pension, tasks, appointments, notes, medicines, jobs, sick days, settings).
- [unit] Cash today and money lasts computed from the imported data equal the old app's figures for the same fixture.
- [self] The old database is only read, never changed; the import runs once and can be repeated from Settings.
- [manual] The owner checks their own Overview against the old app side by side.
UX:
- Flow: first launch finds the Earlier Keystone database -> welcome sheet "Bring In Your Data?" with what was found ("3 members, 4 accounts, 1,240 entries, 312 documents…") -> "Import" (default) or "Start Empty" -> progress bar "Importing entries (412 of 1,240)" -> done: Overview with the data and a notice "Imported from Earlier Keystone" ; also Settings > General "Import from Earlier Keystone…" later
- Surface: sheet (one task that must finish or cancel before the app is used)
- States: not found: no sheet, empty Overview; loading: bar with words, Cancel safe (nothing is kept until the end); error: "Unable to read the Earlier Keystone database. Quit the earlier app and try again." with "Try Again"; documents folder missing: imported anyway, rows show "File not found"
- Words: "Bring In Your Data?", body "Keystone found your data from the earlier version. It's copied, never changed.", buttons "Import" / "Start Empty"; Settings "Import from Earlier Keystone…"
- Access: Return = Import, Escape = Start Empty; progress announced every 25%
Note: M1 imports members, accounts, entries with their changes, bank references and the financial year start. Each later story imports its own tables (documents, insurance, debts…) from the same copy. A second import replaces what is in Keystone, so it never doubles.
Status: done

### S-009 Match my bank balance
As the user, I type what the bank shows today for an account and Keystone adjusts the opening balance.
Screens: 23-settings-accounts.png, 56-empty-overview.png
Depends: S-001
Acceptance:
- [unit] After matching, the account's balance today equals the typed amount; entries are untouched.
- [snap] `settings-accounts` row shows the ✓ match button; the empty Overview links to it.
UX:
- Flow: Settings > Accounts row "Match Bank Balance" (or the empty Overview's link) -> popover anchored to the row with one field "Balance at the bank today", prefilled with Keystone's figure, selected -> Return matches, the row's balance updates, notice with Undo -> Escape closes
- Surface: popover (one value tied to one control)
- States: error "Enter an amount." under the field; done: balance updates in the same frame, notice "Balance of Savings matched to CHF 30'800" + "Undo"
- Words: button "Match Bank Balance", field "Balance at the Bank Today", confirm "Match"; tooltip on the icon button "Set this account to what your bank shows today"
- Access: icon button has the tooltip and VoiceOver label "Match bank balance for Savings"
Status: done

## M2 Organize: places, paperwork and the rest of the money

One day of use: every sidebar place works, bills and papers are filed, and insurance, contracts, debts,
assets, retirement, taxes and the household are all in.

### S-010 Move between places with the sidebar and tabs
As the user, I pick a place in the sidebar (grouped Money / Paperwork / Home) and switch its tabs under the title.
Screens: 01-overview.png, 06-transactions-year.png, 09-net-worth.png, 11-retirement-plan.png, 20-agenda-appointments.png
Acceptance:
- [snap] Sidebar lists the places of DESIGN.md §2: Overview; Money (Transactions, Debts & Assets, Retirement, Planning); Paperwork (Documents, Insurance, Taxes, Contracts & Dates); Home (Household, Agenda, Notes). Settings is the Settings window (⌘,); adding is File > New (S-047).
- [self] A place reopens the tab used last; Go menu ⌘1…⌘9 and ⌃⌘1…⌃⌘3 reach every place; ⌘[ / ⌘] step through tabs.
- [snap] Page header: title, subtitle, actions on the right, tabs below.
Status: done (places without their story yet show their empty state; Household tabs per member come with S-034)

### S-011 File a document
As the user, I add a bill, letter, payslip or other paper; Keystone copies it into the documents folder as `Person/Year/Type/yyyy-MM-dd Title.ext`.
Screens: 36-form-document.png, 14-documents.png, 26-settings-documents-ai.png
Depends: S-010
Acceptance:
- [snap] `form-document` matches 36 (type, person, title, from, date, amount, due, already paid, instalments, add to expenses, notes).
- [unit] The filed path follows the pattern; a name clash gets a number; deleted files go to `Deleted/`.
- [self] Dropping a file on the window opens the form with the file attached.
- [unit] The documents folder can be changed in Settings and defaults to `~/Documents/Keystone`.
Status: done (instalments and "add to expenses" arrive with S-012/S-013; filters with S-016)

### S-012 Mark a bill paid and add it to expenses
As the user, I tick a bill as paid, or let its amount become a one-time expense on the due date.
Screens: 14-documents.png, 36-form-document.png
Depends: S-011, S-002
Acceptance:
- [unit] "Add to expenses" creates one expense on the due date in the bill's category; paying the bill keeps it.
- [snap] `documents` "To pay" column shows amount and due date, or "Paid <date>" in green.
Status: done (checked in the self-test, as it needs the database)

### S-013 Pay a bill in instalments
As the user, I split a large bill into equal parts every N months and tick each part off.
Screens: 36-form-document.png
Depends: S-012
Acceptance:
- [unit] Parts are equal in whole 5 centimes, the last takes the rest; each is editable and has its own expense and reminder.
- [unit] The bill counts as paid with its last part; open bills use next due date and amount left.
- [snap] `form-document-instalments` shows the parts list.
Status: done (each part's reminder comes with the reminders story in M3; the form view is checked by self-test, snapshots can't draw the inspector without Screen Recording)

### S-014 Add many documents at once and skip duplicates
As the user, I drop many files; Keystone lists them with guessed details and flags ones already filed.
Screens: 37-form-bulk-import.png
Depends: S-011
Acceptance:
- [unit] Duplicates: same SHA-256, same QR reference, or same sender + amount + date; they arrive unticked.
- [snap] `form-bulk-import` matches 37 empty and shows a filled list with "Show it / Skip / File anyway".
Status: done (type, date and title are guessed from the file name until the AI story)

### S-015 Read a Swiss QR-bill
As the user, I add a QR-bill PDF or photo and amount, payee, IBAN, reference and due date fill in.
Screens: 36-form-document.png
Depends: S-011
Acceptance:
- [unit] SPC 0200 payloads parse; Swico S1 /11/ gives the invoice date and /40/ "0:30" a due date 30 days later.
- [unit] QR values win over any other reading for amount, payee, IBAN and reference.
Status: done (Vision reads the code from photos and the first 3 PDF pages)

### S-016 Find a document
As the user, I filter documents by person, type, status and topic and search their titles, senders, notes and text.
Screens: 14-documents.png, 58-empty-documents.png
Depends: S-011
Acceptance:
- [unit] Search finds words inside PDFs and recognised scans (Vision OCR).
- [unit] "Past keeping time" follows the retention guide (bills 5 years after paying, tax papers 10, letters 2, payslips/contracts/policies kept).
- [selftest] The amount to pay above the table follows the filters: it adds up the bills in the list.
- [snap] `documents` matches 14; `empty-documents` matches 58.
Status: done (no `empty-documents` snapshot: snapshots run on seed data; the empty state is a standard ContentUnavailableView)

### S-017 Add an insurance policy and see when to cancel
As the user, I add a policy with premium, term end and notice period and see its "cancel by" date.
Screens: 38-form-insurance.png, 15-insurance.png
Depends: S-010
Acceptance:
- [unit] Cancel by = term end + 1 day − notice months − 1 day; auto-renewing terms roll to next year once passed; basic health insurance by 30 November.
- [unit] "Add the premium to expenses" creates a repeating expense in Health insurance / Other insurance.
- [snap] `form-insurance` matches 38; `insurance` Policies card matches 15.
Status: done

### S-018 See health costs for a year
As the user, I see per person this year's health premiums and cost-sharing bills against the year's maximum.
Screens: 15-insurance.png
Depends: S-017, S-011
Acceptance:
- [unit] Maximum = deductible + 10% share capped at 700 (children 350).
- [snap] `insurance` Health costs card with year stepper matches 15.
Status: done

### S-019 Check which common insurances are missing
As the user, I see the insurances most Swiss households have, which I have, and mark gaps "doesn't apply".
Screens: 15-insurance.png, 59-empty-insurance.png
Depends: S-017
Acceptance:
- [snap] `insurance` Your cover card; `empty-insurance` matches 59 with every kind "Not added yet".
- [self] + opens the insurance form with the kind chosen; × hides the row and is remembered.
Status: done (Your Cover card on Insurance; hidden rows can be shown again; `APP_SNAPSHOT_SCROLL=640` shows it in snapshots)

### S-020 Add a contract with its notice deadline
As the user, I add a phone, internet, gym, rent or other contract and see its cancel-by date with all deadlines of the next 12 months.
Screens: 39-form-contract.png, 17-contracts-dates.png
Depends: S-017
Acceptance:
- [snap] `form-contract` matches 39; `contracts-dates` matches 17 with contracts' and insurance deadlines together.
- [unit] The deadline rule is the same as S-017; a contract without an end date can be cancelled any time.
Status: done (Contracts tab: contracts card, then notice deadlines of 12 months with insurance; File ▸ New ▸ Contract…)

### S-021 Add an important date
As the user, I add a passport, ID, driving licence, MFK, tyre change or vignette date with a lead time and repeat.
Screens: 40-form-important-date.png, 17-contracts-dates.png
Depends: S-010
Acceptance:
- [snap] `form-important-date` matches 40; `contracts-dates-dates` lists dates.
- [unit] A repeating date moves to its next time after it passes.
Status: done (Important Dates tab, soonest first with the reminder day; repeating dates move on; File ▸ New ▸ Important Date…)

### S-022 Add a warranty with its receipt
As the user, I add what I bought, where, when and for how much, and link the receipt.
Screens: 41-form-warranty.png, 17-contracts-dates.png
Depends: S-011
Acceptance:
- [unit] Warranty until = purchase date + months (24 by default).
- [snap] `form-warranty` matches 41; `contracts-dates-warranties` lists warranties.
Status: done (Warranties tab: covered, then ended; receipt linked from Documents; Documents ▸ Add Warranty… fills it from a receipt)

### S-023 Add a debt and see when it's paid off
As the user, I add a loan (monthly, all at once, interest only) and see what's owed, next month's payment and the debt-free date.
Screens: 31-form-debt.png, 07-debts.png
Depends: S-007
Acceptance:
- [unit] Payments and interest follow the plan; payments count in money lasts.
- [snap] `form-debt` matches 31; `debts` matches 07 (four tiles, progress card).
Status: done (Debts tab: four tiles and a card per debt; payments join the ledger as debt payments, so they count in balances and money lasts)

### S-024 Pay extra or borrow more on a debt
As the user, I record an extra repayment or more borrowing on a debt.
Screens: 07-debts.png
Depends: S-023
Acceptance:
- [unit] Borrowing more grows the debt and comes in as income that isn't earnings; an extra payment shortens the plan.
Status: done (Extra Payment… / Borrowed More… on each debt card, listed under it with ×; Undo)

### S-025 Add an asset and record its value
As the user, I add shares, crypto, property, a vehicle or money lent and record its value over time.
Screens: 32-form-asset.png, 08-assets.png
Depends: S-010
Acceptance:
- [unit] One value per day; change since the last value; a nudge when the last value is over a year old.
- [unit] Units are dated lines; later-dated (still to vest) units don't count yet.
- [snap] `form-asset` matches 32; `assets` matches 08.
Status: done (Assets tab: assets today, values to update, your assets; values one per day with history in the form; dated units. Live prices left for later)

### S-026 See net worth over two years
As the user, I see net worth for the last 24 months and what it is made of.
Screens: 09-net-worth.png
Depends: S-023, S-025, S-027
Acceptance:
- [unit] Net worth on a date = cash + retirement savings + assets − debts on that date.
- [snap] `net-worth` matches 09.
Status: done (Net Worth tab: today with the change in 12 months, its four parts, and a chart of 24 month ends)

### S-027 Add a pension account and a yearly statement
As the user, I add AHV, pension fund, vested benefits or 3a/3b accounts per person and enter each year's statement.
Screens: 33-form-pension-account.png, 34-form-pension-statement.png, 10-retirement.png
Depends: S-010
Acceptance:
- [snap] `form-pension-account` (33), `form-pension-statement` (34) and `retirement` (10) match.
- [unit] Retirement savings total the latest statement of each account.
Status: done (Retirement ▸ Accounts: savings, projected pension and buy-in tiles, a card per member; statements open over their account)

### S-028 Track pillar 3a against the limit
As the user, I see per person how much I paid into 3a this year against the legal limit, and get a month-end suggestion.
Screens: 10-retirement.png, 01-overview.png
Depends: S-027, S-002
Acceptance:
- [unit] Limits per year with and without pension fund; the latest known year is reused.
- [unit] In a month's last 7 days the suggestion is income − spending this month, in whole 50 francs, up to the room left; not in December.
Status: done (Pillar 3a card on Retirement ▸ Accounts; Overview "Left This Month" card in a month's last 7 days except December, with Add Payment)

### S-029 Plan for 65
As the user, I see what I'll need at 65, what I'll have, the gap, and a 3a withdrawal plan.
Screens: 11-retirement-plan.png
Depends: S-027, S-034
Acceptance:
- [unit] 3a withdrawals spread one account per year before 65, from 60.
- [snap] `retirement-plan` matches 11.
Status: done (birth years come from the members' birth dates; "Add Birth Date" opens the member form)

### S-030 Add a savings goal
As the user, I add a goal with an amount, optional date and an account (or by hand), and see the monthly amount needed.
Screens: 35-form-goal.png, 12-planning.png
Depends: S-001
Acceptance:
- [unit] Monthly needed = (target − saved) / months left; "Add emergency fund" presets 3 months of living costs.
- [self] One click adds a monthly transfer to the goal's account.
- [snap] `form-goal` (35) and `planning` (12) match.
Status: done (the "What if" tab comes with its own story; the form shows in the inspector, checked by the self-test)

### S-031 See this year's taxes in one place
As the user, I pick a tax year and see income, deductions, assets and debts on 31 December and the papers still to collect.
Screens: 16-taxes.png
Depends: S-002, S-011, S-023, S-025, S-027
Acceptance:
- [unit] 3a capped at the limit; medical costs only above 5% of net income; health premiums listed.
- [unit] The checklist ticks a certificate when a matching document is filed.
- [self] "Copy summary" puts the year as plain text on the clipboard.
- [snap] `taxes` matches 16.
Status: done (no person filter on the page yet: S-037 narrows every page; tax bills and papers below the fold come with S-032)

### S-032 Estimate this year's tax
As the user, I enter last year's total tax (or a rate) and see about how much more I'll pay or get back.
Screens: 16-taxes.png
Depends: S-031
Acceptance:
- [unit] Rate = past tax ÷ (income − known deductions) for that year, applied to this year, minus this year's tax payments.
Status: done (also lists the year's tax bills and papers on Taxes)

### S-033 Review a financial year month by month
As the user, I see income and spending per month for a financial year and where the money goes, and export it.
Screens: 06-transactions-year.png
Depends: S-005
Acceptance:
- [unit] Any start month; planned spending after today shown apart.
- [self] Export as CSV (semicolons, BOM, 1234.50) or a one-page PDF summary.
- [snap] `transactions-year` matches 06.
Status: done

### S-034 Add a household member
As the user, I add a member with birth date, contacts, health basics and an emergency contact.
Screens: 42-form-member.png, 18-household.png, 62-empty-household.png
Depends: S-010
Acceptance:
- [snap] `form-member` (42), `household` (18) and `empty-household` (62) match.
- [self] "Copy" puts the health summary on the clipboard.
- [unit] Deleting a member deletes their medicines, jobs and sick days; their entries become shared.
Status: done (deleting asks first instead of Undo, since medicines, jobs and sick days go with the member; the form shows in the inspector, checked by the self-test)

### S-035 Add a medicine and know when it runs out
As the user, I add a medicine with dose and times, stock counted on a day and pack size, and refill with one click.
Screens: 43-form-medicine.png, 18-household.png
Depends: S-034
Acceptance:
- [unit] Runs out on = counted day + stock ÷ daily dose; "as needed" has no date.
- [snap] `form-medicine` matches 43.
Status: done (alerts on the Overview and as reminders come with M3; the form shows in the inspector, checked by the self-test)

### S-036 Add a job and record sick days
As the user, I add a job with whom to tell and by when, then use "Ill today" / "Accident" and "Back at work".
Screens: 44-form-employment.png, 45-form-sick-leave.png, 18-household.png
Depends: S-034
Acceptance:
- [unit] Certificate due date from "from day N"; Bern scale for sick pay without an insurer; per-year totals.
- [self] "Ill today" shows the steps and a message to copy for work.
- [snap] `form-employment` (44) and `form-sick-leave` (45) match.
Note: the sick days (Ill Today, Accident, Back at Work, their form, reminders and alerts) were removed on 16 Dec 2026 at the
owner's request; jobs stay. The last commit with them is 40de31e.
Status: done — Work and Sick Days cards on the member page (two columns); job form (whom to tell, by when, certificate day, insurers); Ill Today / Accident with steps, Copy Message to Work, Back at Work; per-year totals. Snapshots: household, household-ill, form-employment, form-sick-leave. Sick-day reminders and Overview alerts wait for S-039/S-042.

### S-037 Look at one person's things
As the user, I pick a person in the sidebar and every page shows only their items until I choose "Show everyone".
Screens: 49-person-view.png
Depends: S-010, S-034
Acceptance:
- [snap] `person-view` matches 49 with the bar under the title.
- [unit] Shared items (no person) are left out, as each page's own person filter does.
Status: done — Show menu at the bottom of the sidebar and View ▸ Show (⌥⌘0, ⌥⌘1…); a bar under the toolbar with Show Everyone; Transactions, Documents, Insurance, Contracts & dates, Debts, Assets and Retirement lists narrow to the member; Household opens on them. Overview lists follow in S-038/S-039; money totals stay household-wide.

## M3 Time

One day of use: the Overview says what's due this week and what needs attention, tasks and appointments
are in, and macOS notifications remind me.

### S-038 See this week at a glance
As the user, I see seven day tiles with appointments, tasks, bills, payments, deadlines and medicines running out; overdue things sit on today.
Screens: 01-overview.png, 56-empty-overview.png
Depends: S-007, S-042, S-043
Acceptance:
- [snap] `overview` This week matches 01; empty matches 56 ("A quiet week").
Status: done — This Week card first on the Overview: a summary line (counts, or "A quiet week: nothing planned."), seven day tiles from today with appointments (with times), tasks, bills, payments, notice deadlines, important dates and medicines running out, up to three per day and "+N more"; overdue tasks, bills and medicines move to today in red. Follows the person view. Snapshots: overview, empty-overview.

### S-039 See what needs my attention
As the user, I see overdue and this week's bills, tasks due, notice deadlines within 60 days, dates in their lead time, warranties ending, inbox scans, medicines running out and anyone off sick, each with "Open".
Screens: 01-overview.png, 56-empty-overview.png
Depends: S-012, S-017, S-020, S-021, S-035, S-036, S-042
Acceptance:
- [unit] Each kind appears in its window and can be hidden with the filter; hidden kinds are remembered.
- [self] "Open" goes to the item's page and opens it.
- [snap] Empty shows "All clear".
Status: done — Needs Your Attention under This Week: overdue bills and this week's (one line each, total and senders), someone off sick (what's still to do), tasks due today or overdue, today's appointments, medicines running out in 7 days or a prescription ending in 14, notice deadlines within 60 days (red under 14), important dates in their lead time, warranties ending within 30 days; urgent lines first and in red; Open goes to the page and opens the form (several bills or tasks open the list). The filter menu hides kinds, kept with the household's settings. Inbox scans were added with S-053; the 3a suggestion keeps its own card. Snapshots: overview, empty-overview.

### S-040 See what's coming up in three weeks
As the user, I see payments, appointments, unpaid bills, deadlines and dates for the next 3 weeks and the cash chart.
Screens: 01-overview.png
Depends: S-038
Acceptance:
- [snap] `overview-coming-up` shows the list and chart (history, projection).
Status: done — Coming Up below Money: tomorrow to three weeks ahead, grouped by day, with payments (category, who, signed amount), appointments (time), bills not yet in the expenses, last days to cancel and important dates; the summary says what comes in and goes out. Cash card: month-end cash for the past year (solid) and where it is heading (dashed), with a guide note. Snapshot: `APP_SNAPSHOT_SCROLL=1250 APP_SNAPSHOT_PAGES=overview` → overview-coming-up.

### S-041 Change or skip one time of a repeating entry
As the user, I change the amount of one occurrence of a repeating entry, or skip it.
Screens: 28-form-entry.png
Depends: S-003
Acceptance:
- [unit] A skipped date isn't expanded; a changed amount is used in every total.
- [snap] `form-entry-change-one` shows the date picker of regular dates.
Status: done — Edit Entry of a repeating entry has Change One Time (picker of its regular dates, Skip This Time, Amount This Time, note); Item ▸ Change One Time…; changes saved with the entry and dropped when the start or how often no longer has their date. The snapshot can't draw the inspector; the self-test covers the form.

### S-042 Add a task from the quick-add row
As the user, I type a task, optionally a due date and person, and press Enter; ticking a repeating task adds the next one.
Screens: 19-agenda-tasks.png, 46-form-task.png, 60-empty-agenda-tasks.png
Depends: S-010
Acceptance:
- [unit] Weekly/monthly/quarterly/yearly repeat creates the next task from the due date.
- [snap] `agenda-tasks` (19), `form-task` (46), `empty-agenda-tasks` (60) match.
Status: done — Agenda ▸ Tasks: quick-add row (title, due: none/today/tomorrow/in a week/in a month, who does it; Return adds and keeps the cursor), search, To Do/Done/All, rows with checkbox, member chip, due or overdue, repeat; Edit Task in the inspector; ticking a repeating task adds the next one from its due date, with Undo. File ▸ New ▸ Task focuses the row. Snapshots: agenda-tasks, empty-agenda-tasks (form-task can't be drawn; self-test covers it).

### S-043 Add an appointment
As the user, I add a timed or all-day appointment with place, person, notes and a reminder.
Screens: 47-form-appointment.png, 20-agenda-appointments.png
Depends: S-010
Acceptance:
- [snap] `form-appointment` (47) and `agenda-appointments` (20) match.
Status: done — Agenda ▸ Appointments: Next Appointment and Calendar cards, search, Upcoming/Past/All, rows with date badge, time, place, reminder bell, member chip; New/Edit Appointment in the inspector (timed or all day over several days, who, where, Remind Me, notes); File ▸ New ▸ Appointment. The Calendar card's Set Up comes with S-044. Snapshot: agenda-appointments.

### S-044 Keep appointments in step with the Calendar app
As the user, I pick one calendar and appointments sync both ways.
Screens: 20-agenda-appointments.png, 24-settings-household.png
Depends: S-043
Acceptance:
- [unit] 30 days back to a year ahead; the later change wins; deletions go both ways.
- [manual] An event added on the iPhone shows in Keystone after sync.
Status: done — Settings ▸ Reminders & Calendar: pick a calendar (asks for Calendar access first), Last Synced, Sync Now; File ▸ Sync with Calendar Now (⌃⌘S); the Calendar card on Appointments shows the state with Set Up… or Sync Now. Syncs at launch, after every appointment change, and when Calendar reports a change; 30 days back to a year ahead, the later change wins, deletions go both ways (a deleted appointment's event is remembered until the next sync; Undo keeps it). Repeating events come in once. Test and snapshot stores use an in-memory calendar. [manual] still to try: an event added on the iPhone. Snapshots: settings-reminders, agenda-appointments.

### S-045 Get reminders as notifications
As the user, I get macOS notifications for bills due, tasks, notice deadlines, dates, warranties, medicines, sick notes and 3a at a time of day I choose, and see the coming ones in Settings.
Screens: 24-settings-household.png
Depends: S-039
Acceptance:
- [unit] Ids are stable and prefixed (bill-, task-, insurance-, contract-, date-, warranty-, pillar3a-, medicine-, sick-); at most 60 scheduled.
- [snap] `settings-reminders` shows the switch, time and the coming list (on the Reminders & calendar tab — the old app shows it under Household by mistake).
Status: done — Settings ▸ Reminders & Calendar: Remind Me (asks macOS first), the hour, and the next reminders with "and N more". Bills the day before and on the day, tasks on their day, insurance and contract notice deadlines 30 and 7 days ahead, important dates in their lead time and on the day, warranties a month before, appointments at their own reminder, medicines 5 days before running out and 14 before a prescription ends, doctor's certificates, pillar 3a at month ends and in December. Planned again a moment after any save; at most 60, soonest first. Test and snapshot stores keep notifications in memory. Snapshot: settings-reminders.

## M4 Speed

### S-046 Search everything
As the user, I press ⌘F, type, and see results from every area; Enter opens the first.
Screens: 48-search.png
Depends: S-010
Acceptance:
- [snap] `search` matches 48 (title, detail, kind chip).
- [self] Escape clears; results come from entries, documents (with their text), policies, contracts, tasks, notes, people.
Status: done — Search Everything in the toolbar (⌘F, Edit menu): while it has text the page shows results from members, insurance, contracts, documents (with their text), dates, warranties, debts, assets, tasks, appointments, notes and entries; every word must match, title matches first, then by kind and newest; icon, title, detail and kind chip; Return opens the first in its place with its form, Escape clears. Snapshot: search.

### S-047 Add anything from File > New
As the user, I press ⌘N for a new entry, ⇧⌘N for the current place's main thing, or pick anything from File > New ▸; its form opens.
Screens: 28-form-entry.png, 36-form-document.png, 46-form-task.png
Depends: S-010
Acceptance:
- [self] Every form in 28–47 can be reached from File > New ▸.
- [unit] ⇧⌘N maps each place to its main thing (Documents → Document…, Agenda → Task, Household → Member…).
Status: done — File ▸ New ▸ lists every form in six groups (money; accounts, debts, assets, goals; pension account and statement; the household; agenda and notes; paperwork), each disabled when it can't apply (Transfer with one account, Medicine/Job/Sick Days without members, Pension Statement without an account). Above it, ⇧⌘N names the place's main thing (New Document… on Documents, New Appointment on Agenda ▸ Appointments). Bank statements: File ▸ Import Bank Statement… (S-048); New ▸ Task puts the cursor in the quick-add row (S-042).

### S-048 Import a bank statement
As the user, I import a camt.053/054/052 file, a CSV or a Revolut PDF and tick the entries to add.
Screens: 29-form-import-statement.png
Depends: S-005
Acceptance:
- [unit] The same bank reference is never imported twice; Revolut PDFs keep the CHF part with direction from the balance change.
- [unit] Categories are guessed from earlier entries.
- [snap] `form-import-statement` lists found entries with ticks.
Status: done — File ▸ Import Bank Statement… (⇧⌘I) reads camt.053/054/052 (collective bookings split, pending left out), CSV (German/French/English columns, one amount or debit/credit, Swiss and European numbers) and Revolut PDFs (CHF part, direction from the balance). A sheet lists every booking ticked, with date, a guessed category (earlier entries of the same payee first, then known Swiss shops and offices) and amount; bookings already imported (same bank reference) show unticked as “Already imported”. Money to or from an own account's IBAN becomes a transfer. The account is found by the statement's IBAN. Add N Entries, with Undo. Snapshot: form-import-statement.

### S-049 Sort any list by its columns
As the user, I click a column title (or "Sort by") to sort; the choice is remembered per list.
Screens: 03-transactions-expenses.png, 10-retirement.png, 17-contracts-dates.png
Depends: S-005
Acceptance:
- [self] Sort survives a restart; lists with "manual" order can be reordered by drag.
Status: done — Tables (Transactions, per tab; Documents) remember the column title clicked. Card lists (Insurance policies, Contracts, Debts, Assets, Savings Goals) get a Sort By menu at the card's top right: Manual (the default) or a column (insurer/provider/name, premium/cost/owed/value/target, notice deadline/paid off/target date), ascending or descending. In Manual order a row is dragged onto another to take its place. Sorts are saved with the household's settings (HouseholdSettings.listSorts), so they survive a restart. Not yet: Retirement's pension accounts (grouped by member and pillar) and Contracts & Dates ▸ dates and warranties (always by date).

### S-050 Write a note
As the user, I start a note, give it a project and pin it; it saves as I type.
Screens: 21-notes.png, 61-empty-notes.png
Depends: S-010
Acceptance:
- [self] Quitting mid-sentence loses nothing.
- [snap] `notes` (21) and `empty-notes` (61) match.
Status: done — Notes: list (search, All Projects / a project, pinned first then latest; title, time or date, first line, project chip) beside the open note (title, pin, project with suggestions, Edited time, text). Saved half a second after typing, when another note opens and when quitting; Delete with Undo, context menu Pin/Delete; File ▸ New ▸ Note and the toolbar's New Note put the cursor in the title. Done before S-046 so search can find notes. Snapshots: notes, notes-open, empty-notes.

## M5 System

### S-051 Lock the app with Touch ID
As the user, I turn on the lock; Keystone locks when the Mac locks or sleeps, or with ⌘L, and opens with Touch ID.
Screens: 27-settings-backup-lock.png
Acceptance:
- [manual] Locking the screen locks Keystone; Touch ID unlocks it; file pickers don't trigger it.
- [self] Drops are refused while locked.
Status: done — Settings ▸ Backup & Lock ▸ Lock Keystone (turning it on asks for Touch ID first, so nobody locks themselves out). When on, Keystone starts locked and asks at once; it locks when the Mac locks its screen or sleeps (com.apple.screenIsLocked, will sleep, screens did sleep) and with Window ▸ Lock Keystone (⌘L), never when another window or Keystone's own prompt takes focus. Locked: the window shows “Keystone Is Locked” with Unlock with Touch ID (or the Mac password), open sheets close, the search fields empty, Keystone's menus are disabled, drops are refused; the Settings window is covered too. Test and snapshot stores use an in-memory authenticator. Snapshots: locked, settings-backupLock.

### S-052 Back up every day and restore
As the user, I get a daily copy of my data in the documents folder (last 30 kept), can back up now, and restore one.
Screens: 27-settings-backup-lock.png
Depends: S-011
Acceptance:
- [unit] One backup a day, 30 kept; restore backs up the current data first.
- [snap] `settings-backup-lock` matches 27.
Status: done — Once a day (at launch and hourly after) Keystone copies its database with SQLite's backup API into <documents>/Backups as Keystone-yyyy-MM-dd-HHmm.store, one self-contained file, the newest 30 kept. Settings ▸ Backup & Lock shows the last backup, Back Up Now, Show in Finder and Restore… (a menu of backups, newest first). Restoring asks first, then restarts Keystone: the choice is written next to the store and put in place at the next launch before the database opens, after the current data is backed up beside it. Tried end to end on a /tmp store (notes deleted, restored, back). Snapshot: settings-backupLock.

### S-053 File phone scans from the inbox folder
As the user, I scan with my phone into `<documents>/Inbox` and Keystone offers each file for filing, reading scans with text recognition.
Screens: 26-settings-documents-ai.png
Depends: S-011
Acceptance:
- [unit] Files older than 5 s are offered; filed ones leave the inbox; inbox copies of filed scans go to `Deleted/`.
- [unit] Image-only PDFs and photos get text via Vision.
Status: done — Keystone looks in <documents>/Inbox every 5 seconds. A file that hasn't changed for 5 s (not hidden, not a download or iCloud placeholder) is offered: a bar above the Documents table (“1 scan in the inbox”, Show in Finder, File Scans…), a line under Needs Your Attention, and File ▸ File Inbox Scans… (⇧⌘O). Filing uses the usual form (one) or list (several); a filed scan leaves the inbox. A file whose bytes match a filed paper goes to Deleted/ with a notice. Settings ▸ Documents has Show Inbox. Scans and photos are read with Vision when filed (unit tests render a photo and an image-only PDF). Snapshots: documents, overview.

## M6 Polish

### S-054 Use Keystone in dark mode
As the user, I switch macOS to dark and every page and panel follows.
Screens: 50-overview-dark.png, 51-transactions-expenses-dark.png, 52-documents-dark.png, 53-household-dark.png, 54-form-entry-dark.png
Acceptance:
- [snap] Every snapshot page in dark matches the references' contrast; red/green amounts stay readable.
Status: blocked — Pages checked in dark on 6 Dec 2026: text contrast holds, red and green amounts read clearly, the Overview's tiles and cards, Household, Insurance, Taxes, Notes, the lock and Settings follow dark mode. Not checkable: the inspector forms, sidebar, toolbar and Settings tab bar, because the snapshots fall back to drawing views without Screen Recording permission (forms come out as a pink block). To unblock: give the app that runs tools/snap.sh (Claude, or your terminal) Screen Recording in System Settings ▸ Privacy & Security, then rerun the dark snapshots.

### S-055 Use Keystone in German
As the user, I pick German (Swiss) and every text, date and amount follows; nothing is cut off.
Screens: 55-overview-german.png, 22-settings-general.png
Acceptance:
- [unit] Every UI string has a German translation (test fails otherwise).
- [snap] `overview-german` matches 55; no truncated labels in the sidebar or tiles.
Status: done — Every text is in `Resources/Localizable.xcstrings` (1'354, German for all; 602 taken over from the earlier app's German.cs, the rest written new in Swiss spelling, «» quotes, du). `tools/strings.sh` brings the catalog up to date from the code; build.sh compiles it into the app. Settings ▸ General ▸ Language: Same as the Mac, English, Deutsch (Schweiz), with Restart Keystone; the choice sets the app's own locale too, so dates read 6. Dez. 2026. Counted texts carry German one/other forms (Foundation doesn't inflect German nouns). Built-in categories show translated and a typed German name (Lohn) is stored in English (Salary). The Settings window is 640 pt wide so all six tabs fit in German. TranslationTests fail on a text without German, a lost placeholder, a counted text without plurals, or ß. Snapshot: `tools/snap.sh -AppleLanguages "(de-CH)" -AppleLocale de_CH`. Data typed in English (seed entries, a medicine's unit) stays as typed.

### S-056 See helpful empty pages
As the user, on an empty page I read what goes there and how to add the first one.
Screens: 56-empty-overview.png, 57-empty-transactions.png, 58-empty-documents.png, 59-empty-insurance.png, 60-empty-agenda-tasks.png, 61-empty-notes.png, 62-empty-household.png
Acceptance:
- [snap] Each empty page matches its reference text and has one clear action.
Status: done (empty-store snapshots; Net Worth, Year and Insurance gained their first action)

### S-057 Set language, financial year and documents folder
As the user, I set the language, the month my financial year starts, and the documents folder in Settings.
Screens: 22-settings-general.png, 26-settings-documents-ai.png
Acceptance:
- [snap] `settings-general` (22) and `settings-documents-ai` (26) match; each tab's cards are its own (no swap).
- [unit] Changing the documents folder moves nothing silently and keeps working paths.
Status: done (DocumentsFolderChange counts filed papers the new folder lacks; Settings asks before such a switch; S-069 moves or copies the files)

### S-058 Drag things where they belong
As the user, I drag an entry onto Insurance/Taxes/Income/Expenses, a document onto a section or a person, and reorder policies, contracts, tasks, goals and debts.
Screens: 03-transactions-expenses.png, 14-documents.png
Depends: S-005, S-011
Acceptance:
- [unit] Each drop changes the right field (category, type, section, person + refile, sort order).
- [manual] Dragging a row and dropping it outside the window doesn't crash.
Status: done (entries and documents drop on the sidebar’s Insurance, Taxes and Documents; tabs and members by the Move To / Member / List Under menus, since the tab strip and person picker are system controls that take no drops; tasks reorder within a due day; Undo for each. Manual: drop outside the window)

## Later

### S-059 Try a what-if scenario
As the user, I change an entry's share or amount from a date and compare runway and cash with today.
Screens: 13-planning-scenarios.png
Acceptance:
- [unit] A share runs from its date on the entry's own day; stop ends it the day before; new amounts keep their direction; real entries untouched.
- [snap] `planning-whatIf` shows the changes, Now next to With the Changes, and a second cash line.
Status: done (Planning ▸ What If; changes kept in settings until Clear All, with Undo)

### S-060 Read papers with the local AI
As the user, with Ollama on, dropped bills, payslips, pension letters and policies fill in their forms and suggest entries.
Screens: 26-settings-documents-ai.png, 34-form-pension-statement.png
Acceptance:
- [unit] Answers are read into paper details, entries and pension figures; odd fields stay empty; names find one member.
- [selftest] With a canned model, a new paper's form fills in, one entry opens the entry form, several the list to tick.
- [snap] `settings-documents` has the Local AI section, off by default.
Status: done (filing one paper, Suggest Entries… on a document, Read the Figures on a pension statement; the bulk list doesn't ask the AI yet)

### S-061 File insurance papers automatically
As the user, a filed policy or premium letter updates the policy and its premium entry (with one Undo); "Check filed papers" does it for older ones.
Screens: 15-insurance.png
Depends: S-060
Acceptance:
- [unit] A premium starts with the next term (or today without one); policy kinds are read from the AI's words; an insurer's name is found in a sender without generic words matching.
- [selftest] Filing a policy adds it with its premium entry; a new premium letter ends the old entry the day before and adds the new one; Undo restores both; Check Filed Papers files older papers once.
- [snap] `insurance` has the Check Filed Papers button on the Policies card.
Status: done (File ▸ Check Filed Insurance Papers ⇧⌘K; without the AI only papers filed as a policy are read)

### S-062 Follow share and crypto prices
As the user, with live prices on, shares and crypto with a symbol are valued at today's price in CHF.
Screens: 08-assets.png
Acceptance:
- [unit] Yahoo and CoinGecko answers are read; foreign prices become francs; a failing source doesn't stop the other; no connection fails the round.
- [selftest] With a fake feed: units held today × price is today's value; a symbol without a price is named; no units keeps the hand value; no fetch while off or within 10 minutes.
- [snap] `debtsAndAssets-assets-live` shows Live Prices on, the note about a symbol, and "Price 13:27" on priced rows.
Status: done (off by default; fetched on start, every 30 minutes, when Assets opens, and by Update Now / File ▸ Update Prices Now ⌃⌘P)

### S-063 Move and fold Overview and Insurance cards
As the user, I move cards up and down and fold them; the layout is remembered.
Screens: 01-overview.png, 15-insurance.png
Acceptance:
- [unit] Saved orders arrange the cards, with new cards after the one they follow; moving skips cards not shown; layouts are kept per page.
- [selftest] Move Up, Fold, saving, Reset Card Layout and its Undo.
- [snap] `overview-folded` shows two folded cards and Cash moved above Coming Up; every card title has a chevron and a ⋯ menu.
Status: done (chevron folds; the ⋯ menu and the title's context menu move; View ▸ Reset Card Layout ⌃⌘0; the tiles at the top of Insurance stay put)

### S-064 See open tasks, bills and appointments in a widget
As the user, I add a small, medium or large widget to the desktop showing open tasks, bills to pay and the next appointments.
Screens: none (widget snapshot)
Acceptance:
- [unit] Days are said as Overdue, Today, Tomorrow or a date; appointments show their time and are never overdue; the summary reads back as written.
- [selftest] An open task counts (overdue when past), appointments of the next 14 days are listed, labels are complete, the lock hides titles, the summary is written next to the database.
- [snap] `widget-light`/`-dark` show the small, medium and large sizes.
Status: done (a WidgetKit extension built by build.sh into the app; add it with Edit Widgets on the desktop or in Notification Centre)

### S-065 Offer to save records from filed contracts and IDs
As the user, filing a contract, ID or purchase receipt offers to add it under Contracts & dates.
Screens: 17-contracts-dates.png
Depends: S-060
Acceptance:
- [unit] The AI's contract and date words map to Keystone's kinds.
- [selftest] A filed contract opens the contract form filled in (provider, kind, cost, term end, notice, customer number) and saves; an ID opens the date form with its expiry; a receipt opens the warranty form with item, store, price and receipt; without the AI, a paper filed as a contract opens the contract form.
Status: done (a contract or date the household already has opens for editing; bulk import doesn't ask the AI yet, so it offers nothing)

## M7 From telling to doing

UX (both stories): one new place, **Handle It** (⌘0, right under Overview), with the tabs **Cases** and **Money Found**.
A case is one matter with one letter, from draft to answer. Its sheet shows the fields on the left and the letter as it
prints on the right. Keystone never sends anything: the person prints, saves or copies the letter, posts it, then
chooses Mark as Sent. Money Found names things worth checking, never "you are losing"; each has one button and
Not a Problem. Words: GLOSSARY.md.

### S-066 Handle a matter from letter to answer
As the user, I start a case from a deadline, bill, warranty or the menu; Keystone writes the letter, keeps a copy, and reminds me to chase the answer.
Depends: S-011, S-013, S-017, S-020, S-022
Acceptance:
- [unit] Letters in German, French and English for cancelling, querying a bill, instalments, a warranty claim, money back and more time for the tax return; the follow-up day leaves time to write again before the deadline.
- [selftest] A cancellation is written with policy number and term end; Mark as Sent files a PDF and stops the deadline reminders; a due follow-up needs attention; the confirmation ends the policy and its premium entry; Undo reverts each.
- [snap] `handleIt` lists the cases; `form-case` shows the letter next to its fields.
Status: done (one letter per case plus a reminder letter; the company's address is typed once and remembered; S-068 reads the answer from the inbox)

### S-067 See money worth checking
As the user, I see price rises, double cover, double charges, unknown regular charges, missed deductions and repairs a warranty covered, each with what it's worth and a way to act.
Depends: S-066
Acceptance:
- [unit] One rule per finding, with the cases that must not be found (groceries that vary, two cars, monthly bills of the same amount).
- [selftest] Findings appear for made-up entries; acting opens a filled-in case or fixes the entry; Not a Problem hides one for good, with Undo.
- [snap] `handleIt-moneyFound` lists the findings with the yearly total.
Status: done (also on the Overview; double charges and unknown regular charges need an imported bank statement)

UX (S-068): Handle It gets a first tab, **Inbox**. Each scan is one row: the paper's small picture (opens it), what it is,
and what approving does, as ticks the person can take off. Two cards: **Ready**, with Approve All, and **Needs a Look**,
where the reason is said in words. Nothing is filed, paid, sent or settled before Approve. Approving is one Undo.

### S-068 Approve the day's mail
As the user, I scan my letters; Keystone reads each one, prepares the bill, policy, contract, date, task or case answer, and I approve them in one list.
Depends: S-053, S-060, S-061, S-065, S-066
Acceptance:
- [unit] An amount or date the AI gives that the paper's text doesn't show is flagged; a letter is matched to a case only by its sender or number; a refusal is never taken for a confirmation.
- [selftest] A bill, a letter with a task and a confirmation are read from the inbox; Approve All does the ready ones and leaves the doubtful one; the confirmation settles the case and ends its contract; one Undo brings everything, the scans too, back.
- [snap] `handleIt` shows papers ready and one that needs a look.
Status: done (without the AI only QR-bills and known companies are recognised; appointments in letters aren't read yet)

### S-069 Bring the files along to another documents folder
As the user, when I choose another documents folder, Keystone asks whether to move or copy my files there, or leave them.
Depends: S-011, S-052, S-053, S-057
UX: an alert in Settings with Move Files, Copy Files, Leave Files and Cancel; then a bar with Stop, and the result in words.
Acceptance:
- [unit] Only Keystone's files come along (filed papers, Inbox, Deleted, Backups); nothing is removed before every file is copied and compared; a taken name is kept and the paper gets a number; a failure takes the copies back.
- [selftest] Copy and Move switch the folder with every paper opening; a folder that can't be used changes nothing.
Status: done

### S-070 Debts and Assets on their own pages
As the user, I open Debts, Assets and Net Worth as separate places in the sidebar, instead of tabs of one page.
Depends: S-023, S-025, S-026
Acceptance:
- [selftest] Adding a debt opens Debts and adding an asset opens Assets; every place keeps its own Go shortcut.
- [snap] `debts`, `assets` and `netWorth` each show only their own things.
Status: done (Net Worth adds up everything, so it belongs to neither; it has its own page)

### S-071 Admins and members
As the admin, I give each household member a sign-in, so they see and change only their own things while I see everything.
Depends: S-034, S-037, S-051
UX: Settings ▸ People & Phones turns it on (Touch ID or the Mac's password) and sets each person's role and code. The window then
asks who is there; ⌘L signs out. A member's sidebar, menus, search, forms and cards hold only what is theirs.
Acceptance:
- [unit] Codes are kept as a salted slow hash; wrong codes wait longer and longer; shared things are never a member's.
- [selftest] With the same things of a member, of someone else and shared: places, tabs, search, links, forms, new items, attention, widget and settings give a member only their own; an admin gets everything back; signing out leaves nothing open or undoable.
- [snap] `access` shows the sign-in and every place open to a member; `settings-access` the roles.
Status: done (it hides things inside Keystone; the papers and the database stay files of the one macOS account)

### S-072 Pair a phone with the Mac
As a household member, I pair my phone with the Mac, so it has my things over our own Wi-Fi.
Depends: S-071
UX: Settings ▸ People & Phones ▸ Add a Phone shows a QR code for one person. The list shows each phone, whose it is and its last
sync; Remove makes the phone delete everything at its next sync. The format: `docs/PHONE-SYNC.md`.
Acceptance:
- [unit] A wrong key, a repeated or changed message and a stranger are refused; a real connection carries a large file.
- [selftest] A member's phone gets only their own things; changes are applied once; scans land in the Inbox; a removed phone gets nothing.
- [snap] `phones` shows the list, `phones-code` the code.
Status: done (phones sync only while Keystone is open on the Mac)

### S-073 Keystone on an iPhone
As a household member, I look things up and capture them on my iPhone, also away from home.
Depends: S-072
UX: four tabs: Today, Documents, Contracts (with insurance) and Emergency. "+" scans a letter or adds an expense or a task; a tap ticks
a task, or a bill after asking. Without the Mac everything shows as last synced, and what's added waits.
Acceptance:
- [simulator] With the Mac app on a /tmp store: pair, tick a bill, open a document; add an expense, a task and a letter while the Mac is
  off and see them arrive once; remove the phone and see it emptied.
- English and German, light and dark.
Status: done (in the simulator; the cameras, Face ID and a real Wi-Fi need a real iPhone)

### S-074 Keystone on an Android phone
As a household member with an Android phone, I have what S-073 gives an iPhone.
Depends: S-072
UX: as S-073, with Android's own controls: a bottom bar, a "+" button with a menu, the phone's fingerprint, face or screen lock.
Letters are photographed page by page (no automatic cropping) and the code is read inside the app, without Google's services.
Acceptance:
- [emulator] With the Mac app on a /tmp store: the same steps as S-073, also with the shrunk release build (`-PtestPairing`).
- The Kotlin link talks to the real Mac app (`CoreTest.itTalksToTheRealMac`).
- English and German, light and dark.
Status: done (in the emulator; a real camera, fingerprint and finding the Mac on a real Wi-Fi need a real phone)

### S-075 Sign in on a phone with the Mac's QR code
As a household member, I sign in on my phone by scanning a QR code on the Mac, without looking for it in Settings.
Depends: S-072, S-073, S-074
UX: Window ▸ Sign In on a Phone… (⇧⌘L), the QR button at the bottom of the sidebar, or Settings ▸ People & Phones. An admin first
says whose phone it is; a member signed in on the Mac gets the code for themselves at once. The phone opens on Sign In to Keystone
with one button, Scan QR Code; pasting the code is for a broken camera. Sign Out on the phone deletes its data.
Acceptance:
- [selftest] An admin is asked first; a member can't show anyone else's code; signing out on the Mac takes the code away.
- [snap] `phones-who`, `phones-code`, `phones-sidebar`.
- [emulator] The Android app signs in by reading the real code with its camera.
Status: done (the iPhone's camera needs a real iPhone)

### S-076 Manage appointments on a phone
As a household member, I see all my coming appointments on my phone, and add, change or delete them there.
Depends: S-043, S-073, S-074
UX: an Appointments tab, by month. A tap opens one, also from Today; "+" adds one; Delete asks first, as the phone has no Undo. Without
the Mac, changes wait. The reminder is the Mac's, and is called that. With an older Mac the tab only shows, and says to update it.
Acceptance:
- [unit] Changes show before the Mac has them; a whole day stays the same day abroad.
- [selftest] Added once; changed by the phone's own id; nobody else's can be touched; a deleted one leaves the calendar, without a notice on the Mac.
- [simulator, emulator] Add, change and delete, also with the Mac off; a phone paired with 2.3.0 goes on after the update.
- English and German, light and dark.
Status: done (phones don't remind by themselves; past appointments are only on the Mac)

### S-077 See what this year's tax comes to
As the user, I see about how much tax I pay for the year, from the income, deductions and assets already in Keystone.
Depends: S-031, S-032
UX: Taxes opens with Your Tax: the total, federal, canton, commune and church, and what is left after the instalments. What It's
Based On holds the commune (taken from the address on letters if there is one), one return or one each, and each adult's church.
Acceptance:
- [unit] Within 3% of the federal calculator (Valais 4%) or CHF 150 in every canton, for made-up people without low-income reliefs.
- [selftest] The commune comes from the address; without one the household's own rate is used; church and two returns change the tax.
- [snap] `taxes`, light and dark, English and German. No web request: the rates are bundled.
Status: done (not counted: commuting, meals, a home's rental value, most reliefs for low incomes; property counts at the value entered)

### S-078 Ways to pay less tax
As the user, I see which deductions I may be missing and about how much tax each one saves.
Depends: S-067, S-077
UX: a card under Your Tax. First what can still be done, the largest saving first: pillar 3a per earner, pension fund buy-ins (up to
10,000 at a time), expenses in the wrong category. Then fields for what no booking shows: way to work, meals, training, support,
custody fees. Last, things to think of without a figure. Paying in is only suggested until 31 December.
Acceptance:
- [unit] Way to work and meals count up to the caps of the federation and the canton.
- [selftest] The saving shown is the difference it makes to the tax; a field counts only in its year; clearing it brings the old tax back.
- [snap] `taxSavings`, light and dark, English and German.
Status: done (no figure for a home's upkeep; with one return each, deductions are split equally; Schwyz and Jura: the flat job
deduction is taken to hold the way to work and meals)

### S-079 Set money aside for big bills
As the user, I know what to put aside each month, so yearly and quarterly bills don't catch me out.
Depends: S-001, S-012, S-030
UX: the first card on Planning: the monthly amount, what has to be there today, the bills by date. Set Aside Monthly plans a transfer
into an account you choose; the card then compares that account with what is needed, and offers a new amount when the bills change.
Acceptance:
- [unit] With the needed amount there today, the monthly amount covers every bill on its day.
- [selftest] Monthly expenses, debts and bills under CHF 100 stay out; changing the amount leaves past months alone.
- [snap] `planning`, light and dark, English and German.
Status: done (the account's whole balance counts, also money saved there for something else)

### S-080 Claim medical bills back
As the user, I see which medical bills still have to go to the health insurer, and what came back.
Depends: S-012, S-017, S-039
UX: the card Medical Bills on Insurance. A bill from a doctor, hospital or pharmacy appears by itself; any other from its context menu
under Documents. Mark as Sent, then Enter Answer with what was paid back. Needs Your Attention after 30 days unsent or 45 days without
an answer. Members see their own.
Acceptance:
- [unit] Vets, premiums and the insurer's own bills stay out; claims run out after 5 years.
- [selftest] What was paid back lowers the year's medical costs on Taxes; None to Claim clears the list, with Undo.
- [snap] `claims`, light and dark, English and German.
Status: done (only filed bills, not bookings from a statement; the insurer's answer is entered by hand)

### S-081 See what we may be entitled to
As the user, I see benefits that fit my household and often have to be asked for.
Depends: S-034, S-067
UX: a card under Worth Checking on Money Found: premium reduction, child and training allowance, parental leave pay, missing AHV years,
forgotten pension money, care credits, supplementary benefits. Each opens its official page in the browser. Checked hides it until it
is worth checking again (a year; 4 years for AHV), Doesn't Apply for good.
Acceptance:
- [unit] Chosen by age; comes back on its day.
- [selftest] A birth brings up parental leave and the allowance with the child's name; Show All Again brings everything back.
- [snap] `entitlements`, light and dark, English and German.
Status: done (no figure for premium reduction, as each canton sets its own limits; no canton's own allowance amounts)

### S-082 Hide who a debt is with
As the user, I can show Keystone to someone without them seeing whom I owe money.
Depends: S-023
UX: the eye button on Debts, or View ▸ Hide Debt Names (⇧⌘H). Debts are then called Debt 1, Debt 2… by when they were added, on Debts,
Overview, Taxes, in search and in exports. Amounts stay. Names are hidden at first; showing them is kept until
switched back. A debt's own form still shows its name.
Acceptance:
- [unit] No payment has the name; amounts stay the same.
- [selftest] Hidden, the name and notes are in no list, search, tax line or export; a number stays when the list is moved.
- [snap] `debts` (hidden) and `debts-names`, light and dark, English and German.
Status: done

### S-083 See when we could stop working early
As the user, I see from when we could live on our savings, whether each month brings us closer, and what would change the date.
Depends: S-026, S-027, S-029, S-030
UX: a third tab on Retirement: Retire Early. Tiles for the date, what is needed and what is there; a chart of the way there; Try It with
spending, earnings and return, which changes no entry; a goal year with what is missing a month; what was put aside in each of the last
12 months. Pension fund and 3a money is locked until 60, so the date waits until the free savings last until then.
Acceptance:
- [unit] Needed = yearly spending over the share taken out, less AHV from 65; the free savings must last until 60; spending less counts twice.
- [selftest] 3a counts as put aside; a home covers its mortgage and the interest goes on; trying a change leaves the entries alone.
- [snap] `retireEarly`, light and dark, English and German.
Status: done (one average return for everything; AHV as the letters project it, not lowered for stopping early; no tax on taking money out)

### S-084 See when we are debt-free, and the best way there
As the user, I see how long my debts take, when I am debt-free, and which debt to put extra money on.
Depends: S-023, S-024, S-082
UX: a card on Debts, between the tiles and the debts: Payoff Plan. How long and until when, an extra amount a month and one paid now
(with what income and savings leave, if known), today's plan next to both orders, the one that costs the least always marked Suggested,
and the debts in the order extra money goes to them. Debts over 10 years, like a mortgage, can be left out.
Acceptance:
- [unit] As planned, date and interest match each debt's own plan; a paid-off debt passes its payment on; a way is suggested without extra money.
- [selftest] Extra money ends it sooner; a mortgage can be left out; nothing in the plan changes a debt.
- [snap] `payoff`, `payoff-start` and `debts`, light and dark, English and German.
Status: done (early repayment penalties aren't counted, only mentioned; a debt due all at once is taken as paid on its day)

### S-085 Know the cheapest deductible
As the user, I see which health insurance deductible costs each of us the least, and am reminded in time to change it.
Depends: S-017, S-018, S-045, S-080
UX: a card on Insurance after the policies: Cheapest Deductible. Per person the medical costs a year (from the filed bills, or typed in),
whether the deductible fits or what to change to, what it saves, and by when; all deductibles side by side when opened.
Needs Your Attention from 1 October to 30 November (December only for a higher one) until Mark as Checked; a notification on 1 October.
Acceptance:
- [unit] Discounts are 70% of the extra risk; the break-even is about CHF 2,010 for adults; a lower one by 30 November, a higher one by 31 December.
- [selftest] Costs come from cost sharing without dentists; an amount typed in wins; checked is quiet until next autumn.
- [snap] `deductible` and `insurance`, light and dark, English and German.
Status: done (premiums are worked out from today's with the largest discount allowed, not each insurer's own; insurers aren't compared, only linked)

### S-086 See where the money goes as a pie
As the user, I see at a glance on the Overview what most of my money is spent on.
Depends: S-033, S-063
UX: a card on the Overview after Money: Where the Money Goes. A pie with the total in the middle and, beside it, each category with its
color, amount and share; This Month, Last Month or Last 12 Months. Pointing at a slice or a row shows it in the middle; a click on
either lists everything paid in it, with dates and amounts. The same pie is over the list on Transactions ▸ Year, which also counts
what is planned.
Acceptance:
- [unit] More than 8 categories: 7 and the rest together; a category keeps its color; transfers, borrowed money and planned payments don't count.
- [selftest] The slices add up to all spending, and what a click lists to its slice; the same color in every period.
- [snap] `spending` (three periods and the Year tab) and `overview`, light and dark, English and German.
Status: done

### S-087 One shopping list for the whole household
As anyone in the household, I put on one list what we need, from milk to a new sofa or a baby stroller, and tick it when I bought it.
Depends: S-040, S-072, S-073, S-074
UX: a sidebar place Shopping (⌃⌘6). A row above the list like the Agenda's: type, Return, type the next one. Sections by group; the
name decides the group unless one is chosen. Name, group, price and note in a popover beside the item. Bought items move to the
bottom, can be put back, and go together with Remove All. On the phones a tab Shopping; Contracts moved in with Documents.
Acceptance:
- [unit] German and English names find their group; the same thing in other capitals or accents counts as one; phones show their own changes at once.
- [selftest] A member sees and changes everybody's items, on the Mac and from the phone; sent twice, an item is there once; Undo.
- [snap] `shopping` and `shopping-form`, light and dark, English and German; both phones.
Status: done

### S-088 All general deductions of the tax return
As the user, I find every general deduction ("Allgemeine Abzüge") of the Swiss tax return on Taxes, so none is forgotten.
Depends: S-077, S-078
UX: more fields in Ways to Pay Less Tax, in the order of the tax return: AHV and pension fund paid yourself, political parties,
property costs above its income, alimony, support for someone in need, disability and care. Pillar 3a, buy-ins, childcare,
medical costs and donations keep coming from the bookings; the card says so.
Acceptance:
- [unit] Party contributions, training and support for someone in need count by the federation's and by the canton's limit; donations from CHF 100 to 20%.
- [selftest] Each one lowers the tax; care isn't counted again as medical costs; an amount entered under Alimony and Support counts as alimony.
- [snap] `taxSavings`, light and dark, English and German.
Status: done (one person in need; training is one amount for the household; Nidwalden's limit for parties and Geneva's for support are simplified)

## Dropped

- 25-settings-reminders-calendar.png: the member list in Settings repeats the Household page; members are added only there (S-034).
- 24/25 card swap between the Household and Reminders & calendar tabs: a bug of the old app, not carried over (S-045, S-057).
- Moving data from the "Runway" names (runway.db, RunwayApp folders, /Applications/Runway.app): replaced by the one-time import S-008.
- Ctrl+N as a second New shortcut: Windows habit; ⌘N only.
- Windows icon (keystone.ico) and Avalonia workarounds (date picker text, drag pasteboard marker).
- Releases as unsigned DMGs for others: decided later, when the app ships; version one is for the owner's Mac.
