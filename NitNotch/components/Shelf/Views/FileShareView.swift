//
//  FileShareView.swift
//  NitNotch
//
//  The Tray's send target: a dashed tile beside the cards. Drop a card, a file or text on
//  it to send it, or click it to choose files, with the service chosen in Settings → Tray
//  (AirDrop by default) or the share menu.
//

import Defaults
import SwiftUI

struct FileShareView: View {
    @EnvironmentObject private var vm: NotchViewModel
    @ObservedObject private var share = ShareCenter.shared
    @ObservedObject private var music = MusicManager.shared
    @Default(.quickShareProvider) private var chosen
    /// The tile's own view, for the share menu to hang from.
    @State private var anchor: NSView?
    @State private var sending = false
    @State private var hovering = false

    private var target: ShareTarget { share.target(named: chosen) }
    private var isAirDrop: Bool { target.id == ShareTarget.airDropID }

    var body: some View {
        let ink = music.ink
        let active = vm.dropZoneTargeting || hovering
        ZStack {
            RoundedRectangle(cornerRadius: TrayCard.radius, style: .continuous)
                .fill(active ? ink.accent.opacity(0.14) : ink.surface.opacity(0.4))
                .overlay(
                    RoundedRectangle(cornerRadius: TrayCard.radius, style: .continuous)
                        .strokeBorder(active ? ink.accent : ink.secondaryText.opacity(0.4),
                                      style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                )
            VStack(spacing: 5) {
                Image(systemName: busyWord == nil ? (isAirDrop ? "dot.radiowaves.up.forward" : "square.and.arrow.up") : "ellipsis")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(active ? ink.accent : ink.secondaryText)
                    .offset(y: vm.dropZoneTargeting ? 2 : 0)
                    .contentTransition(.symbolEffect(.replace))
                Text(busyWord ?? (isAirDrop ? "AirDrop" : "Share"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ink.primaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Text(busyWord == nil ? "drop or click" : "one moment")
                    .font(NitTheme.mono(8))
                    .foregroundStyle(ink.secondaryText)
            }
            .padding(6)
            .animation(NitMotion.quick, value: vm.dropZoneTargeting)
            .animation(NitMotion.quick, value: busyWord)
        }
        .background(ViewGrabber(view: $anchor))
        .contentShape(RoundedRectangle(cornerRadius: TrayCard.radius))
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: active)
        .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data, .image], isTargeted: $vm.dropZoneTargeting) { providers in
            vm.dropEvent = true
            Task {
                sending = true
                await share.shareDroppedFiles(providers, using: target, from: anchor)
                sending = false
            }
            return true
        }
        .onTapGesture {
            Task { await share.showFilePicker(for: target, from: anchor) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isAirDrop ? "AirDrop: drop something here, or choose files" : "Share: drop something here, or choose files")
        .accessibilityAddTraits(.isButton)
    }

    /// While a file panel is up or a send is starting.
    private var busyWord: String? {
        if share.isPickerOpen { return "Choosing…" }
        return sending ? "Sending…" : nil
    }
}

/// Hands back the AppKit view behind a SwiftUI view.
private struct ViewGrabber: NSViewRepresentable {
    @Binding var view: NSView?

    func makeNSView(context: Context) -> NSView {
        let made = NSView()
        DispatchQueue.main.async { view = made }
        return made
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
