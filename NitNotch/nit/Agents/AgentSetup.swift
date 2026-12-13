//
//  AgentSetup.swift
//  NitNotch
//
//  Connecting Claude Code, Codex and zsh to the notch by adding NitNotch's hook to their
//  config files. The user picks each file in a panel (the sandbox needs that, and it's
//  the consent); only NitNotch's own entries are ever added or removed, recognised by
//  the hook's name, and everything else in the file is left as it was.
//

import AppKit
import Defaults

enum AgentIntegration: String, CaseIterable {
    case claude, codex, zsh

    var title: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .zsh: "zsh"
        }
    }

    /// The config file, under the user's real home (not the sandbox container).
    var file: URL {
        let home = URL(fileURLWithPath: RealHome.path, isDirectory: true)
        switch self {
        case .claude: return home.appendingPathComponent(".claude/settings.json")
        case .codex: return home.appendingPathComponent(".codex/config.toml")
        case .zsh: return home.appendingPathComponent(".zshrc")
        }
    }
}

extension Defaults.Keys {
    /// The hook path each integration was set up with; a moved app makes it stale.
    static let agentSetups = Key<[String: String]>("agentSetups", default: [:])
}

enum RealHome {
    /// The user's home folder, not the sandbox container's.
    static var path: String {
        getpwuid(getuid()).flatMap { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
    }
}

enum AgentSetup {
    static let marker = "nitnotch-hook"
    static let claudeEvents = ["Notification", "Stop", "StopFailure", "UserPromptSubmit", "SessionEnd"]

    static var hookPath: String? { Bundle.main.path(forResource: marker, ofType: nil) }

    /// Runs the hook if it's still there; a moved or deleted NitNotch must not make
    /// Claude Code report an error on every event.
    static func command(_ path: String, _ source: String) -> String {
        let quoted = "'\(path.replacingOccurrences(of: "'", with: "'\\''"))'"
        return "[ -r \(quoted) ] && /bin/sh \(quoted) \(source) || true"
    }

    // MARK: Claude Code (~/.claude/settings.json)

    /// The settings with NitNotch's async hooks for each event (replacing any older ones).
    static func addingClaudeHooks(to settings: [String: Any], hookPath: String) -> [String: Any] {
        var settings = removingClaudeHooks(from: settings)
        var hooks = settings["hooks"] as? [String: Any] ?? [:]
        for event in claudeEvents {
            var groups = hooks[event] as? [[String: Any]] ?? []
            groups.append([
                "matcher": "",
                "hooks": [["type": "command", "command": command(hookPath, "claude"), "timeout": 10, "async": true]],
            ])
            hooks[event] = groups
        }
        settings["hooks"] = hooks
        return settings
    }

    /// The settings without NitNotch's hooks; groups and events left empty are dropped.
    static func removingClaudeHooks(from settings: [String: Any]) -> [String: Any] {
        guard var hooks = settings["hooks"] as? [String: Any] else { return settings }
        for (event, value) in hooks {
            guard let groups = value as? [[String: Any]] else { continue }
            let kept = groups.compactMap { group -> [String: Any]? in
                guard let handlers = group["hooks"] as? [[String: Any]] else { return group }
                let others = handlers.filter { !(($0["command"] as? String) ?? "").contains(marker) }
                if others.isEmpty { return nil }
                var group = group
                group["hooks"] = others
                return group
            }
            hooks[event] = kept.isEmpty ? nil : kept
        }
        var settings = settings
        settings["hooks"] = hooks.isEmpty ? nil : hooks
        return settings
    }

    // MARK: Codex (~/.codex/config.toml)

    /// The config with a notify line for NitNotch, or nil when another notify is already set
    /// (Codex allows one; the user decides).
    static func addingCodexNotify(to toml: String, hookPath: String) -> String? {
        let cleaned = removingCodexNotify(from: toml)
        if cleaned.components(separatedBy: .newlines).contains(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("notify") }) {
            return nil
        }
        let escaped = hookPath.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        // Top-level keys must come before any [table]
        let line = "notify = [\"/bin/sh\", \"\(escaped)\", \"codex\"] # NitNotch"
        var lines = cleaned.components(separatedBy: "\n")
        lines.insert(line, at: firstTableHeader(in: lines) ?? lines.count)
        return lines.joined(separator: "\n")
    }

