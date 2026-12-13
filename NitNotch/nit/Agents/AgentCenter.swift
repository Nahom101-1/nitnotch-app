//
//  AgentCenter.swift
//  NitNotch
//
//  Claude Code, Codex and long terminal commands, told through the bundled nitnotch-hook
//  (nitnotch://agent?source=…&app=…&event=<json>). The notch says when an agent needs
//  you or is done, and clicking it brings that terminal forward. If that terminal is
//  already in front, it says nothing: you're there.
//

import AppKit
import Defaults

struct AgentEvent: Equatable {
    enum Source: String {
        case claude, codex, terminal

        var name: String {
            switch self {
            case .claude: "Claude"
            case .codex: "Codex"
            case .terminal: "Terminal"
            }
        }
    }

    enum Kind: Equatable {
        case needsYou(reason: String)
        case done
        case failed
        case working
        case ended
        case commandFinished(status: Int, seconds: Int, command: String)
    }

    let source: Source
    let kind: Kind
    let session: String
    /// The folder's name, which is how people tell their sessions apart.
    let project: String
    /// Bundle ID of the app the agent runs in, when known.
    let app: String?

    /// Reads a nitnotch://agent URL; nil for anything else.
    static func parse(_ url: URL) -> AgentEvent? {
        guard url.scheme?.lowercased() == "nitnotch", url.host?.lowercased() == "agent",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let source = items.value("source").flatMap(Source.init(rawValue:)),
              let data = items.value("event")?.data(using: .utf8),
              let event = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return nil }

        let cwd = event["cwd"] as? String ?? ""
        let project = cwd.isEmpty ? "" : (cwd as NSString).lastPathComponent
        let session = (event["session_id"] ?? event["thread-id"]).map { "\($0)" } ?? source.rawValue
        let app = items.value("app").flatMap(resolveApp)

        let kind: Kind
        switch source {
        case .claude:
            switch event["hook_event_name"] as? String {
            case "Notification":
                switch event["notification_type"] as? String {
                case "permission_prompt": kind = .needsYou(reason: "wants permission")
                case "idle_prompt": kind = .needsYou(reason: "is waiting for you")
                default: kind = .needsYou(reason: (event["message"] as? String) ?? "needs you")
                }
            case "Stop": kind = .done
            case "StopFailure": kind = .failed
            case "UserPromptSubmit": kind = .working
            case "SessionEnd": kind = .ended
            default: return nil
            }
        case .codex:
            guard event["type"] as? String == "agent-turn-complete" else { return nil }
            kind = .done
        case .terminal:
            guard let status = event["status"] as? Int, let seconds = event["seconds"] as? Int else { return nil }
            kind = .commandFinished(status: status, seconds: seconds, command: event["command"] as? String ?? "")
        }
        return AgentEvent(source: source, kind: kind, session: session, project: project, app: app)
    }

    /// `__CFBundleIdentifier` is already a bundle ID; `TERM_PROGRAM` values are mapped.
    static func resolveApp(_ value: String) -> String? {
        let known = [
            "Apple_Terminal": "com.apple.Terminal", "iTerm.app": "com.googlecode.iterm2",
            "ghostty": "com.mitchellh.ghostty", "WarpTerminal": "dev.warp.Warp-Stable",
            "vscode": "com.microsoft.VSCode", "WezTerm": "com.github.wez.wezterm",
        ]
        if let mapped = known[value] { return mapped }
        return value.contains(".") ? value : nil
    }

    /// Editors, pagers, shells and agents run as long as you use them: their ending isn't news.
    static let interactive: Set<String> = [
        "vim", "nvim", "vi", "nano", "emacs", "less", "more", "man", "ssh", "mosh", "top", "htop", "btop",
        "tmux", "screen", "watch", "tail", "claude", "codex", "python", "python3", "node", "irb", "psql",
        "mysql", "sqlite3", "lazygit", "zsh", "bash", "fish", "sudo -s",
    ]

    static func worthReporting(command: String, seconds: Int, minimum: Int) -> Bool {
        guard seconds >= minimum else { return false }
        let first = command.split(separator: " ").first.map(String.init) ?? ""
        return !interactive.contains((first as NSString).lastPathComponent)
    }

    /// "42 s", "3 min", "1 h 5 min".
    static func duration(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) s" }
        if seconds < 3600 { return "\(seconds / 60) min" }
        let minutes = (seconds % 3600) / 60
        return minutes == 0 ? "\(seconds / 3600) h" : "\(seconds / 3600) h \(minutes) min"
    }
}

private extension [URLQueryItem] {
    func value(_ name: String) -> String? { first { $0.name == name }?.value }
}

@MainActor
enum AgentCenter {
    /// Handles nitnotch://agent URLs. Returns false for URLs it doesn't own.
    @discardableResult
    static func handle(_ url: URL) -> Bool {
        guard url.host?.lowercased() == "agent" else { return false }
        guard let event = AgentEvent.parse(url) else { return true }
        let enabled = event.source == .terminal ? Defaults[.terminalAlerts] : Defaults[.agentAlerts]
        guard enabled else { return true }
        if case .commandFinished(_, let seconds, let command) = event.kind,
           !AgentEvent.worthReporting(command: command, seconds: seconds, minimum: Defaults[.terminalMinSeconds]) {
            return true
        }
        Defaults[.agentLastSeen][event.source.rawValue] = Date()
        let frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        show(event, frontmost: frontmost)
        return true
    }

    /// What the notch says for an event, or nil when it should stay quiet.
    struct Alert: Equatable {
        let title: String
        let detail: String?
        let status: Ping.Status
        let badge: String
        let duration: TimeInterval
    }

    static func alert(for event: AgentEvent) -> Alert? {
        let name = event.source.name
        let where_ = event.project.isEmpty ? nil : event.project
        switch event.kind {
        case .needsYou(let reason):
            return Alert(title: "\(name) needs you", detail: [where_, reason].compactMap { $0 }.joined(separator: " · "),
                         status: .info, badge: "You're up", duration: 120)
        case .done:
            return Alert(title: "\(name) is done", detail: where_, status: .ok, badge: "Done", duration: 8)
        case .failed:
            return Alert(title: "\(name) hit an error", detail: where_, status: .fail, badge: "Failed", duration: 12)
        case .commandFinished(let status, let seconds, let command):
            let trimmed = command.count > 40 ? String(command.prefix(39)) + "…" : command
            return status == 0
                ? Alert(title: "Finished in \(AgentEvent.duration(seconds))", detail: trimmed, status: .ok,
                        badge: "Done", duration: 8)
                : Alert(title: "Failed after \(AgentEvent.duration(seconds))", detail: "exit \(status) · \(trimmed)",
                        status: .fail, badge: "Failed", duration: 12)
        case .working, .ended:
            return nil
        }
    }

    private static func show(_ event: AgentEvent, frontmost: String?) {
        let tag = "agent-\(event.source.rawValue)-\(event.session)"
        // Working again, or gone: whatever was waiting no longer applies
        guard let alert = alert(for: event) else {
            PingCenter.shared.dismiss(tag: tag)
            return
        }
        // Already looking at that terminal: no need to point at it
        if let app = event.app, app == frontmost {
            PingCenter.shared.dismiss(tag: tag)
            return
        }
        PingCenter.shared.post(title: alert.title, detail: alert.detail, status: alert.status, prominent: true,
                               activate: event.app, duration: alert.duration, tag: tag, badge: alert.badge)
        Metrics.shared.count(event.source == .terminal ? .terminalAlerts : .agentAlerts)
    }
}
