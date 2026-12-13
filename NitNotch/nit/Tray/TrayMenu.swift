//
//  TrayMenu.swift
//  NitNotch
//
//  The right-click menu on Tray cards. It acts on the selection when the clicked card is
//  part of it, otherwise on that card alone.
//

import AppKit

@MainActor
enum TrayMenu {
    static func build(for targets: [ShelfItem]) -> NSMenu {
        let menu = NSMenu()
        let files = targets.compactMap { ShelfStateViewModel.shared.resolveFileURL(for: $0) }
        let links: [URL] = targets.compactMap { if case .link(let url) = $0.kind { return url } else { return nil } }
        let openable = files + links

        menu.addItem(item("Quick Look") { TrayQuickLook.shared.show(targets) })
        if !openable.isEmpty {
            menu.addItem(item(openable.count == 1 ? "Open" : "Open \(openable.count) Items") { open(openable) })
            if let first = openable.first {
                let apps = NSWorkspace.shared.urlsForApplications(toOpen: first)
                if !apps.isEmpty {
                    let submenu = NSMenu()
                    for app in apps.prefix(12) {
                        let entry = item(FileManager.default.displayName(atPath: app.path)
                            .replacingOccurrences(of: ".app", with: "")) { open(openable, with: app) }
                        let icon = NSWorkspace.shared.icon(forFile: app.path)
                        icon.size = NSSize(width: 16, height: 16)
                        entry.image = icon
                        submenu.addItem(entry)
                    }
                    let openWith = NSMenuItem(title: "Open With", action: nil, keyEquivalent: "")
                    openWith.submenu = submenu
                    menu.addItem(openWith)
                }
            }
        }
        if !files.isEmpty {
            menu.addItem(item("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(files) })
        }
        menu.addItem(.separator())
        if targets.count == 1, let only = targets.first {
            menu.addItem(item("Copy") { TrayActions.copy(only) })
        } else {
            menu.addItem(item("Copy \(targets.count) Items") { copyAll(targets) })
        }
        if !files.isEmpty {
            menu.addItem(item(files.count == 1 ? "Copy Path" : "Copy Paths") {
                TrayActions.copyText(files.map(\.path).joined(separator: "\n"))
            })
        }
        menu.addItem(item("Share…") { TrayActions.share(targets) })
        menu.addItem(.separator())
        let allPinned = targets.allSatisfy(\.pinned)
        menu.addItem(item(allPinned ? "Unpin" : "Pin") {
            targets.forEach { ShelfStateViewModel.shared.setPinned($0, !allPinned) }
        })
        menu.addItem(item(targets.count == 1 ? "Remove" : "Remove \(targets.count) Items") {
            targets.forEach { ShelfStateViewModel.shared.remove($0) }
            TraySelection.shared.clear()
        })
        return menu
    }

    private static func item(_ title: String, _ action: @escaping @MainActor () -> Void) -> NSMenuItem {
        ClosureMenuItem(title: title, action: action)
    }

    private static func open(_ urls: [URL], with app: URL? = nil) {
        let files = urls.filter(\.isFileURL)
        let accessing = files.filter { $0.startAccessingSecurityScopedResource() }
        let done: @Sendable (NSRunningApplication?, Error?) -> Void = { _, _ in
            DispatchQueue.main.async { accessing.forEach { $0.stopAccessingSecurityScopedResource() } }
        }
        if let app {
            NSWorkspace.shared.open(urls, withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration(),
                                    completionHandler: done)
        } else {
            urls.forEach { NSWorkspace.shared.open($0) }
            done(nil, nil)
        }
    }

    private static func copyAll(_ targets: [ShelfItem]) {
        let pasteboard = NSPasteboard.general
        let objects: [NSPasteboardWriting] = targets.compactMap { item in
            switch item.kind {
            case .file: return ShelfStateViewModel.shared.resolveFileURL(for: item).map { $0 as NSURL }
            case .link(let url): return url as NSURL
            case .text(let string): return string as NSString
            }
        }
        guard !objects.isEmpty else { return }
        pasteboard.clearContents()
        pasteboard.writeObjects(objects)
        ClipboardWatcher.shared.noteOwnCopy()
    }
}

/// An NSMenuItem that runs a closure.
final class ClosureMenuItem: NSMenuItem {
    private let run: @MainActor () -> Void

    init(title: String, action: @escaping @MainActor () -> Void) {
        run = action
        super.init(title: title, action: #selector(runAction), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func runAction() {
        MainActor.assumeIsolated { run() }
    }
}
