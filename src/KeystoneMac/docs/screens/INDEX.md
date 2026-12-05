# Keystone screen index (reference for the native rebuild)

Captured 4 Dec 2026 from the current .NET/Avalonia Keystone (debug build, headless renderer, 1440×900)
over a new database with made-up data: the fictional Meier family in Basel (Lukas, Anna, Sofia). No real
data. Pages that scroll show only their first 900 px; the cards below the fold are listed from the source
(`src/Keystone/Views/Pages/*.axaml`). PNGs are git-ignored; this index is the record.

Shared shell on every screen: left sidebar (logo and "Household finances"; person picker "Everyone";
search field "Search everything (⌘F)"; places grouped Money / Paperwork / Home; Settings; green "+ New"
button at the bottom). Page header: big title, one-line subtitle, primary actions top right, segmented
tabs under the title when a place has several pages. Content sits in white rounded cards on a light grey
background. Forms open as a right-hand side panel over a dimmed page (Save/Add + Cancel pinned at the
bottom, × top right, Escape closes).

## 01-overview.png

Page: Overview. Reached from: sidebar > Overview (start page).
Layout: greeting ("Good evening") + date line; movable, foldable cards (↑ ↓ fold buttons on each):
"This week" (seven day tiles, today highlighted, coloured dots per item: task, bill, appointment,
deadline); "Needs your attention" (rows with an icon, red text when overdue, a detail line and "Open",
filter button for hiding kinds); "Money" (four tiles: Cash today with per-account balances and overdraft,
Money lasts (runway, status word, months without income), this month in/out with what's still expected,
Saving this year); below the fold "Coming up" (3 weeks) and the cash chart.
Actions: open any attention item, move/fold cards, hide attention kinds.

## 02-transactions-income.png

Page: Transactions > Entries > Income. Reached from: sidebar > Transactions.
Layout: tabs Entries | Year; sub-tabs Income / Expenses / Recurring / Transfers; headline total right
("CHF 11'300 a month coming in" + explanation); filter row (search, person, account, category, schedule,
clear ×); sortable table: description with category · schedule · account line, person chip, date, amount
("/ mo" when repeating), row actions edit, change one time, delete; footer with count and totals.
Actions: Export, Import bank statement, New income.

## 03-transactions-expenses.png

Page: Transactions > Expenses (one-time only). Headline "CHF 1'730 one-time in 2026"; footer note that
insurance premiums and tax payments live on their own pages, with Insurance / Taxes buttons.
Actions: New expense, export, import, edit, delete.

## 04-transactions-transfers.png

Page: Transactions > Transfers (only with several accounts). Headline "CHF 800 a month moved between
accounts"; rows show "Household account → Savings".

## 05-transactions-recurring.png

Page: Transactions > Recurring (monthly/quarterly/yearly expenses). Headline "CHF 3'660 a month going
out" with the yearly figure. Action: New recurring expense.

## 06-transactions-year.png

Page: Transactions > Year. Year stepper (‹ 2026 ›), "This year", Export.
Layout: three tiles (Income, Expenses incl. planned, Net for the year); "Month by month" bar chart
(income, expenses, planned); "Where the money goes" list of categories with bar, amount and percent.
Export offers CSV of every booking or a one-page PDF summary.

## 07-debts.png

Page: Debts & assets > Debts. Tiles: Still owed, Payments next month, Debt-free by, Interest still to pay.
"Sort by" row; debt card: name, terms line, progress bar, paid-off date and payments left, interest left,
buttons Extra payment / Borrowed more, edit, delete. Action: Add debt.

## 08-assets.png

Page: Debts & assets > Assets. Tiles: Assets today (change in 12 months), Net worth. "Live prices" card
with a switch (explains which services are asked and that only symbols are sent). "Your assets" table:
name and kind · institution, person, value with change since last value and date, edit, delete. Guide
note at the bottom. Action: Add asset.

## 09-net-worth.png

Page: Debts & assets > Net worth. Area chart of net worth over 24 months with the change in 12 months;
"Made up of" card: cash in accounts, retirement savings, investments and other assets, debts.

