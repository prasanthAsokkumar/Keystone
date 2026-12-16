import Foundation

/// For trying the iPhone app in the simulator, on test stores only:
///   APP_STORE=/tmp/x.store APP_PAIR="Anna Meier" Keystone    prints a pairing code for her phone ("owner" for the owner's)
enum PhoneTesting {
    static func pairIfRequested(_ model: AppModel) {
        guard Store.isOverridden, let who = ProcessInfo.processInfo.environment["APP_PAIR"], !who.isEmpty else { return }
        model.pairPhone(for: model.members.first { $0.name == who })
        if let code = model.phonePairing?.code.text { print("PAIR \(code)"); fflush(stdout) }
    }
}
