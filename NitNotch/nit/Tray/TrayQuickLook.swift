//
//  TrayQuickLook.swift
//  NitNotch
//
//  Quick Look for Tray cards: the system preview panel, fed the selected files and links.
//

import AppKit
import Quartz

@MainActor
final class TrayQuickLook: NSObject, QLPreviewPanelDataSource {
    static let shared = TrayQuickLook()

    private var urls: [URL] = []
    private var accessing: [URL] = []

    func show(_ items: [ShelfItem]) {
        stopAccessing()
        urls = items.compactMap { item in
            switch item.kind {
            case .file: return ShelfStateViewModel.shared.resolveFileURL(for: item)
            case .link(let url): return url
            case .text: return nil
            }
        }
        accessing = urls.filter { $0.isFileURL && $0.startAccessingSecurityScopedResource() }
        guard !urls.isEmpty, let panel = QLPreviewPanel.shared() else { return }
        NSApp.activate(ignoringOtherApps: true)
        panel.dataSource = self
        panel.reloadData()
        panel.currentPreviewItemIndex = 0
        panel.makeKeyAndOrderFront(nil)
    }

    private func stopAccessing() {
        accessing.forEach { $0.stopAccessingSecurityScopedResource() }
        accessing = []
    }

    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated { urls.count }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        MainActor.assumeIsolated { urls[index] as NSURL }
    }
}
