//
//  ShelfSettings.swift
//  NitNotch
//

import Defaults
import SwiftUI

struct ShelfSettings: View {
    @Default(.quickShareProvider) var quickShareProvider
    @Default(.expandedDragDetection) var expandedDragDetection
    @Default(.trayScreenshots) var trayScreenshots
    @Default(.trayClearAfter) var trayClearAfter
    @Default(.trayExcludedApps) var trayExcludedApps
    @StateObject private var quickShareService = ShareCenter.shared
    @ObservedObject private var screenshots = FolderWatcher.screenshots
    @ObservedObject private var downloads = FolderWatcher.downloads
    @Default(.trayDownloads) var trayDownloads

    var body: some View {
        SettingsPage(title: "Tray", symbol: "tray.full.fill",
                     subtitle: "Screenshots, what you copy, and files you drop, in one place.", tint: .blue) {
            Section {
                Defaults.Toggle("Show the Tray", key: .showShelf)
                Defaults.Toggle("Keep new screenshots", key: .trayScreenshots)
                if trayScreenshots {
                    HStack {
                        Text(screenshots.folder.map { "Watching \($0.lastPathComponent)" } ?? "NitNotch needs to see your screenshots folder.")
                            .foregroundStyle(screenshots.hasAccess ? .secondary : .primary)
                        Spacer()
                        Button(screenshots.hasAccess ? "Change…" : "Allow Access…") { screenshots.requestAccess() }
                    }
                }
                Defaults.Toggle("Keep finished downloads", key: .trayDownloads)
                if trayDownloads {
                    HStack {
                        Text(downloads.folder.map { "Watching \($0.lastPathComponent)" } ?? "NitNotch needs to see your Downloads folder.")
                            .foregroundStyle(downloads.hasAccess ? .secondary : .primary)
                        Spacer()
                        Button(downloads.hasAccess ? "Change…" : "Allow Access…") { downloads.requestAccess() }
                    }
                }
                Defaults.Toggle("Keep what you copy", key: .trayClipboard)
                Toggle(isOn: Binding(get: { Defaults[.trayGlass] }, set: { Defaults[.trayGlass] = $0 })) {
                    Text("Glass background")
                    Text("See your desktop softly through the open Tray.")
                }
                Picker("Clear unpinned items", selection: $trayClearAfter) {
                    ForEach(TrayClearAfter.allCases) { Text($0.title).tag($0) }
                }
            } footer: {
                Text("Pinned items and files you drop stay until you remove them. Password managers' copies are never kept.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Share with", selection: $quickShareProvider) {
                    ForEach(quickShareService.availableProviders, id: \.id) { provider in
                        Label {
                            Text(provider.id)
                        } icon: {
                            providerIcon(provider)
                        }
                        .tag(provider.id)
                    }
                }
                .pickerStyle(.menu)
            } footer: {
                Text("Files dropped on the share button go to this service.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            MoreOptions("shelf") {
                Section {
                    Defaults.Toggle("Remember copied items after a restart", key: .trayRememberCopies)
                    LabeledContent("Never keep copies from") {
                        Menu(trayExcludedApps.isEmpty ? "No apps" : "\(trayExcludedApps.count) apps") {
                            ForEach(runningApps, id: \.self) { id in
                                Toggle(Self.appName(id), isOn: Binding(
                                    get: { trayExcludedApps.contains(id) },
                                    set: { on in
                                        if on { trayExcludedApps.append(id) } else { trayExcludedApps.removeAll { $0 == id } }
                                    }
                                ))
                            }
                        }
                        .fixedSize()
                    }
                    Defaults.Toggle("Open the Tray when it has items", key: .openShelfByDefault)
                    Defaults.Toggle("Bigger drop area", key: .expandedDragDetection)
                        .onChange(of: expandedDragDetection) {
                            NotificationCenter.default.post(name: .expandedDragDetectionChanged, object: nil)
                        }
                    Defaults.Toggle("Copy items when dragging out", key: .copyOnDrag)
                    Defaults.Toggle("Remove items after dragging out", key: .autoRemoveShelfItems)
                }
            }
        }
        .task { await quickShareService.discoverAvailableProviders() }
    }

    /// Excluded apps plus whatever is running now, by name.
    private var runningApps: [String] {
        let running = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap(\.bundleIdentifier)
        return Array(Set(running + trayExcludedApps)).sorted { Self.appName($0) < Self.appName($1) }
    }

    private static func appName(_ bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    @ViewBuilder
    private func providerIcon(_ provider: ShareTarget) -> some View {
        if let data = provider.imageData, let image = NSImage(data: data) {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
        } else {
            Image(systemName: "square.and.arrow.up")
        }
    }
}
