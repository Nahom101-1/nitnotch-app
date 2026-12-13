//
//  DeveloperSettings.swift
//  NitNotch
//
//  Features for people who work in a terminal, each off until turned on: agents that
//  finish or need you, long commands, and CI runs.
//

import Defaults
import SwiftUI

struct DeveloperSettings: View {
    @Default(.agentAlerts) private var agentAlerts
    @Default(.terminalAlerts) private var terminalAlerts
    @Default(.terminalMinSeconds) private var terminalMinSeconds
    @Default(.agentSetups) private var agentSetups
    @Default(.agentLastSeen) private var agentLastSeen
    @Default(.githubAlerts) private var githubAlerts
    @Default(.githubRepos) private var githubRepos
    @ObservedObject private var github = GitHubActionsWatcher.shared
    @State private var message: String?
    @State private var working = false
    @State private var tokenField = ""
    @State private var repoField = ""

    var body: some View {
        SettingsPage(title: "Developer", symbol: "terminal",
                     subtitle: "The notch tells you when an agent or a command needs you.", tint: .gray) {
            Section {
                Toggle(isOn: $agentAlerts) {
                    Text("Claude Code and Codex")
                    Text("When an agent is done or waiting for you, the notch says so. Click it to jump to that terminal. Nothing shows if you're already there.")
                }
                if agentAlerts {
                    integrationRow(.claude, seenKey: "claude")
                    integrationRow(.codex, seenKey: "codex")
                }
            } footer: {
                if agentAlerts {
                    Text("Codex only reports when it's done; it has no signal for waiting on you.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            Section {
                Toggle(isOn: $terminalAlerts) {
                    Text("Long terminal commands")
                    Text("When a command that ran a while finishes, the notch says whether it worked and how long it took.")
                }
                if terminalAlerts {
                    integrationRow(.zsh, seenKey: "terminal")
                    Stepper(value: $terminalMinSeconds, in: 5...600, step: 5) {
                        LabeledContent("Only commands longer than", value: "\(terminalMinSeconds) s")
                    }
                }
            }

            Section {
                Toggle(isOn: $githubAlerts) {
                    Text("GitHub Actions")
                    Text("When a CI run in one of your repos finishes, the notch says whether it passed. Click to open the run.")
                }
                if githubAlerts {
                    HStack {
                        SecureField("Token", text: $tokenField, prompt: Text(github.hasToken ? "Saved in the Keychain" : "Paste a GitHub token"))
                            .textFieldStyle(.roundedBorder)
                        Button("Save") {
                            github.token = tokenField.trimmingCharacters(in: .whitespacesAndNewlines)
                            tokenField = ""
                        }
                        .disabled(tokenField.trimmingCharacters(in: .whitespaces).isEmpty)
                        if github.hasToken {
                            Button("Forget") { github.token = nil }
                        }
                    }
                    ForEach(githubRepos, id: \.self) { repo in
                        HStack {
                            Text(repo).font(NitTheme.mono(NitTheme.Size.data))
                            Spacer()
                            Button("Remove") { githubRepos.removeAll { $0 == repo } }
                                .buttonStyle(.link)
                        }
                    }
                    HStack {
                        TextField("Repo", text: $repoField, prompt: Text("owner/repo"))
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(addRepo)
                        Button("Add", action: addRepo)
                            .disabled(!Self.isRepo(repoField))
                    }
                    if let problem = github.problem {
                        Text(problem).font(.caption).foregroundStyle(.orange)
                    } else if let lastCheck = github.lastCheck {
                        Text("Checked \(lastCheck.formatted(.relative(presentation: .named)))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } footer: {
                if githubAlerts {
                    Text("Use a fine-grained token with read-only Actions access to those repos. It stays in your Keychain and is only sent to GitHub.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            if let message {
                Section {
                    Text(message).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func addRepo() {
        let repo = repoField.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isRepo(repo), !githubRepos.contains(repo) else { return }
        githubRepos.append(repo)
        repoField = ""
    }

    /// "owner/name", the way GitHub writes it.
    static func isRepo(_ text: String) -> Bool {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: "/")
        return parts.count == 2 && parts.allSatisfy { !$0.isEmpty && !$0.contains(" ") }
    }

    @ViewBuilder
    private func integrationRow(_ integration: AgentIntegration, seenKey: String) -> some View {
        let status = AgentSetup.status(integration)
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(integration.title)
                Text(statusText(status, seen: agentLastSeen[seenKey]))
                    .font(.caption)
                    .foregroundStyle(status == .stale ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            }
            Spacer()
            if status != .off {
                Button("Remove") { run(integration, install: false) }
                    .disabled(working)
            }
            Button(status == .connected ? "Set Up Again" : "Set Up…") { run(integration, install: true) }
                .disabled(working)
        }
    }

    private func statusText(_ status: AgentSetup.Status, seen: Date?) -> String {
        switch status {
        case .off: return "Not set up"
        case .stale: return "NitNotch moved since setup. Set it up again."
        case .connected:
            guard let seen else { return "Set up · waiting for the first event" }
            return "Connected · last heard \(seen.formatted(.relative(presentation: .named)))"
        }
    }

    private func run(_ integration: AgentIntegration, install: Bool) {
        working = true
        Task {
            let outcome = await AgentSetup.apply(integration, install: install)
            working = false
            switch outcome {
            case .done:
                message = install
                    ? "\(integration.title) is connected. New \(integration == .zsh ? "terminal windows" : "sessions") will report to the notch."
                    : "NitNotch's hook was removed from \(integration.title)."
            case .cancelled:
                message = nil
            case .codexHasNotify:
                message = "Codex already runs another notify program, so NitNotch didn't replace it. To use NitNotch instead, set in ~/.codex/config.toml: notify = [\"/bin/sh\", \"\(AgentSetup.hookPath ?? "")\", \"codex\"]"
            case .failed(let reason):
                message = reason
            }
        }
    }
}
