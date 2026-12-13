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
        if quickShare.isPickerOpen { return "choosing\nfiles…" }
        if isProcessing { return "sharing…" }
        return nil
    }

    /// The drop zone is a dashed stamp that inks itself blue on hover.
    private var dropArea: some View {
        let inked = vm.dropZoneTargeting || isHovering
        return ZStack {
            RoundedRectangle(cornerRadius: 14)
                .fill(inked ? NitTheme.risoBlue.opacity(0.16) : Color.white.opacity(0.02))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(
                            inked ? NitTheme.risoBlue : NitTheme.risoBlue.opacity(0.55),
                            style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [5, 4])
                        )
                )

            VStack(spacing: 8) {
                Image(systemName: busyLabel == nil ? "arrow.down" : "ellipsis")
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(NitTheme.risoBlue)
                    .offset(y: vm.dropZoneTargeting ? 3 : 0)
                    .contentTransition(.symbolEffect(.replace))
                // While busy the words change; nothing is drawn on top of them
                Text(busyLabel ?? "drop here\nto \(selectedProvider.id)")
                    .font(NitTheme.titleSerif(15))
                    .foregroundStyle(.white.opacity(inked || busyLabel != nil ? 0.95 : 0.75))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                Text(busyLabel == nil ? "or click to pick" : "one moment")
                    .nitLabel(NitTheme.risoBlue, size: 7.5)
            }
            .padding(10)
            .animation(NitTheme.openSpring, value: vm.dropZoneTargeting)
            .animation(NitMotion.quick, value: busyLabel)
        }
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: inked)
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
