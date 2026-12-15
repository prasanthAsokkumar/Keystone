import Foundation
import KeystoneKit

/// Undo past a delete: the thing brought back is a new model, so older undo steps still name the deleted one.
extension SelfTest {
    static func runUndo(_ model: AppModel) async {
        let today = Day.today
        // Each change in its own turn of the run loop, so each is its own undo step.
        func turn() async { try? await Task.sleep(for: .seconds(0.1)) }
        model.undoManager?.removeAllActions()
        let bill = Document(title: "Selftest undo bill", kind: .bill, date: today)
        bill.amount = 80
        model.context.insert(bill)
        model.save()
        await turn()
        model.markPaid([bill])
        await turn()
        model.delete([bill])
        await turn()
        model.undoManager?.undo()
        await turn()
        model.undoManager?.undo()
        await turn()
        let bills = model.fetch(Document.self).filter { $0.title == "Selftest undo bill" }
        check("Undo past a deleted bill is safe", bills.count == 1)
        model.undoManager?.removeAllActions()
        bills.forEach(model.context.delete)
        model.notice = nil
        model.save()
    }
}
