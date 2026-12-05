/// Everything File ▸ New can add (S-047).
public enum NewThing: String, CaseIterable, Sendable {
    case expense, income, transfer
    case account, debt, asset, pensionAccount, pensionStatement, goal
    case member, medicine, job, sickLeave
    case task, appointment, note
    case document, policy, contract, date, warranty

    /// ⇧⌘N: the main thing of a place (and its tab), by their raw names in the app.
    public static func main(place: String, tab: String?) -> NewThing {
        switch place {
        case "debtsAndAssets": tab == "assets" || tab == "netWorth" ? .asset : .debt
        case "retirement": .pensionAccount
        case "planning": .goal
        case "documents", "taxes": .document
        case "insurance": .policy
        case "contracts": tab == "dates" ? .date : tab == "warranties" ? .warranty : .contract
        case "household": .member
        case "agenda": tab == "appointments" ? .appointment : .task
        case "notes": .note
        default: .expense
        }
    }
}