    /// The first `[table]` or `[[array]]` header, skipping lines inside multi-line strings and
    /// multi-line arrays that merely start with "[".
    static func firstTableHeader(in lines: [String]) -> Int? {
        let header = try? NSRegularExpression(pattern: #"^\s*\[\[?\s*[A-Za-z0-9_.\-"' ]+\s*\]\]?\s*(#.*)?$"#)
        let tripleQuotes = ["\"\"\"", "'''"]
        var openString: String?
        var depth = 0
        for (index, line) in lines.enumerated() {
            if let delimiter = openString {
                // An odd count of the delimiter on the line closes the string
                if line.components(separatedBy: delimiter).count % 2 == 0 { openString = nil }
                continue
            }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if depth == 0, header?.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
                return index
            }
            if let delimiter = tripleQuotes.first(where: { trimmed.components(separatedBy: $0).count % 2 == 0 }) {
                openString = delimiter
                continue
            }
            // Arrays opened by `key = [` that close on a later line
            let counted = depth > 0 ? Substring(trimmed)
                : trimmed.firstIndex(of: "=").map { trimmed[trimmed.index(after: $0)...] } ?? ""
            depth = max(0, depth + counted.filter { $0 == "[" }.count - counted.filter { $0 == "]" }.count)
        }
        return nil
    }

    static func removingCodexNotify(from toml: String) -> String {
        toml.components(separatedBy: "\n").filter { !($0.hasPrefix("notify") && $0.contains(marker)) }
            .joined(separator: "\n")
    }

    // MARK: zsh (~/.zshrc)

    static let zshStart = "# >>> NitNotch >>>"
    static let zshEnd = "# <<< NitNotch <<<"

    /// Times each command; when one ran 5 s or more the hook reports it (the app applies the
    /// user's own threshold). Runs in the background so the prompt never waits.
    static func zshBlock(hookPath: String) -> String {
        let quoted = "'\(hookPath.replacingOccurrences(of: "'", with: "'\\''"))'"
        return """
        \(zshStart)
        # Tells the notch when a command that ran a while finishes. Remove in NitNotch → Settings → Developer.
        zmodload zsh/datetime
        nitnotch_preexec() { NITNOTCH_CMD="$1"; NITNOTCH_START=$EPOCHSECONDS }
        nitnotch_precmd() {
          local exit_status=$?
          [[ -n ${NITNOTCH_START:-} ]] || return 0
          local elapsed=$(( EPOCHSECONDS - NITNOTCH_START ))
          unset NITNOTCH_START
          (( elapsed >= 5 )) && [[ -r \(quoted) ]] && { /bin/sh \(quoted) terminal $exit_status $elapsed "$NITNOTCH_CMD" 2>/dev/null &! }
          return 0
        }
        autoload -Uz add-zsh-hook
        add-zsh-hook preexec nitnotch_preexec
        add-zsh-hook precmd nitnotch_precmd
        \(zshEnd)
        """
    }

    static func addingZshBlock(to rc: String, hookPath: String) -> String {
        let cleaned = removingZshBlock(from: rc)
        let separator = cleaned.isEmpty || cleaned.hasSuffix("\n") ? "" : "\n"
        return cleaned + separator + "\n" + zshBlock(hookPath: hookPath) + "\n"
    }

    static func removingZshBlock(from rc: String) -> String {
        guard let start = rc.range(of: zshStart), let end = rc.range(of: zshEnd, range: start.upperBound..<rc.endIndex)
        else { return rc }
        var lower = start.lowerBound
        // Take the blank line added before the block with it
        if lower > rc.startIndex, rc[rc.index(before: lower)] == "\n" { lower = rc.index(before: lower) }
        var upper = end.upperBound
        if upper < rc.endIndex, rc[upper] == "\n" { upper = rc.index(after: upper) }
        return String(rc[..<lower]) + String(rc[upper...])
    }

    // MARK: Applying

    enum Outcome: Equatable {
        case done
        case cancelled
        case codexHasNotify
        case failed(String)
    }

