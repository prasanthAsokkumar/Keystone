<p align="center">
  <img src="docs/logo.png" alt="Keystone logo" width="128">
</p>

<h1 align="center">Keystone</h1>

<p align="center">
  A Mac app that keeps a Swiss household in order: money, paperwork, deadlines, health and retirement.
</p>

---

Keystone does part of the work itself: it reads your mail, writes letters and looks for money worth checking.

Everything stays on your Mac, and on the phones you pair with it: no account, no cloud service, no tracking. The local AI is optional and runs through
[Ollama](https://ollama.com). Live prices are optional too, and off until you turn them on; they ask Yahoo Finance and
CoinGecko for the symbols you track, never for what you hold.

Keystone is written in SwiftUI, in English and German (Swiss spelling), and is free and open source under the
[MIT License](LICENSE). To get it, see [Install](#install).

## Screenshots

The screenshots show page contents only, with a made-up family and sample data.

![Overview: this week and what needs your attention](docs/screenshots/overview.png)

| | |
| --- | --- |
| ![Inbox](docs/screenshots/inbox.png) | ![Money Found](docs/screenshots/money-found.png) |
| **Inbox:** each scan read and prepared, ready to approve | **Money Found:** things worth checking, and what they're worth |
| ![A case with its letter](docs/screenshots/case.png) | ![Insurance](docs/screenshots/insurance.png) |
| **Cases:** the letter, the follow-up day and the answer | **Insurance:** premiums and the last day to cancel |
| ![Documents](docs/screenshots/documents.png) | ![What If](docs/screenshots/what-if.png) |
| **Documents:** bills and papers with due dates | **What If:** try a change without touching your entries |
| ![Net worth](docs/screenshots/net-worth.png) | |
| **Net worth** over two years | |

## Features

### Handle It

**Inbox: the day's mail, prepared**
- Scan letters into the inbox folder, or drop files on the tab. Keystone reads each one and prepares what to do with it:
  a bill to pay, an insurance policy with its premium, a contract, an important date, a warranty, a task, or the answer
  to an open case
- Papers are listed as **Ready** or **Needs a Look**, with the reason in words: an amount or date that isn't in the
  paper's text, a likely duplicate, an unclear answer
- Every step has a tick to take it off. Approve one paper or all the ready ones; one Undo takes everything back
- Adverts go to the Deleted folder with one click
- Without the local AI, Keystone recognises QR-bills and companies it already knows

**Cases: from letter to answer**
- Letters in German, French or English: cancel a policy or a contract, query a bill, ask for instalments, claim a
  warranty, ask for money back, or ask for more time for the tax return
- Started from a deadline, a bill, a warranty or the menu, with numbers, names and dates filled in
- You print, sign and send; Keystone keeps a copy, reminds you to chase the answer and writes the reminder letter
- A confirmed cancellation ends the contract and its payment; agreed instalments split the bill

**Money Found: things worth checking**
- Prices that went up, insurances that cover the same thing twice, double charges, regular charges you may have
  forgotten, costs that go on after their contract ended, missed tax deductions, and repairs a warranty covered
- Each shows what it is worth and a way to act, or Not a Problem to hide it for good
- **Money you may be entitled to:** premium reduction, child allowances, missing AHV years, forgotten pension money and
  more, chosen by the ages in your household, each with its official page

Keystone never sends letters or mail and never pays anything. Nothing from the inbox is filed before you approve it.

### Overview
- This Week: seven days with appointments, tasks, bills, payments, deadlines and medicines running out
- Needs Your Attention: overdue bills, tasks due, notice deadlines, expiring documents and warranties, medicines, cases
  to chase and scans waiting; choose which kinds show
- Cash today, how long the money lasts, this month in and out, and savings this financial year
- Coming Up for three weeks, and a chart of cash so far and where it is heading
- Cards can be moved and folded, here and on Insurance

### Money
- **Accounts:** several bank accounts, cards and cash, with transfers, an overdraft or credit limit, and a way to match
  your bank's balance
- **Transactions:** one-time, monthly, quarterly and yearly entries per member or shared, on tabs for income, expenses,
  recurring costs and transfers; change or skip a single time of a repeating entry
- **Bank statements:** camt.052/053/054, CSV and Revolut PDFs, with categories suggested, transfers between your
  accounts recognised and bookings you already have left out
- **Year:** month by month for a financial year with any start month; export as CSV or a one-page PDF
- **Where the money goes:** a pie chart on the Overview for this month, last month or the last 12 months, with the amount per
  category; click a slice or a category to see everything that was paid
- **Debts:** monthly, at once or interest only, with extra payments, borrowing more and the day each is paid off;
  names are hidden until you show them, so nobody looking on sees who a debt is with
- **Payoff plan:** how long your debts take and when you are debt-free, what an extra amount each month or once changes,
  and which debt to put it on: the way that costs the least is always suggested, next to the others
- **Assets:** shares, crypto, property, vehicles, valuables and money lent, with their values over time, shares that
  vest later, and optional live prices
- **Net worth** over two years
- **Retirement:** AHV, pension fund, vested benefits and pillars 3a and 3b with their yearly statements; pillar 3a
  against the year's limit, with what is left of the month suggested; a plan for 65 with the gap and 3a withdrawals
- **Retire early:** from when you could live on your savings, with pension money locked until 60 and AHV from 65; a goal year,
  what you put aside each month, and what spending less or earning more would change
- **Planning:** what to set aside each month for the bills that don't come monthly, savings goals, an emergency fund, and what-if scenarios that leave your real entries alone

### Paperwork
- **Documents:** filed as `Person/Year/Type/yyyy-MM-dd Title` in a folder you choose; add one or many at once;
  duplicates are noticed; search inside PDFs, scans and photos; a guide to how long to keep each paper;
  when you choose another folder, Keystone moves or copies the files there
- **Bills:** Swiss QR-bills read exactly, due dates, paid status, instalments, and bills added to your expenses
- **Insurance:** policies with premium and last day to cancel, health costs per year against the maximum, and the
  insurances common in Switzerland that you have or miss; medical bills to send to the health insurer, and what came back; filed policies and premium letters are recorded by themselves,
  papers filed earlier too
- **Cheapest deductible:** for each person, which health insurance deductible costs the least with your medical costs, what a
  change saves and by when the insurer must know, with a reminder every autumn when the new premiums are out
- **Contracts & Dates:** contracts with notice deadlines, all deadlines of the next 12 months, passports, car inspection
  and other dates, and warranties with their receipt; offered filled in when you file such a paper
- **Taxes:** a year's income, deductions and assets, the certificates to collect, the tax bills and papers, a summary to
  copy, and about how much tax the year costs: federal, canton, commune and church, with the rates of all 2,110 communes
  built in, so nothing goes online; and ways to pay less, such as pillar 3a, buy-ins or the way to work, with what each saves;
  all general deductions of the Swiss tax return can be entered, each with the limits of the federation and your canton

### Home
- **Household:** a profile per member with health basics to copy for a doctor or babysitter
- **Medicines:** doses, courses, stock and the day they run out
- **Work:** each job with the manager's and HR's contacts, how and by when to report being ill, from which day a doctor's
  certificate is needed, and the legal minimum of sick pay
- **Agenda:** tasks, also repeating, and appointments kept in step with a calendar in the Calendar app
- **Shopping:** one list for the whole household, from milk to a new sofa or a baby stroller, sorted into groups by itself, with a
  price, a note and who added it; everybody adds and ticks, on the Mac and on their phone
- **Notes:** by project, pinned, saved as you type

### On your phone (iPhone or Android)
- **Today:** bills, tasks, appointments and deadlines; tick off tasks, and bills you have paid
- **Documents** to search and open, **contracts and insurance** with their numbers, and **emergency details** with a call button
- **Appointments:** all that are coming up, by month; add, change or delete them, also while the Mac is off
- **Shopping:** the household’s list, the same for everybody; add, change and tick items in the shop, they reach the Mac at the next sync
- Scan a letter into the Mac's inbox, add an expense or a task
- Syncs straight with the Mac over your own Wi-Fi, encrypted, while Keystone is open there. Away from home it shows the last
  state and keeps what you add until you're back
- Sign in by scanning the QR code the Mac shows (Window ▸ Sign In on a Phone, ⇧⌘L): no password, no account
- A phone belongs to one person: an admin's gets everything, a member's only the things with their name, and the shopping list, which is everybody's
- Locked with Face ID, fingerprint or the passcode; a phone removed on the Mac deletes its data at the next sync

### Local AI (optional, off by default)
- Reads scans in the inbox and fills in the form when you file a paper
- Suggests income and expenses from a document
- Reads the figures of a pension statement

### Everywhere
- Search everything (⌘F), and add anything from File ▸ New
- One person's things only, on the pages with lists
- Reminders as macOS notifications
- A desktop widget in three sizes with open tasks, bills and appointments
- Sort lists, move cards in your own order, and drag entries and papers where they belong
- Undo, a shortcut for the main actions, light and dark mode, and a choice of accent colors
- English and German (Swiss spelling)
- App lock with Touch ID or the Mac password; it locks when the Mac does
- Sign-ins for the household: admins see everything, members see and change only the things with their name. Each person
  has a code; the Mac's owner opens it with Touch ID. It hides things inside Keystone: the papers and the database stay
  readable to anyone using the same macOS account
- A backup a day, the last 30 kept, with restore
- Import from the earlier Keystone, which only reads its data

> The Swiss rules built in (notice deadlines, pension limits, sick pay, how long to keep papers) are a guide, not legal,
> tax or financial advice.

### Not there yet
- Appointments aren't read from letters
- The phone apps have to be installed from source, and are tested in simulators, not yet on real phones
- Adding many documents at once doesn't ask the AI; the inbox does

## Useful shortcuts

| Shortcut | What it does |
| --- | --- |
| ⌘N / ⇧⌘N | New entry / the current page's main thing |
| ⌘F | Search everything |
| ⌘0 | Handle It |
| ⌘O / ⇧⌘O / ⌥⌘O | Add documents / review the inbox / approve all ready papers |
| ⇧⌘I | Import a bank statement |
| ⌘E / ⌘K | Edit the selected item / mark a bill paid |
| ⌘L | Lock Keystone, or sign out |

## Install

Keystone needs macOS 26 or later, on a Mac with Apple silicon or Intel.

**From a disk image**
1. Download `Keystone-<version>.dmg` from the
   [latest release](https://github.com/prasanthAsokkumar/Keystone/releases/latest), open it and drag **Keystone** onto **Applications**.
2. Open Keystone. The first time, macOS says it can't check the app, because Keystone isn't notarized by Apple (that needs
   a paid developer account). Click **Done**.
3. Open **System Settings ▸ Privacy & Security**, scroll down, click **Open Anyway** next to Keystone, and confirm.

To update, drag the new version over the old one. Your data is kept, as it lives outside the app.

**From source,** with Xcode, in the repository's folder:

```bash
cd src/KeystoneMac && ./build.sh --open
```

This installs `~/Applications/Keystone.app` and opens it. To make a disk image for other people, which lands in
`artifacts/`:

```bash
cd src/KeystoneMac && ./build.sh --dmg
```

**On an iPhone** (iOS 18 or later), from source: add your Apple ID in **Xcode ▸ Settings ▸ Accounts**, connect the iPhone with
Developer Mode on, and run:

```bash
src/KeystonePhone/build.sh --phone
```

Then choose **Window ▸ Sign In on a Phone…** (⇧⌘L) on the Mac and whose phone it is, and scan the QR code with Keystone on the iPhone. With a
free Apple ID the app has to be installed again every 7 days.

**On an Android phone** (Android 11 or later), from source: with a JDK and the Android SDK (platform 37) on the Mac, connect the
phone with USB debugging on, and run:

```bash
src/KeystoneAndroid/build.sh --phone
```

`build.sh --apk` makes an APK in `artifacts/` instead. Then sign in as above. It needs no Google services.

**Without a cable**, `src/firebase.sh "What's new"` sends both apps to your own testers with Firebase App Distribution. For the
iPhone that needs a paid Apple Developer membership. Only the apps go to Firebase, never your data; the script says what it needs.

**The local AI** is optional: install the Ollama app, run `ollama pull qwen2.5vl:7b` once (about 6 GB), and turn it on in
**Settings ▸ Documents & AI**.

| What | Where |
| --- | --- |
| Data | `~/Library/Application Support/KeystoneMac/` |
| Documents | `~/Documents/Keystone`, or the folder you choose in Settings |
| Inbox, Backups, Deleted | Folders inside the documents folder |

## The earlier version

Keystone 1.2.0 and before were built with .NET and Avalonia. The
[last release](https://github.com/prasanthAsokkumar/Keystone/releases/tag/v1.2.0) still works on macOS 14 and later but
gets no updates; its code is in the history, up to commit `c1ed251`. To bring your data over, choose
**File ▸ Import from Earlier Keystone…** in the new app. The earlier data is only read, never changed.

## Contributing

Bug reports, ideas and pull requests are welcome. Please never put real personal or financial data in issues, tests or
screenshots: use made-up people (the screenshots use the fictional Meier family in Basel).

In `src/KeystoneMac`:
- [CLAUDE.md](src/KeystoneMac/CLAUDE.md): build, test, translation and design rules
- [ARCHITECTURE.md](src/KeystoneMac/ARCHITECTURE.md): how the code is organised
- [docs/STORIES.md](src/KeystoneMac/docs/STORIES.md): every feature with its acceptance checks
- [docs/FIXLOG.md](src/KeystoneMac/docs/FIXLOG.md): bugs and the rules they taught

## License

Keystone is released under the [MIT License](LICENSE).
