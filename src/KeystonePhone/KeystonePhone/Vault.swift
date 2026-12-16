import Foundation
import Security

/// Where the phone keeps things: the key in the keychain, the rest in files iOS encrypts while the phone is locked.
/// Neither goes into a backup or to another phone.
enum Vault {
    static let folder: URL = {
        var url = URL.applicationSupportDirectory.appending(path: "Keystone", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
        return url
    }()

    static func url(_ name: String) -> URL { folder.appending(path: name) }

    static func write(_ data: Data, to name: String) throws {
        let url = url(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        try data.write(to: url, options: [.atomic, .completeFileProtection])
    }

    static func read(_ name: String) -> Data? { try? Data(contentsOf: url(name)) }
    static func exists(_ name: String) -> Bool { FileManager.default.fileExists(atPath: url(name).path) }
    static func remove(_ name: String) { try? FileManager.default.removeItem(at: url(name)) }
    static func names(in name: String) -> [String] { (try? FileManager.default.contentsOfDirectory(atPath: url(name).path)) ?? [] }

    /// Everything of the household, gone from this phone.
    static func wipe() {
        for name in names(in: "") { remove(name) }
        key = nil
    }

    private static let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "ch.keystone.phone", kSecAttrAccount: "mac"]

    static var key: Data? {
        get {
            var result: CFTypeRef?
            let find = query.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
            return SecItemCopyMatching(find as CFDictionary, &result) == errSecSuccess ? result as? Data : nil
        }
        set {
            SecItemDelete(query as CFDictionary)
            guard let newValue else { return }
            let add = query.merging([kSecValueData: newValue, kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]) { $1 }
            SecItemAdd(add as CFDictionary, nil)
        }
    }
}