    /// Adds or removes NitNotch's hook in an integration's file, after the user picks the file.
    @MainActor
    static func apply(_ integration: AgentIntegration, install: Bool) async -> Outcome {
        guard let hookPath else { return .failed("The hook is missing from this copy of NitNotch.") }
        guard let file = await pick(integration) else { return .cancelled }
        let accessing = file.startAccessingSecurityScopedResource()
        defer { if accessing { file.stopAccessingSecurityScopedResource() } }
        // A file that exists but can't be read must never be treated as empty: writing back
        // would replace the user's whole config with NitNotch's lines
        let existing: String
        if FileManager.default.fileExists(atPath: file.path) {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else {
                return .failed("Couldn't read \(file.lastPathComponent) as text, so NitNotch left it alone.")
            }
            existing = text
        } else {
            existing = ""
        }
        let updated: String
        switch integration {
        case .claude:
            let object = existing.isEmpty ? [:]
                : ((try? JSONSerialization.jsonObject(with: Data(existing.utf8))) as? [String: Any])
            guard let object else { return .failed("settings.json isn't valid JSON, so NitNotch left it alone.") }
            let next = install ? addingClaudeHooks(to: object, hookPath: hookPath) : removingClaudeHooks(from: object)
            guard let data = try? JSONSerialization.data(withJSONObject: next,
                                                         options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            else { return .failed("Couldn't write the settings.") }
            updated = String(decoding: data, as: UTF8.self) + "\n"
        case .codex:
            if install {
                guard let next = addingCodexNotify(to: existing, hookPath: hookPath) else { return .codexHasNotify }
                updated = next
            } else {
                updated = removingCodexNotify(from: existing)
            }
        case .zsh:
            updated = install ? addingZshBlock(to: existing, hookPath: hookPath) : removingZshBlock(from: existing)
        }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            // In place: the sandbox grants access to the picked file, not to its folder, so a
            // write-to-temp-then-rename could fail
            try updated.write(to: file, atomically: false, encoding: .utf8)
        } catch {
            return .failed("Couldn't save \(file.lastPathComponent): \(error.localizedDescription)")
        }
        Defaults[.agentSetups][integration.rawValue] = install ? hookPath : nil
        return .done
    }

    /// Opens a panel on the integration's file: picking it grants NitNotch access to it.
    @MainActor
    private static func pick(_ integration: AgentIntegration) async -> URL? {
        let file = integration.file
        let level = NSWindow.Level(rawValue: NSWindow.Level.nitNotch.rawValue + 1)
        NSApp.activate(ignoringOtherApps: true)
        if FileManager.default.fileExists(atPath: file.path) || integration == .zsh {
            let panel = NSOpenPanel()
            panel.directoryURL = file.deletingLastPathComponent()
            panel.showsHiddenFiles = true
            panel.canChooseDirectories = false
            panel.allowsMultipleSelection = false
            panel.prompt = "Allow"
            panel.message = "Select \(file.lastPathComponent) so NitNotch can add its hook for \(integration.title)."
            panel.level = level
            let response = await withCheckedContinuation { continuation in
                panel.begin { continuation.resume(returning: $0) }
                panel.orderFrontRegardless()
            }
            guard response == .OK, let url = panel.url, url.lastPathComponent == file.lastPathComponent else { return nil }
            return url
        }
        // No file yet: create it where the tool expects it
        let panel = NSSavePanel()
        panel.directoryURL = file.deletingLastPathComponent()
        panel.nameFieldStringValue = file.lastPathComponent
        panel.showsHiddenFiles = true
        panel.prompt = "Create"
        panel.message = "NitNotch will create \(file.lastPathComponent) with its hook for \(integration.title)."
        panel.level = level
        let response = await withCheckedContinuation { continuation in
            panel.begin { continuation.resume(returning: $0) }
            panel.orderFrontRegardless()
        }
        return response == .OK ? panel.url : nil
    }

    /// Set up with this copy of the app, set up with a copy that has since moved, or not at all.
    enum Status { case connected, stale, off }

    static func status(_ integration: AgentIntegration) -> Status {
        guard let path = Defaults[.agentSetups][integration.rawValue] else { return .off }
        return path == hookPath ? .connected : .stale
    }
}
