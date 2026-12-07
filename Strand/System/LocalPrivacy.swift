import Foundation

/// Application-level privacy policy. Does not control operating-system traffic or undo
/// data transfers that already occurred. Missing preferences fail closed.
enum LocalPrivacy {
    static let localOnlyKey = "privacy.localOnly"
    static let appleHealthKey = "privacy.appleHealthEnabled"
    static let watchKey = "privacy.watchEnabled"
    static let mapsKey = "privacy.onlineMapsEnabled"
    static let coachKey = "privacy.networkCoachEnabled"
    static let ouraKey = "privacy.ouraCloudEnabled"

    static func isLocalOnly(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: localOnlyKey) as? Bool ?? true
    }

    static func permits(_ key: String, defaults: UserDefaults = .standard) -> Bool {
        !isLocalOnly(defaults) && defaults.bool(forKey: key)
    }

    static var appleHealthAllowed: Bool { permits(appleHealthKey) }
    static var watchAllowed: Bool { permits(watchKey) }
    static var coachAllowed: Bool { permits(coachKey) }
    static var ouraAllowed: Bool { permits(ouraKey) }
}
