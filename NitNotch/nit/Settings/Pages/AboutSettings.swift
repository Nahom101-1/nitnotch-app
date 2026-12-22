//
//  AboutSettings.swift
//  NitNotch
//
//  Version, feedback, privacy, and the licence and third-party notices that ship inside
//  the app, with a link to the source.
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
                Text("© 2026 Nahom Berhane Admasu")
                    .fixedSize(horizontal: false, vertical: true)
                Text("NitNotch is free software under the GNU General Public License v3. It includes open-source components, listed with their licences in the third-party notices.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Source Code") { NSWorkspace.shared.open(LicenceFile.sourceURL) }
                    Button("Licence") { shownLicence = .licence }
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
    case licence = "LICENSE"
    case notice = "NOTICE"
    case thirdParty = "THIRD_PARTY_LICENSES"

    static let sourceURL = URL(string: "https://github.com/Nahom101-1/nitnotch-app")!

    var id: String { rawValue }

    var title: String {
        switch self {
        case .licence: "Licence"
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
                Text(file.text ?? "The licence text is missing from this build.")
                    .font(NitTheme.mono(NitTheme.Size.data))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
        }
        .frame(width: 560, height: 520)
    }
}