## 10-retirement.png

Page: Retirement > Accounts. Tiles: Retirement savings, Expected pension at 65, Pension fund buy-in
possible. "Accounts" list (person filter, sort row): name, pillar chip, person chip, projections line,
balance and "as of" date, add statement (+), edit, delete. Right column: "Pillar 3a in <year>" per person
(paid vs limit, progress, Add payment) and "How it works in Switzerland" (bulleted guide).
Action: Add statement.

## 11-retirement-plan.png

Page: Retirement > Plan for 65. Tiles: Needed in retirement (percent of today's living costs, stepper),
Expected income, Gap (red, with bar). "Year of birth" fields per member. Per person: retirement year,
pensions and savings at 65, "Taking out pillar 3a" plan. Guide note.

## 12-planning.png

Page: Planning > Savings goals. Emergency-fund line ("3 months of living costs is CHF …") with
"Add emergency fund"; Add goal; sort row; goal row: name, tracked by hand or by account, progress bar,
amount of target, monthly amount needed until date, edit, delete.

## 13-planning-scenarios.png

Page: Planning > What if. Left "Try a change" form (what changes: e.g. change an entry to a share, entry,
new share %, from date, Add change). Right: comparison table Now vs With the changes (runway, every day,
saving this year, cash in a year) and "Cash over time" chart with a second (orange) line.

## 14-documents.png

Page: Documents. Filter row: search (title, sender, notes), person, type, status, topic. Table: title,
type · sender, "File not found" warning, person chip, date, To pay (amount, due or paid date), actions open
file, mark paid (bills), edit, delete. Footer: where files are kept. Actions: Open folder, Add documents.
Drop files anywhere to file them.

## 15-insurance.png

Page: Insurance. Actions: Check filed papers, Add insurance. Tiles: Premiums per year, Next notice
deadline. Movable cards: "Health costs" (year stepper, per person premiums, cost sharing, total, guide
note); "Policies" (person filter; insurer and kind, person, premium and yearly, renews/cancel by, edit,
delete); "Your cover" (common Swiss insurances, required/recommended chips, what you have or "missing
for …", + add, × doesn't apply). Below the fold: Bills to pay, premiums, insurance papers.

## 16-taxes.png

Page: Taxes. Year stepper and "Copy summary". Note when the year isn't over. Person filter. Cards:
Income (per source), Deductions to claim (each with its rule), Assets and debts on 31 December. Right
column: Tax estimate (last year's total tax or a hand rate, guide note) and "Papers to collect"
checklist (found / not found in Documents). Below the fold: tax bills and tax papers.

## 17-contracts-dates.png

Page: Contracts & dates > Contracts (tabs Contracts | Important dates | Warranties). Tile: Contracts per
year. "Notice deadlines, contracts and insurance" list for 12 months (date, provider, kind chip). Sort
row; contract rows: provider and kind, person, cost per month and year, renews after / cancel by
(red when close), edit, delete. Action: Add contract. The other two tabs list dates (with lead time,
repeat) and warranties (until when, receipt).

## 18-household.png

Page: Household. Member tabs (one per person). Profile card (name, age, birth date, edit); "Health and
emergency" (allergies etc., Copy summary); "Medicines" (dose and time, reason, enough until, refill,
edit, delete, Add medicine); "Work" (Add job, empty explanation); "Sick days" (Ill today, Accident, Add
earlier sick days). Guide note. Action: Add household member.

## 19-agenda-tasks.png

Page: Agenda > Tasks. Quick-add row (title, due date, person, Add task; Enter adds). Filters: search,
person, To do/Done. Sort row; rows: checkbox, title, person chip, due text (red overdue, repeat note),
edit, delete. Count "3 to do".

## 20-agenda-appointments.png

Page: Agenda > Appointments. Tiles: Next appointment, Calendar (sync status, Set up). Filters: search,
person, Upcoming/Past. Rows: day badge, title, weekday and time, place, person chip, edit, delete.
Action: New appointment.

## 21-notes.png

Page: Notes. Left list: search, project filter, note cards (title, preview, project tag, time, pin).
Right: editor, or "Pick a note on the left, or start a new one" with New note. Saved as you type.
Action: New note.

## 22-settings-general.png

Page: Settings > General. Language picker; Financial year start month; "Your data" (where the database is).

## 23-settings-accounts.png

Page: Settings > Accounts. Bank accounts list (icon, name, kind, balance, overdraft limit, "match my bank
balance" ✓, edit, delete), Add account.

## 24-settings-household.png

Page: Settings, tab "Household" highlighted, but it shows **Reminders** (switch, time of day, the coming
reminders list) and **Calendar sync** (switch). Bug in the current app: these cards belong to "Reminders
& calendar" (`SettingsPage.axaml` cards bound to `IsSettingsHouseholdTab`). Rebuild them on the right tab.

## 25-settings-reminders-calendar.png

Page: Settings, tab "Reminders & calendar" highlighted, but it shows the **Household** card (members with
initial, delete, name box + Add person, link to the Household page). Same swap as 24.

## 26-settings-documents-ai.png

Page: Settings > Documents & AI. Documents folder (path, Change…), Inbox line (Open inbox); Local AI switch
with explanation (Ollama, nothing leaves the Mac).

## 27-settings-backup-lock.png

Page: Settings > Backup & lock. App lock switch (Touch ID or password); Backup (where, last backup, Back up
now, Open folder, Restore…).

## 28-form-entry.png

Panel: Add entry. Reached from: New income/expense/transfer, + New. Segments Expense / Income /
Transfer; Account; Description; Amount; Person; Category (pick or type); How often (Once / Monthly /
Quarterly / Yearly); Starts on, Ends on (optional) — Date when Once; note that the panel stays open after
adding. Add / Cancel.

## 29-form-import-statement.png

Panel: Import document / bank statement, opened with no file: empty body, Cancel. With a file it lists the
found entries to tick and add.

## 30-form-account.png

Panel: Add account. Name, Type, IBAN (optional, for recognising statements), Balance today, Overdraft limit.

## 31-form-debt.png

Panel: Add debt. Name, Amount still owed today, How it's repaid (Monthly / All at once / Interest only),
Interest rate per year, Monthly payment, First payment on.

## 32-form-asset.png

Panel: Add asset. Name, Type, Person, Bank/broker/exchange, What it is worth (value, date, note), Sold on,
Notes. (Units and symbol appear for shares and crypto.)

## 33-form-pension-account.png

Panel: Edit/Add pension account. Name, Type (pillar), Person, Notes, Statements list with Add statement.

## 34-form-pension-statement.png

Panel: Add statement. Attach letter (AI reads it), Account, Figures as of, Retirement savings today, Paid in
that year, Projections at 65 (savings, pension per year), Possible buy-in.

## 35-form-goal.png

Panel: Add savings goal. Name, Amount, By (optional), Kept in (account or by hand).

## 36-form-document.png

Panel: Add document. Type, Person, Title, From, Document date, Amount to pay, Due on, Already paid, Pay in
instalments, Add to expenses on the due date, Notes. Save to documents.

## 37-form-bulk-import.png

Panel: Import N documents (bulk), empty: Add files, Save 0 documents (disabled), Cancel.

## 38-form-insurance.png

Panel: Add insurance. Insurer, Person, Type, Premium, Paid (how often), Deductible, Current term ends on,
Notice period, Renews every year, computed "Cancel by …", More details (expander), Add the premium to
expenses.

## 39-form-contract.png

Panel: Add contract. Provider, Person, Type, Cost, Paid, Minimum term ends on, Notice period, Renews,
explanation, More details, Add the cost to expenses.

## 40-form-important-date.png

Panel: Add date. Type, Person, What, Date (expires or due), Repeats, Remind me this many days before, Notes.

## 41-form-warranty.png

Panel: Add warranty. What you bought, Shop, Person, Bought on, Price, Months (computed "Warranty until"),
Receipt (pick a document), Notes.

## 42-form-member.png

Panel: Add household member. Name, Date of birth, Phone, Email, expanders "Health and emergency" and
"More details".

## 43-form-medicine.png

Panel: Add medicine. Medicine, Strength, Person, For; How it's taken (each time, unit, Morning / Noon /
Evening / Night, Only when needed); expander "Supply, prescription and dates".

## 44-form-employment.png

Panel: Add job. Employer, Person, Role, Workload %, Manager (name, phone, email), When ill (tell them by,
before time, doctor's certificate from day N), More details.

## 45-form-sick-leave.png

Panel: Add sick days. First day off, Last day off (empty while still off), It was an accident, Reason, Work
was told, Doctor's certificate handed in, Notes.

## 46-form-task.png

Panel: Edit task. What needs to be done, Due on (No date), Who does it, Notes, Repeats, Done.

## 47-form-appointment.png

Panel: New appointment. What, Date, Person, All day, From / Until (hours, minutes), Where, Remind me, Notes.

## 48-search.png

Global search ("insurance"): dropdown under the sidebar search field with results from every area, each
with a title, detail line and kind chip (Entry, Policy, Insurance…). Enter opens the first, Escape clears.

## 49-person-view.png

Person view: sidebar picker set to "Anna Meier"; every list narrows to that person (shared items hidden)
and a bar under the title offers "Show everyone".

## 50-overview-dark.png, 51-transactions-expenses-dark.png, 52-documents-dark.png, 53-household-dark.png, 54-form-entry-dark.png

Dark mode of Overview, Expenses, Documents, Household and the entry panel: near-black background, dark
grey cards, same green accent, red/green amounts kept.

## 55-overview-german.png

Overview in German (Swiss): longer labels ("Braucht deine Aufmerksamkeit", "Schulden & Vermögen");
sidebar and tiles still fit.

## 56-empty-overview.png

Overview with no data: "A quiet week: nothing planned", "All clear: nothing needs your attention right
now", Money "Out of cash / Critical" with "Match my bank balance →", "Coming up: nothing in the next 3
weeks".

## 57-empty-transactions.png

Expenses with no data: explanation of what goes here; Export disabled; Transfers tab hidden (one account).

## 58-empty-documents.png

"No documents yet. Drop a bill, letter or notice here, or click Add document."

## 59-empty-insurance.png

Premiums CHF 0, next deadline "–" with a hint; Health costs empty; "No policies yet…"; Your cover lists
every common insurance as "Not added yet" with + and ×.

## 60-empty-agenda-tasks.png

"No tasks yet. Type one above and press Enter."

## 61-empty-notes.png

"No notes yet. Click New note to write down an idea." and the empty editor.

## 62-empty-household.png

"Who lives with you?" explanation and Add household member.

---

## Navigation map

| Sidebar | Leads to (tabs) |
| --- | --- |
| Person picker | Everyone / one member: narrows every page (49) |
| Search everything ⌘F | Results dropdown across all areas (48) |
| Overview | 01 |
| Money › Transactions | Entries (Income 02, Expenses 03, Recurring 05, Transfers 04) · Year 06 |
| Money › Debts & assets | Debts 07 · Assets 08 · Net worth 09 |
| Money › Retirement | Accounts 10 · Plan for 65 11 |
| Money › Planning | Savings goals 12 · What if 13 |
| Paperwork › Documents | 14 |
| Paperwork › Insurance | 15 |
| Paperwork › Taxes | 16 |
| Paperwork › Contracts & dates | Contracts 17 · Important dates · Warranties |
| Home › Household | one tab per member 18 |
| Home › Agenda | Tasks 19 · Appointments 20 |
| Home › Notes | 21 |
| Settings | General 22 · Accounts 23 · Household 24* · Reminders & calendar 25* · Documents & AI 26 · Backup & lock 27 (*content swapped, see 24) |
| + New (⌘N) | Menu of everything that can be added, current place first → opens the form (28–47) |

Overview "Open" buttons jump to the item's page; Transactions' Insurance/Taxes buttons jump to those pages;
a place reopens the tab used last.

## Command map

| Command | Where | Shortcut |
| --- | --- | --- |
| About Keystone | App menu (the only custom menu item; the rest is macOS's default app menu) | — |
| Search everything | Sidebar field | ⌘F; Enter opens first result; Escape clears |
| New… menu | Sidebar "+ New" | ⌘N (also Ctrl+N) |
| Lock now | — | ⌘L |
| Close panel | Any side panel | Escape |
| Add task | Agenda quick-add | Enter |
| Add person | Settings › Household box | Enter |
| Export (CSV), Import bank statement, New income/expense/transfer/recurring | Transactions header | — |
| Year: ‹ › This year, Export CSV / PDF | Year tab | — |
| Add debt, Extra payment, Borrowed more | Debts | — |
| Add asset, Live prices switch, Update now | Assets | — |
| Add statement, Add payment (3a) | Retirement | — |
| Add goal, Add emergency fund, monthly transfer; Add change (what if) | Planning | — |
| Open folder, Add documents, mark paid, open file; drop files | Documents | — |
| Check filed papers, Add insurance, + / × on cover | Insurance | — |
| Copy summary, year ‹ › | Taxes | — |
| Add contract / date / warranty | Contracts & dates | — |
| Add household member, Copy health summary, Add medicine, refill, Add job, Ill today, Accident, Back at work | Household | — |
| New appointment, Set up calendar | Appointments | — |
| New note, pin | Notes | — |
| Move ↑ ↓ / fold card; filter attention kinds | Overview, Insurance cards | — |
| Sort by column title / "Sort by" row | Every list | — |
| Drag: entries → Insurance/Taxes/Income/Expenses; documents → sections or a person; reorder policies, contracts, tasks, goals, debts | Everywhere | — |
| Undo after delete (12 s notice) | Everywhere | — |

No context menus exist (none in the views).

## Data model guess

(Confirmed against `src/Keystone/Models`.)

- **Person**: name, birth date/year, phone, email, AHV number, blood type, allergies, conditions, doctor,
  emergency contact, notes.
- **BankAccount**: name, kind (current, savings, credit card, cash), IBAN, opening balance, overdraft limit.
- **Transaction**: date, description, category, amount, type (income, expense, transfer), recurrence (once,
  monthly, quarterly, yearly), end date, person, account, to-account, bank reference. **EntryChange**: one
  time of a repeating entry with its own amount or skipped.
- **HouseholdDocument**: title, kind (bill, invoice, letter, notice, contract, policy, statement, payslip,
  other), sender, person, date, amount, due, paid on, notes, file path, hash, IBAN, reference, section,
  linked entry. **BillInstalment**: due, amount, paid on, entry. **DocumentText**: searchable text.
- **InsurancePolicy**: insurer, kind (14 kinds), person, policy number, premium and how often, term end,
  renews, notice months, deductible, document.
- **Contract**: provider, kind, person, customer number, cost and how often, term end, renews, notice months,
  document. **ImportantDate**: title, kind, person, date, repeat months, remind days before.
  **Warranty**: item, store, person, bought on, price, months, receipt.
- **SavingsGoal**: name, target, by date, account or saved by hand.
- **Debt**: name, balance, start, interest rate, monthly payment, first payment, interest-only.
  **DebtPayment**: date, amount (negative = borrowed more).
- **Asset**: name, kind, institution, person, sold on, symbol, last price (+ currency, CHF, time).
  **AssetValue**: date, value, note. **AssetUnits**: date, units, note.
- **PensionAccount**: name, pillar (AHV, pension fund, vested benefits, 3a, 3b), person.
  **PensionStatement**: date, balance, paid in, projected capital, projected pension, buy-in, document.
- **TaskItem**: title, notes, due, person, completed on, repeat. **Appointment**: title, place, notes,
  start, end, all day, person, reminder, calendar link. **Note**: title, body, project, pinned.
- **Medicine**, **Employment**, **SickLeave** (fields as in the forms 43–45).
- **AppSettings**: language, financial year start, documents folder, reminders, lock, AI, live prices,
  calendar sync, list sorts, page layout, hidden attention/cover kinds, scenarios, tax assessments/rate.
