//
//  ShelfItemView.swift
//  NitNotch
//
//  Created by Alexander on 2025-09-24.
//

import SwiftUI
import AppKit

struct ShelfView: View {
    @EnvironmentObject var vm: NotchViewModel
    @StateObject var tvm = ShelfStateViewModel.shared
    @StateObject var selection = ShelfSelectionModel.shared
    @StateObject private var quickLookService = QuickLookService()
    private let spacing: CGFloat = 8

    var body: some View {
        HStack(spacing: 14) {
            masthead
            panel
                .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: $vm.dragDetectorTargeting) { providers in
                    handleDrop(providers: providers)
                }
            FileShareView()
                .frame(width: 112)
                .environmentObject(vm)
        }
        // Bind Quick Look to shelf selection
        .onChange(of: selection.selectedIDs) {
            updateQuickLookSelection()
        }
        .quickLookPresenter(using: quickLookService)
    }
    
    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard !selection.isDragging else { return false }
        vm.dropEvent = true
        ShelfStateViewModel.shared.load(providers)
        return true
    }
    
    private func updateQuickLookSelection() {
        guard quickLookService.isQuickLookOpen && !selection.selectedIDs.isEmpty else { return }
        
        let selectedItems = selection.selectedItems(in: tvm.items)
        let urls: [URL] = selectedItems.compactMap { item in
            if let fileURL = item.fileURL {
                return fileURL
            }
            if case .link(let url) = item.kind {
                return url
            }
            return nil
        }
        
        if !urls.isEmpty {
            quickLookService.updateSelection(urls: urls)
        }
    }

    /// Riso masthead: overprinted title, counts, caption and the clear action.
    private var masthead: some View {
        VStack(alignment: .leading, spacing: 6) {
            RisoTitle(text: "SHELF", size: 44)
            RisoSquiggle()
                .stroke(NitTheme.risoPink, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .frame(width: 128, height: 6)
            Text(tvm.items.count == 1 ? "1 item  ·  drag out to use" : "\(tvm.items.count) items  ·  drag out to use")
                .nitLabel(size: 8)
            Text("Stashed things wait here, printed like tickets until you need them.")
                .font(NitTheme.titleSerif(13))
                .foregroundStyle(.white.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !tvm.isEmpty {
                Button {
                    selection.clear()
                    tvm.removeAll()
                } label: {
                    Label("Clear shelf", systemImage: "arrow.counterclockwise")
                        .labelStyle(TrailingIconLabelStyle())
                        .nitLabel(NitTheme.ember, size: 8)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .frame(width: 150, alignment: .leading)
    }

    var panel: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transaction { transaction in
                transaction.animation = NitMotion.morph
            }
            .contentShape(Rectangle())
            .onTapGesture { selection.clear() }
    }

    var content: some View {
        Group {
            if tvm.isEmpty {
                Text("Nothing on the shelf yet. Drop files on the notch to stash them.")
                    .font(NitTheme.titleSerif(14))
                    .foregroundStyle(vm.dragDetectorTargeting ? NitTheme.risoPink : NitTheme.dim)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
            } else {
                ScrollView(.horizontal) {
                    // Tickets overlap slightly, like stubs fanned on a counter
                    HStack(spacing: -10) {
                        ForEach(Array(tvm.items.enumerated()), id: \.element.id) { index, item in
                            ShelfItemView(item: item, number: index + 1)
                                .environmentObject(quickLookService)
                                .zIndex(selection.isSelected(item.id) ? 1 : 0)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
                .scrollIndicators(.never)
                .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: $vm.dragDetectorTargeting) { providers in
                    handleDrop(providers: providers)
                }
            }
        }
        .onAppear {
            ShelfStateViewModel.shared.cleanupInvalidItems()
        }
    }
}

private struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.title
            configuration.icon
        }
    }
}
