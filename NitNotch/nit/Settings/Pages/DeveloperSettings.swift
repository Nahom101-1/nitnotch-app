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
    @State private var message: String?
    @State private var working = false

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

            if let message {
                Section {
                    Text(message).foregroundStyle(.secondary)
                }
            }
        }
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
