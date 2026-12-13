//
//  AboutSettings.swift
//  NitNotch
//
//  Version, source, and the licences that ship inside the app (GPL-3.0 requires both
//  the notice and a way to read the licence).
//

import Defaults
import SwiftUI

struct AboutSettings: View {
    @State private var showBuildNumber = false
    @State private var shownLicence: LicenceFile?

    var body: some View {
        SettingsPage(title: "NitNotch", symbol: "info",
                     subtitle: "A record player that lives in your notch.", tint: .indigo) {
            Section {
                HStack {
                    Text("Version")
                    Spacer()
                    if showBuildNumber {
                        Text("(\(Bundle.main.buildVersionNumber ?? ""))")
                            .foregroundStyle(.secondary)
                    }
                    Text(Bundle.main.releaseVersionNumber ?? "unknown")
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(NitMotion.quick) { showBuildNumber.toggle() } }
                HStack {
                    Text("Source code")
                    Spacer()
                    Button {
                        NSWorkspace.shared.open(URL(string: "https://github.com/Nahom101-1/nitnotch")!)
                    } label: {
                        Label {
                            Text("GitHub")
                        } icon: {
                            Image("Github").resizable().aspectRatio(contentMode: .fit).frame(width: 14)
                        }
                    }
                    .nitGlassButton()
                }
                HStack {
                    Text("Feedback")
                    Spacer()
                    Button("Send Feedback…") { FeedbackWindowController.shared.show() }
                        .nitGlassButton()
                }
            }

            if Metrics.shared.isAvailable {
                Section {
                    Defaults.Toggle("Share anonymous usage", key: .shareUsage)
                    UsageDetails()
                } header: {
                    Text("Privacy")
                }
            }

            Section {
                Text("NitNotch is free software: you can redistribute and modify it under the GNU General Public License, version 3. It comes with no warranty.")
                    .fixedSize(horizontal: false, vertical: true)
                Text("Modified from Boring Notch by TheBoredTeam and its contributors.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("GPL-3.0 Licence") { shownLicence = .gpl }
                    Button("Notice") { shownLicence = .notice }
                    Button("Third-Party Notices") { shownLicence = .thirdParty }
                }
                .nitGlassButton()
            } header: {
                Text("Licence")
            }
        }
        .navigationTitle("About")
        .sheet(item: $shownLicence) { LicenceSheet(file: $0) }
    }
}

enum LicenceFile: String, Identifiable {
    case gpl = "LICENSE"
    case notice = "NOTICE"
    case thirdParty = "THIRD_PARTY_LICENSES"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gpl: "GNU General Public License v3"
        case .notice: "Notice"
        case .thirdParty: "Third-Party Notices"
        }
    }

    /// The text bundled with the app, or nil if the build left it out.
    var text: String? {
        Bundle.main.url(forResource: rawValue, withExtension: nil)
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    }
}

private struct LicenceSheet: View {
    let file: LicenceFile
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(file.title).font(.headline)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding()
            Divider()
            ScrollView {
                Text(file.text ?? "The licence text is missing from this build. It is published with the source code.")
                    .font(NitTheme.mono(NitTheme.Size.data))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
        }
        .frame(width: 560, height: 520)
    }
}
