import SwiftUI

/// A place whose page isn't built yet: its title, tabs and empty state (docs/DESIGN.md §4).
/// Each M2 story replaces one of these with the real page.
struct PlaceholderPage: View {
    let place: SidebarItem
    let tab: PlaceTab?

    var body: some View {
        ContentUnavailableView {
            Label(empty.title, systemImage: place.symbol)
        } description: {
            Text(empty.text)
        }
        .navigationTitle(Text(place.title))
        .navigationSubtitle(tab.map { String(localized: $0.title) } ?? "")
    }

    private var empty: (title: LocalizedStringResource, text: LocalizedStringResource) {
        switch tab {
        case .inbox: return ("Nothing to Approve", "Scan letters into the inbox folder, or drop files here. Keystone reads each one and prepares what to do with it.")
        case .cases: return ("No Cases", "Cancel a contract, query a bill or claim on a warranty. Keystone writes the letter and reminds you to chase the answer.")
        case .moneyFound: return ("Nothing Found", "Keystone looks for price rises, double charges, double cover and missed deductions. Bank statements show it the most.")
        case .debts: return ("No Debts", "Loans count in your net worth and in how long the money lasts.")
        case .assets: return ("No Assets", "Shares, property and other things of value count in your net worth.")
        case .netWorth: return ("No Net Worth Yet", "Net worth appears once there are accounts, assets or debts.")
        case .pensionAccounts: return ("No Pension Accounts", "Add the AHV, pension fund and 3a accounts from your yearly letters.")
        case .planFor65: return ("No Plan Yet", "The plan appears once there are pension accounts.")
        case .contracts: return ("No Contracts", "Phone, internet, gym or rent: see when to cancel.")
        case .dates: return ("No Dates", "Passport, ID, driving licence and other dates with a reminder.")
        case .warranties: return ("No Warranties", "What you bought, where, and until when it is covered.")
        case .tasks: return ("No Tasks", "Things to do, with a due date if they have one.")
        case .appointments: return ("No Upcoming Appointments", "Doctor, school or other appointments.")
        case .goals: return ("No Savings Goals", "Save towards something, or keep an emergency fund.")
        case .whatIf: return ("No Changes Yet", "Try a change and compare it with today.")
        case nil: break
        }
        switch place {
        case .planning: return ("No Savings Goals", "Save towards something, or keep an emergency fund.")
        case .documents: return ("No Documents", "Drop a bill, letter or notice here.")
        case .insurance: return ("No Policies", "Your cover still lists what most Swiss households have.")
        case .taxes: return ("Nothing for This Year Yet", "Income and deductions appear as you add entries.")
        case .household: return ("Who Lives With You?", "Each member gets contacts, health basics, medicines and work.")
        case .notes: return ("No Notes", "Notes are saved as you type.")
        default: return (place.title, "")
        }
    }
}
