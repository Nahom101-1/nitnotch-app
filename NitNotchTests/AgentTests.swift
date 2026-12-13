//
//  AgentTests.swift
//  NitNotchTests
//

import XCTest
@testable import NitNotch

@MainActor
final class AgentTests: XCTestCase {
    private func url(_ source: String, app: String = "com.mitchellh.ghostty", _ event: [String: Any]) -> URL {
        let json = String(decoding: try! JSONSerialization.data(withJSONObject: event), as: UTF8.self)
        var components = URLComponents(string: "nitnotch://agent")!
        components.queryItems = [.init(name: "source", value: source), .init(name: "app", value: app),
                                 .init(name: "event", value: json)]
        return components.url!
    }

    func testClaudeWaitingForPermission() throws {
        let event = try XCTUnwrap(AgentEvent.parse(url("claude", [
            "hook_event_name": "Notification", "notification_type": "permission_prompt",
            "session_id": "s1", "cwd": "/Users/me/code/nitnotch",
        ])))
        XCTAssertEqual(event.kind, .needsYou(reason: "wants permission"))
        XCTAssertEqual(event.project, "nitnotch")
        XCTAssertEqual(event.app, "com.mitchellh.ghostty")
        let alert = try XCTUnwrap(AgentCenter.alert(for: event))
        XCTAssertEqual(alert.title, "Claude needs you")
        XCTAssertEqual(alert.detail, "nitnotch · wants permission")
        XCTAssertGreaterThan(alert.duration, 60, "waiting stays until it's answered")
    }

    func testClaudeDoneAndWorking() throws {
        let done = try XCTUnwrap(AgentEvent.parse(url("claude", ["hook_event_name": "Stop", "session_id": "s1", "cwd": "/a/b"])))
        XCTAssertEqual(AgentCenter.alert(for: done)?.title, "Claude is done")
        let working = try XCTUnwrap(AgentEvent.parse(url("claude", ["hook_event_name": "UserPromptSubmit", "session_id": "s1"])))
        XCTAssertNil(AgentCenter.alert(for: working), "working again clears, it doesn't announce")
    }

    func testCodexTurnComplete() throws {
        let event = try XCTUnwrap(AgentEvent.parse(url("codex", app: "Apple_Terminal",
                                                       ["type": "agent-turn-complete", "thread-id": "t1", "cwd": "/x/api"])))
        XCTAssertEqual(event.kind, .done)
        XCTAssertEqual(event.app, "com.apple.Terminal")
        XCTAssertEqual(AgentCenter.alert(for: event)?.title, "Codex is done")
    }

    func testTerminalCommands() throws {
        let failed = try XCTUnwrap(AgentEvent.parse(url("terminal", ["status": 1, "seconds": 125, "command": "npm test"])))
        let alert = try XCTUnwrap(AgentCenter.alert(for: failed))
        XCTAssertEqual(alert.title, "Failed after 2 min")
        XCTAssertEqual(alert.detail, "exit 1 · npm test")
        XCTAssertTrue(AgentEvent.worthReporting(command: "npm test", seconds: 30, minimum: 10))
        XCTAssertFalse(AgentEvent.worthReporting(command: "npm test", seconds: 6, minimum: 10))
        XCTAssertFalse(AgentEvent.worthReporting(command: "vim notes.md", seconds: 900, minimum: 10))
    }

    func testUnknownURLsAreIgnored() {
        XCTAssertNil(AgentEvent.parse(URL(string: "nitnotch://agent?source=other&event=%7B%7D")!))
        XCTAssertNil(AgentEvent.parse(url("claude", ["hook_event_name": "PreToolUse"])))
    }

    // MARK: Config files

    func testClaudeHooksMergeAndRemoveCleanly() throws {
        let mine: [String: Any] = ["model": "opus", "hooks": ["Stop": [["matcher": "", "hooks": [["type": "command", "command": "say done"]]]]]]
        let added = AgentSetup.addingClaudeHooks(to: mine, hookPath: "/Applications/NitNotch.app/Contents/Resources/nitnotch-hook")
        let hooks = try XCTUnwrap(added["hooks"] as? [String: Any])
        XCTAssertEqual(Set(hooks.keys), Set(AgentSetup.claudeEvents))
        XCTAssertEqual((hooks["Stop"] as? [[String: Any]])?.count, 2, "the user's own Stop hook stays")
        // Setting up twice doesn't double up
        let again = AgentSetup.addingClaudeHooks(to: added, hookPath: "/Applications/NitNotch.app/Contents/Resources/nitnotch-hook")
        XCTAssertEqual(((again["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]])?.count, 2)
        // Removing leaves exactly what was there
        let removed = AgentSetup.removingClaudeHooks(from: again)
        XCTAssertEqual(removed["model"] as? String, "opus")
        XCTAssertEqual(Set((removed["hooks"] as? [String: Any])?.keys ?? [:].keys), ["Stop"])
    }

    func testCodexNotifyIsAddedOnlyIfFree() throws {
        let toml = "model = \"o4\"\n\n[profiles.fast]\nmodel = \"mini\"\n"
        let added = try XCTUnwrap(AgentSetup.addingCodexNotify(to: toml, hookPath: "/A/nitnotch-hook"))
        let lines = added.components(separatedBy: "\n")
        let notify = try XCTUnwrap(lines.firstIndex { $0.hasPrefix("notify") })
        XCTAssertLessThan(notify, try XCTUnwrap(lines.firstIndex(of: "[profiles.fast]")), "top-level, before tables")
        XCTAssertNil(AgentSetup.addingCodexNotify(to: "notify = [\"terminal-notifier\"]\n", hookPath: "/A/nitnotch-hook"))
        XCTAssertEqual(AgentSetup.removingCodexNotify(from: added), toml)
    }

    func testZshBlockIsAddedOnceAndRemovedCleanly() {
        let rc = "export PATH=$HOME/bin:$PATH\n"
        let added = AgentSetup.addingZshBlock(to: rc, hookPath: "/A/nitnotch-hook")
        XCTAssertTrue(added.contains(AgentSetup.zshStart))
        let twice = AgentSetup.addingZshBlock(to: added, hookPath: "/A/nitnotch-hook")
        XCTAssertEqual(twice.components(separatedBy: AgentSetup.zshStart).count, 2, "one block")
        XCTAssertEqual(AgentSetup.removingZshBlock(from: twice), rc)
    }

    func testCodexNotifyNeverLandsInsideAStringOrArray() throws {
        let toml = "model = \"o4\"\ndeveloper_instructions = \"\"\"\n[IMPORTANT] be careful\n\"\"\"\nextra = [\n  \"[a]\",\n]\n\n[profiles.fast]\nmodel = \"mini\"\n"
        let lines = try XCTUnwrap(AgentSetup.addingCodexNotify(to: toml, hookPath: "/A/nitnotch-hook")).components(separatedBy: "\n")
        let notify = try XCTUnwrap(lines.firstIndex { $0.hasPrefix("notify") })
        XCTAssertEqual(lines[notify + 1], "[profiles.fast]")
    }

    func testHookCommandsSurviveAMovedApp() {
        XCTAssertEqual(AgentSetup.command("/A b/nitnotch-hook", "claude"), "[ -r '/A b/nitnotch-hook' ] && /bin/sh '/A b/nitnotch-hook' claude || true")
        XCTAssertTrue(AgentSetup.zshBlock(hookPath: "/A/nitnotch-hook").contains("[[ -r '/A/nitnotch-hook' ]]"))
    }
}
