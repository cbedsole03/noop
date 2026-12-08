import XCTest
@testable import Strand

/// The live heart rate banner is kept, and shows what is true, until its switch turns it off. iOS lets an app start one
/// only while it is on screen, so every end NOOP made on its own left the Lock Screen without it until NOOP was opened.
final class LiveHRBannerLifecycleTests: XCTestCase {

    private func step(switchOn: Bool = true, standsAside: Bool = false, monitoringRequested: Bool = true,
                      showing: Bool = true, age: TimeInterval? = 60,
                      appActive: Bool = false) -> LiveHRBannerLifecycle.Step {
        LiveHRBannerLifecycle.step(switchOn: switchOn, monitoringRequested: monitoringRequested, standsAside: standsAside,
                                   showing: showing, age: age, appActive: appActive)
    }

    /// A dropped link of any length and a strap that is not measuring show the dash, on screen or not; the number comes
    /// back by itself. What the banner shows is not a reason to end it: the lifecycle does not read the heart rate.
    func testNothingButItsSwitchAndTheGymBannerEndsIt() {
        for appActive in [true, false] {
            XCTAssertEqual(step(appActive: appActive), .push)
        }
    }

    func testMonitoringIsOptInAndWorkoutAndManualRequestsAreIndependent() {
        var intent = LiveHRMonitoringIntent()
        XCTAssertFalse(intent.active)
        XCTAssertEqual(step(monitoringRequested: intent.active, showing: false, appActive: true), .nothing)
        intent.workout = true
        XCTAssertTrue(intent.active)
        XCTAssertEqual(step(monitoringRequested: intent.active, showing: false, appActive: true), .start)
        intent.manual = true
        intent.workout = false
        XCTAssertTrue(intent.active)
        intent.manual = false
        XCTAssertFalse(intent.active)
        XCTAssertEqual(step(monitoringRequested: intent.active), .end)
        intent.lift = true
        XCTAssertTrue(intent.workoutActive)
        intent.manual = true
        intent.lift = false
        XCTAssertTrue(intent.active)
    }

    func testInvalidHeartRateDoesNotDisplay() {
        for value: Int? in [nil, 0, -1, 29, 221] {
            XCTAssertNil(LiveHRMonitoringIntent.validBPM(value))
        }
        for value in [30, 72, 220] {
            XCTAssertEqual(LiveHRMonitoringIntent.validBPM(value), value)
        }
    }

    func testTheSwitchEndsIt() {
        XCTAssertEqual(step(switchOn: false), .end)
        XCTAssertEqual(step(switchOn: false, showing: false, appActive: true), .nothing)
    }

    /// A background sync shows no sync banner, so there is nothing to make room for.
    func testOnlyTheGymBannerTakesItsPlace() {
        XCTAssertEqual(step(standsAside: true), .end)
        XCTAssertEqual(step(standsAside: true, showing: false, appActive: true), .nothing)
    }

    /// iOS refuses a new banner to an app in the background: it is not asked for one there. On screen it starts with
    /// an explicit monitoring request, before a heart rate arrives (the dash), so a strap put on later in the background
    /// finds a banner to fill.
    func testANewBannerIsAskedForOnlyOnScreenWithExplicitMonitoring() {
        XCTAssertEqual(step(showing: false, appActive: false), .nothing)
        XCTAssertEqual(step(showing: false, appActive: true), .start)
        XCTAssertEqual(step(monitoringRequested: false, showing: false, appActive: true), .nothing)
    }

    /// iOS ends a banner about eight hours after it started. Opened after the first hour, NOOP starts a fresh one, so
    /// the banner has most of those hours ahead of it again; in the background it cannot, and does not ask.
    func testAnOldBannerIsRenewedWhenNOOPIsOnScreen() {
        let renewAfter = LiveHRBannerLifecycle.renewAfter
        XCTAssertEqual(step(age: renewAfter - 1, appActive: true), .push)
        XCTAssertEqual(step(age: renewAfter, appActive: true), .renew)
        XCTAssertEqual(step(age: nil, appActive: true), .renew)            // started by an earlier build: unknown age
        XCTAssertEqual(step(age: renewAfter, appActive: true), .renew)
        XCTAssertEqual(step(age: 7 * 60 * 60, appActive: false), .push)
        XCTAssertEqual(step(switchOn: false, age: renewAfter, appActive: true), .end)
    }

    /// iOS keeps a banner it ended on the Lock Screen for hours, frozen on its last number, and drops any update sent to
    /// it: NOOP removes it whenever it sees one, whether or not it has a fresh banner to show instead.
    func testABannerIOSEndedIsRemovedOnSight() {
        XCTAssertTrue(LiveHRBannerLifecycle.removes(.ended, besideFresh: false))
        XCTAssertTrue(LiveHRBannerLifecycle.removes(.ended, besideFresh: true))
    }

    /// The banner NOOP feeds, or picks up, stays. Once a fresh one is started it is the only one: an older banner still
    /// showing goes. One already dismissed is left alone.
    func testAFreshBannerIsTheOnlyOneShowing() {
        XCTAssertFalse(LiveHRBannerLifecycle.removes(.showing, besideFresh: false))
        XCTAssertTrue(LiveHRBannerLifecycle.removes(.showing, besideFresh: true))
        XCTAssertFalse(LiveHRBannerLifecycle.removes(.gone, besideFresh: false))
        XCTAssertFalse(LiveHRBannerLifecycle.removes(.gone, besideFresh: true))
    }
}
