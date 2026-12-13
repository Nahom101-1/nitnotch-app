//
//  MetricsTests.swift
//  NitNotchTests
//

import Defaults
import XCTest
@testable import NitNotch

private final class RecordingSink: MetricSink {
    var signals: [(String, [String: String])] = []
    func signal(_ name: String, parameters: [String: String]) { signals.append((name, parameters)) }
}

@MainActor
final class MetricsTests: XCTestCase {
    private let monday = Date(timeIntervalSince1970: 1_765_800_000)
    private var tuesday: Date { monday.addingTimeInterval(86_400) }
    private var savedShare = false
    private var savedDay: UsageDay?

    override func setUp() {
        savedShare = Defaults[.shareUsage]
        savedDay = Defaults[.usageDay]
        Defaults[.usageDay] = nil
    }

    override func tearDown() {
        Defaults[.shareUsage] = savedShare
        Defaults[.usageDay] = savedDay
    }

    func testCountsAddUpWithinADay() {
        var day = Metrics.adding(.notchOpens, to: nil, now: monday)
        day = Metrics.adding(.notchOpens, to: day, now: monday)
        day = Metrics.adding(.shelfDrops, to: day, now: monday)
        XCTAssertEqual(day.counts["notchOpens"], 2)
        XCTAssertEqual(day.counts["shelfDrops"], 1)
        XCTAssertNil(Metrics.finishedDay(day, now: monday))
        XCTAssertEqual(Metrics.finishedDay(day, now: tuesday), day)
    }

    func testSummaryIncludesZeroes() {
        let summary = Metrics.summary(of: UsageDay(day: "2025-12-15", counts: ["notchOpens": 3]))
        XCTAssertEqual(summary["notchOpens"], "3")
        XCTAssertEqual(summary["timersStarted"], "0")
        XCTAssertEqual(summary.count, UsageCounter.allCases.count)
    }

    func testNothingIsSentWithoutAnAppID() {
        let metrics = Metrics(appID: "", sink: nil)
        XCTAssertFalse(metrics.isAvailable)
        metrics.count(.notchOpens)
        XCTAssertFalse(metrics.isSending)
        XCTAssertNil(Defaults[.usageDay])
    }

    func testNothingIsSentUntilTurnedOn() async throws {
        Defaults[.shareUsage] = false
        let sink = RecordingSink()
        let metrics = Metrics(appID: nil, sink: sink)
        metrics.start()
        try await Task.sleep(for: .milliseconds(100))
        metrics.count(.notchOpens)
        XCTAssertTrue(sink.signals.isEmpty)

        Defaults[.shareUsage] = true
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(sink.signals.map(\.0), ["launched"])

        metrics.count(.notchOpens, now: monday)
        metrics.count(.notchOpens, now: tuesday)
        XCTAssertEqual(sink.signals.map(\.0), ["launched", "dailySummary"])
        XCTAssertEqual(sink.signals.last?.1["notchOpens"], "1")

        Defaults[.shareUsage] = false
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertFalse(metrics.isSending)
        XCTAssertNil(Defaults[.usageDay])
    }

    func testSnapshotHoldsOnlyOptionNames() {
        let snapshot = Metrics(appID: "", sink: nil).configSnapshot()
        XCTAssertEqual(snapshot["playerStyle"], Defaults[.playerStyle].rawValue)
        XCTAssertNil(snapshot["spotifyClientID"])
    }
}
