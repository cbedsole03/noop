import XCTest
@testable import Strand

final class ConfiguredSyncCadenceTests: XCTestCase {
    func testHourlyFloorAndForegroundOverride() {
        for trigger in [BackfillTrigger.periodic, .strap] {
            XCTAssertFalse(BackfillPolicy.allowsConfiguredCadence(trigger: trigger, now: 4599,
                lastBackfillAt: 1000, intervalSeconds: 3600, syncOnOpen: true))
            XCTAssertTrue(BackfillPolicy.allowsConfiguredCadence(trigger: trigger, now: 4600,
                lastBackfillAt: 1000, intervalSeconds: 3600, syncOnOpen: true))
        }
        XCTAssertTrue(BackfillPolicy.allowsConfiguredCadence(trigger: .foreground, now: 1100,
            lastBackfillAt: 1000, intervalSeconds: 3600, syncOnOpen: true))
        XCTAssertFalse(BackfillPolicy.allowsConfiguredCadence(trigger: .foreground, now: 1100,
            lastBackfillAt: 1000, intervalSeconds: 3600, syncOnOpen: false))
    }

    func testNoScheduledSyncPreservesManualAndCatchup() {
        for trigger in [BackfillTrigger.periodic, .strap] {
            XCTAssertFalse(BackfillPolicy.allowsConfiguredCadence(trigger: trigger, now: 4600,
                lastBackfillAt: nil, intervalSeconds: 0, syncOnOpen: false))
        }
        for trigger in [BackfillTrigger.manual, .connect, .autoContinue] {
            XCTAssertTrue(BackfillPolicy.allowsConfiguredCadence(trigger: trigger, now: 1000,
                lastBackfillAt: 1000, intervalSeconds: 0, syncOnOpen: false))
        }
    }
}
