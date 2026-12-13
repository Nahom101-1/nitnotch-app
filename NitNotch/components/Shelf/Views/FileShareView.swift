//
//  FileShareView.swift
//  NitNotch
//
//  Created by Alexander on 2025-09-24.
//

import AppKit
import Defaults
import SwiftUI
import UniformTypeIdentifiers

struct FileShareView: View {
    @EnvironmentObject private var vm: NotchViewModel
    @StateObject private var quickShare = QuickShareService.shared
    @Default(.quickShareProvider) var quickShareProvider: String

    @State private var hostView: NSView?
    @State private var interactionNonce: UUID = .init()
    @State private var isProcessing = false
    @State private var isHovering = false
    
    private var selectedProvider: QuickShareProvider {
        quickShare.availableProviders.first(where: { $0.id == quickShareProvider }) ?? QuickShareProvider(id: "System Share Menu", imageData: nil, supportsRawText: true)
    }

    var body: some View {
        dropArea
            .background(NSViewHost(view: $hostView))
            .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data, .image], isTargeted: $vm.dropZoneTargeting) { providers in
                interactionNonce = .init()
                vm.dropEvent = true
                Task { await handleDrop(providers) }
                return true
            }
            .onTapGesture {
                Task {
                    await handleClick()
                }
            }
    }

    /// What the drop zone is doing, when it's doing something.
    private var busyLabel: String? {
        if quickShare.isPickerOpen { return "Choosing…" }
        if isProcessing { return "Sharing…" }
        return nil
    }

    /// A dashed target beside the cards: drop a card or a file on it to send it.
    private var dropArea: some View {
        let ink = MusicManager.shared.ink
        let active = vm.dropZoneTargeting || isHovering
        return ZStack {
            RoundedRectangle(cornerRadius: TrayCard.radius, style: .continuous)
                .fill(active ? ink.accent.opacity(0.14) : ink.surface.opacity(0.4))
                .overlay(
                    RoundedRectangle(cornerRadius: TrayCard.radius, style: .continuous)
                        .strokeBorder(active ? ink.accent : ink.secondaryText.opacity(0.4),
                                      style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                )
            VStack(spacing: 5) {
                Image(systemName: busyLabel == nil ? (selectedProvider.id == "AirDrop" ? "dot.radiowaves.up.forward" : "square.and.arrow.up") : "ellipsis")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(active ? ink.accent : ink.secondaryText)
                    .offset(y: vm.dropZoneTargeting ? 2 : 0)
                    .contentTransition(.symbolEffect(.replace))
                // While busy the words change; nothing is drawn on top of them
                Text(busyLabel ?? (selectedProvider.id == "AirDrop" ? "AirDrop" : "Share"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ink.primaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Text(busyLabel == nil ? "drop or click" : "one moment")
                    .font(NitTheme.mono(8))
                    .foregroundStyle(ink.secondaryText)
            }
            .padding(6)
            .animation(NitMotion.quick, value: vm.dropZoneTargeting)
            .animation(NitMotion.quick, value: busyLabel)
        }
        .contentShape(RoundedRectangle(cornerRadius: TrayCard.radius))
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: active)
    }

    // MARK: - Actions

    private func handleDrop(_ providers: [NSItemProvider]) async {
        isProcessing = true
        defer { isProcessing = false }
        await quickShare.shareDroppedFiles(providers, using: selectedProvider, from: hostView)
    }
    
    private func handleClick() async {
        await quickShare.showFilePicker(for: selectedProvider, from: hostView)
    }
}

// MARK: - Host NSView extractor for anchoring share sheet

private struct NSViewHost: NSViewRepresentable {
    @Binding var view: NSView?
    
    func makeNSView(context: Context) -> NSView {
        let v = NSView(frame: .zero)
        DispatchQueue.main.async { self.view = v }
        return v
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { self.view = nsView }
    }
}
