//
//  GitHubActionsTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

final class GitHubActionsTests: XCTestCase {
    private let sample = """
    {"total_count": 2, "workflow_runs": [
      {"id": 1, "name": "CI", "head_branch": "main", "status": "completed", "conclusion": "failure",
       "html_url": "https://github.com/o/r/actions/runs/1", "created_at": "2026-12-13T08:00:00Z"},
      {"id": 2, "name": "CI", "head_branch": "feat", "status": "in_progress", "conclusion": null,
       "html_url": "https://github.com/o/r/actions/runs/2", "created_at": "2026-12-13T08:05:00Z"}
    ]}
    """

    func testDecodesRuns() throws {
        let runs = try GitHubActionsWatcher.decode(Data(sample.utf8))
        XCTAssertEqual(runs.count, 2)
        XCTAssertEqual(runs[0].conclusion, "failure")
        XCTAssertTrue(runs[0].isFinished)
        XCTAssertFalse(runs[1].isFinished)
    }

    func testOnlyRunsThatFinishWhileWatchingAreAnnounced() throws {
        let runs = try GitHubActionsWatcher.decode(Data(sample.utf8))
        let start = ISO8601DateFormatter().date(from: "2026-12-13T08:02:00Z")!
        // First look: run 1 finished before we started, run 2 is still going
        XCTAssertTrue(GitHubActionsWatcher.newlyFinished(runs, known: [:], since: start).isEmpty)
        // Run 2 finishes later
        let later = runs.map { run in
            run.id == 2 ? WorkflowRun(id: 2, name: "CI", headBranch: "feat", status: "completed", conclusion: "success",
                                      htmlURL: run.htmlURL, createdAt: run.createdAt) : run
        }
        let announced = GitHubActionsWatcher.newlyFinished(later, known: [1: true, 2: false], since: start)
        XCTAssertEqual(announced.map(\.id), [2])
        // And only once
        XCTAssertTrue(GitHubActionsWatcher.newlyFinished(later, known: [1: true, 2: true], since: start).isEmpty)
    }

    func testRepoNames() {
        XCTAssertTrue(DeveloperSettings.isRepo("Nahom101-1/nitnotch-app"))
        XCTAssertFalse(DeveloperSettings.isRepo("nitnotch"))
        XCTAssertFalse(DeveloperSettings.isRepo("a/b/c"))
    }
}
