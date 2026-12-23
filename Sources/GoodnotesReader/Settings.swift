import Foundation

enum Settings {
    private static let includeSharedKey = "includeShared"

    static var includeShared: Bool {
        get {
            UserDefaults.standard.register(defaults: [includeSharedKey: true])
            return UserDefaults.standard.bool(forKey: includeSharedKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: includeSharedKey) }
    }

    static func reset() {
        UserDefaults.standard.removeObject(forKey: includeSharedKey)
    }
}
