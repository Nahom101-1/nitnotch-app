//
//  ShelfSettings.swift
//  NitNotch
//

import Defaults
import SwiftUI

struct ShelfSettings: View {
    @Default(.quickShareProvider) var quickShareProvider
    @Default(.expandedDragDetection) var expandedDragDetection
    @StateObject private var quickShareService = QuickShareService.shared

    var body: some View {
        SettingsPage(title: "Shelf", symbol: "tray.full.fill",
                     subtitle: "Drop files on the notch to keep or share them.", tint: .blue) {
            Section {
                Defaults.Toggle("Enable shelf", key: .showShelf)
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
                    Defaults.Toggle("Open the shelf when it has items", key: .openShelfByDefault)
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

    @ViewBuilder
    private func providerIcon(_ provider: QuickShareProvider) -> some View {
        if let data = provider.imageData, let image = NSImage(data: data) {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
        } else {
            Image(systemName: "square.and.arrow.up")
        }
    }
}
