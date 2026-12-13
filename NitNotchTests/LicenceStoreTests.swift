//
//  LicenceStoreTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

private final class FakeAPI: LicenceAPI, @unchecked Sendable {
    var activateResult: Result<String, LicenceError> = .success("act_1")
    var validateResult: Result<Void, LicenceError> = .success(())
    var deactivated = false

    func activate(key: String, label: String) async throws -> String { try activateResult.get() }
    func validate(key: String, activationID: String) async throws { try validateResult.get() }
    func deactivate(key: String, activationID: String) async throws { deactivated = true }
}

@MainActor
final class LicenceStoreTests: XCTestCase {
    private let day: TimeInterval = 86_400
    private let start = Date(timeIntervalSince1970: 1_765_800_000)
    private var suite = ""
    private var defaults: UserDefaults!
    private var api: FakeAPI!
    private var clock: Date!

    override func setUp() {
        suite = "nitnotch.tests.licence.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        api = FakeAPI()
        clock = start
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    private func makeStore(configured: Bool = true) -> LicenceStore {
        let config = LicenceStore.Config(organizationID: configured ? "org" : "")
        return LicenceStore(config: config, api: api, defaults: defaults, now: { [unowned self] in clock })
    }

    func testUnconfiguredBuildIsUnlocked() {
        let store = makeStore(configured: false)
        store.start()
        XCTAssertEqual(store.state, .unlocked)
        XCTAssertFalse(store.isLocked)
    }

    func testTrialCountsDownThenLocks() {
        let resolve = { (now: Date) in
            LicenceStore.resolve(configured: true, now: now, firstLaunch: self.start, hasKey: false,
                                 lastGood: nil, revoked: false)
        }
        XCTAssertEqual(resolve(start), .trial(daysLeft: 3))
        XCTAssertEqual(resolve(start + 1.5 * day), .trial(daysLeft: 2))
        XCTAssertEqual(resolve(start + 2.9 * day), .trial(daysLeft: 1))
        XCTAssertEqual(resolve(start + 3 * day), .expired(.trialOver))
    }

    func testActivationLicensesAndRevocationExpires() async {
        let store = makeStore()
        store.start()
        clock = start + 5 * day
        let ok = await store.activate("  KEY-123  ")
        XCTAssertTrue(ok)
        XCTAssertEqual(store.state, .licensed)
        XCTAssertEqual(store.maskedKey, "••••EY-123")

        api.validateResult = .failure(.notFound)
        await store.refresh()
        XCTAssertEqual(store.state, .expired(.subscriptionEnded))
        XCTAssertTrue(store.isLocked)
    }

    func testOfflineKeepsLicenceForTheGraceWindow() async {
        let store = makeStore()
        store.start()
        await store.activate("KEY")
        api.validateResult = .failure(.unavailable)

        clock = start + 10 * day
        await store.refresh()
        XCTAssertEqual(store.state, .licensed)

        clock = start + 15 * day
        await store.refresh()
        XCTAssertEqual(store.state, .expired(.checkOverdue))

        api.validateResult = .success(())
        await store.refresh()
        XCTAssertEqual(store.state, .licensed)
    }

    func testRejectedKeyExplainsWhy() async {
        api.activateResult = .failure(.notPermitted)
        let store = makeStore()
        store.start()
        let ok = await store.activate("KEY")
        XCTAssertFalse(ok)
        XCTAssertEqual(store.lastError, LicenceStore.message(for: .notPermitted))
        XCTAssertEqual(store.state, .trial(daysLeft: 3))
    }

    func testDeactivateForgetsTheKey() async {
        let store = makeStore()
        store.start()
        await store.activate("KEY")
        await store.deactivate()
        XCTAssertTrue(api.deactivated)
        XCTAssertFalse(store.hasKey)
        XCTAssertEqual(store.state, .trial(daysLeft: 3))
    }
}
