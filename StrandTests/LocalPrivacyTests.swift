import XCTest
@testable import Strand

final class LocalPrivacyTests: XCTestCase {
    func testMissingPreferencesDenyIntegrations() {
        let name = "NOOP.LocalPrivacyTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertTrue(LocalPrivacy.isLocalOnly(defaults))
        XCTAssertFalse(LocalPrivacy.permits(LocalPrivacy.appleHealthKey, defaults: defaults))
        defaults.set(true, forKey: LocalPrivacy.appleHealthKey)
        XCTAssertFalse(LocalPrivacy.permits(LocalPrivacy.appleHealthKey, defaults: defaults))
        defaults.set(false, forKey: LocalPrivacy.localOnlyKey)
        XCTAssertTrue(LocalPrivacy.permits(LocalPrivacy.appleHealthKey, defaults: defaults))
        XCTAssertFalse(LocalPrivacy.permits(LocalPrivacy.coachKey, defaults: defaults))
        defaults.set(true, forKey: LocalPrivacy.localOnlyKey)
        XCTAssertFalse(LocalPrivacy.permits(LocalPrivacy.appleHealthKey, defaults: defaults))
    }
}
