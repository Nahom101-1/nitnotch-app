//
//  ShelfView.swift
//  NitNotch
//
//  Created by Alexander on 2025-09-24.
//  NitNotch: the Tray. Everything recent in one timeline: screenshots, what you copied,
//  and files you dropped on the notch. Click a card to copy it, drag it out, hover to
//  pin, share or remove it.
//

import AppKit
import SwiftUI

struct ShelfView: View {
    @EnvironmentObject var vm: NotchViewModel
    @StateObject var tvm = ShelfStateViewModel.shared
    @StateObject var selection = ShelfSelectionModel.shared
    @StateObject private var quickLookService = QuickLookService()
    @ObservedObject private var music = MusicManager.shared
    @State private var filter: TrayFilter = .all
    @State private var search = ""
    @State private var searching = false
    @State private var window: NSWindow?
    @FocusState private var searchFocused: Bool
    @State private var previousApp: NSRunningApplication?

    var body: some View {
        VStack(alignment: .leading, spacing: NitTheme.Space.s) {
            header
            HStack(alignment: .top, spacing: NitTheme.Space.m) {
                panel
                    .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: $vm.dragDetectorTargeting) { providers in
                        handleDrop(providers: providers)
                    }
                FileShareView()
                    .frame(width: 92, height: TrayCard.side)
                    .environmentObject(vm)
            }
        }
        .padding(.top, NitTheme.Space.xs)
        .background(WindowReader(window: $window))
        .onDisappear { if searching { endSearch() } }
        // Bind Quick Look to the selection
        .onChange(of: selection.selectedIDs) {
            updateQuickLookSelection()
        }
        .onChange(of: availableFilters) {
            if !availableFilters.contains(filter) { filter = .all }
        }
        .quickLookPresenter(using: quickLookService)
    }

    // MARK: - Header

    /// Only the filters that have something in them; "All" always.
    private var availableFilters: [TrayFilter] {
        TrayFilter.allCases.filter { $0 == .all || tvm.items.contains(where: $0.matches) }
    }

    private var header: some View {
        let ink = music.ink
        return HStack(spacing: NitTheme.Space.xs) {
            ForEach(availableFilters) { option in
                Button { filter = option } label: {
                    Text(option.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(filter == option ? ink.primaryText : ink.secondaryText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(filter == option ? ink.surface : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            searchField(ink: ink)
            if tvm.items.contains(where: { !$0.pinned }) {
                Button {
                    selection.clear()
                    tvm.clearUnpinned()
                } label: {
                    Label("Clear", systemImage: "xmark.circle")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(ink.secondaryText)
                }
                .buttonStyle(.plain)
                .help("Remove everything that isn't pinned")
            }
        }
        .animation(NitMotion.quick, value: availableFilters)
        .animation(NitMotion.quick, value: searching)
    }

    /// A magnifier that opens into a field. Only while it's open may the notch take the keyboard.
    @ViewBuilder
    private func searchField(ink: CoverPalette) -> some View {
        if searching {
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass").font(.system(size: 10, weight: .semibold))
                TextField("Search", text: $search)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .frame(width: 120)
                    .focused($searchFocused)
                    .onSubmit { if let first = TrayRules.ordered(tvm.items, filter: filter, search: search).first { TrayActions.copy(first) } }
                Button { endSearch() } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 10)) }
                    .buttonStyle(.plain)
            }
            .foregroundStyle(ink.secondaryText)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Capsule().fill(ink.surface))
            .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .trailing)))
        } else if tvm.items.count > 1 {
            Button { beginSearch() } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ink.secondaryText)
                    .padding(4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Search the Tray")
        }
    }

    private func beginSearch() {
        previousApp = NSWorkspace.shared.frontmostApplication
        NotchWindow.acceptsKeyboard = true
        searching = true
        window?.makeKey()
        DispatchQueue.main.async { searchFocused = true }
    }

    private func endSearch() {
        search = ""
        searching = false
        searchFocused = false
        NotchWindow.acceptsKeyboard = false
        // resignKey alone leaves the panel key; give the keyboard back to where it was
        if window?.isKeyWindow == true {
            window?.orderFront(nil)
            previousApp?.activate()
        }
        previousApp = nil
    }

    // MARK: - Cards

    private var panel: some View {
        content
            .frame(maxWidth: .infinity, minHeight: TrayCard.side + 30, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { selection.clear() }
    }

    @ViewBuilder
    private var content: some View {
        let shown = TrayRules.ordered(tvm.items, filter: filter, search: search)
        if shown.isEmpty && !search.isEmpty {
            Text("Nothing matches \u{201C}\(search)\u{201D}.")
                .font(.system(size: 12))
                .foregroundStyle(music.ink.secondaryText)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else if shown.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(vm.dragDetectorTargeting ? "Let go to keep it here." : "Nothing here yet.")
                    .font(NitTheme.titleSerif(NitTheme.Size.heading))
                    .foregroundStyle(music.ink.primaryText)
                Text("Copy something, take a screenshot, or drop a file on the notch.")
                    .font(.system(size: 12))
                    .foregroundStyle(music.ink.secondaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 10) {
                    ForEach(shown) { item in
                        ShelfItemView(item: item)
                            .environmentObject(quickLookService)
                            .transition(.opacity.combined(with: .scale(scale: 0.92)))
                    }
                }
                .animation(NitMotion.morph, value: shown.map(\.id))
            }
            .scrollIndicators(.never)
            .onAppear { ShelfStateViewModel.shared.cleanupInvalidItems() }
        }
    }

    // MARK: - Drops and Quick Look

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard !selection.isDragging else { return false }
        vm.dropEvent = true
        ShelfStateViewModel.shared.load(providers)
        return true
    }

    private func updateQuickLookSelection() {
        guard quickLookService.isQuickLookOpen && !selection.selectedIDs.isEmpty else { return }
        let urls: [URL] = selection.selectedItems(in: tvm.items).compactMap { item in
            if let fileURL = item.fileURL { return fileURL }
            if case .link(let url) = item.kind { return url }
            return nil
        }
        if !urls.isEmpty { quickLookService.updateSelection(urls: urls) }
    }
}

/// The window a view is in, for the few things SwiftUI can't do (making it key).
private struct WindowReader: NSViewRepresentable {
    @Binding var window: NSWindow?

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { window = view.window }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        if window !== view.window { DispatchQueue.main.async { window = view.window } }
    }
}
