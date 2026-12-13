//
//  TrayCard.swift
//  NitNotch
//
//  One item in the Tray: a square preview on the notch's own surfaces, what it is, and
//  how long ago it arrived. Radius 12 sits concentric inside the open notch's 24 pt
//  corners at its 12 pt inset.
//

import SwiftUI

struct TrayCard: View {
    let item: ShelfItem
    let thumbnail: NSImage?
    let isSelected: Bool
    let isHovering: Bool
    /// A brief word after an action ("Copied", "No text found").
    let notice: String?

    @ObservedObject private var music = MusicManager.shared

    static let side: CGFloat = 84
    static let radius: CGFloat = 12

    var body: some View {
        let ink = music.ink
        VStack(alignment: .leading, spacing: 5) {
            preview(ink: ink)
                .frame(width: Self.side, height: Self.side)
                .background(ink.surface.opacity(0.9))
                .clipShape(RoundedRectangle(cornerRadius: Self.radius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
                        .strokeBorder(isSelected ? ink.accent : .white.opacity(isHovering ? 0.18 : 0.08),
                                      lineWidth: isSelected ? 2 : 1)
                }
                .overlay {
                    if let notice {
                        Text(notice)
                            .font(NitTheme.mono(NitTheme.Size.caption, medium: true))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(.black.opacity(0.75)))
                            .foregroundStyle(.white)
                            .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if item.pinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(4)
                            .background(Circle().fill(ink.accent))
                            .padding(5)
                    }
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ink.primaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(Self.age(of: item.addedAt))
                    .font(NitTheme.mono(9))
                    .foregroundStyle(ink.secondaryText)
            }
            .frame(width: Self.side, alignment: .leading)
        }
        .animation(NitMotion.quick, value: notice)
        .animation(NitMotion.quick, value: isSelected)
    }

    @ViewBuilder
    private func preview(ink: CoverPalette) -> some View {
        switch item.kind {
        case .text(let string):
            textPreview(string, smart: SmartText.detect(item), ink: ink)
        case .link(let url):
            VStack(spacing: 6) {
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(ink.accent)
                Text(url.host() ?? url.absoluteString)
                    .font(NitTheme.mono(9))
                    .foregroundStyle(ink.secondaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .padding(6)
        case .file:
            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: isImage ? .fill : .fit)
                    .padding(isImage ? 0 : 10)
            } else {
                Image(nsImage: item.icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .padding(14)
            }
        }
    }

    @ViewBuilder
    private func textPreview(_ string: String, smart: SmartText, ink: CoverPalette) -> some View {
        switch smart {
        case .color(let color):
            ZStack(alignment: .bottomLeading) {
                Color(nsColor: color)
                Text(string.trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(NitTheme.mono(9, medium: true))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(Capsule().fill(.black.opacity(0.45)))
                    .padding(6)
            }
        case .timestamp(let date):
            VStack(alignment: .leading, spacing: 3) {
                badge("Timestamp", ink: ink)
                Text(date.formatted(date: .abbreviated, time: .omitted))
                    .font(NitTheme.titleSerif(15))
                    .foregroundStyle(ink.primaryText)
                Text(date.formatted(date: .omitted, time: .shortened))
                    .font(NitTheme.mono(10))
                    .foregroundStyle(ink.secondaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(8)
        default:
            VStack(alignment: .leading, spacing: 4) {
                if let label = smart.badge { badge(label, ink: ink) }
                Text(string)
                    .font(smart.isMonospaced ? NitTheme.mono(9) : .system(size: 10.5))
                    .foregroundStyle(ink.primaryText)
                    .lineLimit(smart.badge == nil ? 6 : 5)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(8)
        }
    }

    private func badge(_ label: String, ink: CoverPalette) -> some View {
        Text(label.uppercased())
            .font(NitTheme.mono(7.5, medium: true))
            .foregroundStyle(ink.accent)
            .padding(.horizontal, 4).padding(.vertical, 1.5)
            .background(Capsule().fill(ink.accent.opacity(0.15)))
    }

    private var isImage: Bool {
        item.source == .screenshot || ["png", "jpg", "jpeg", "heic", "gif", "tiff", "webp"]
            .contains(item.fileURL?.pathExtension.lowercased() ?? "")
    }

    private var title: String {
        switch item.source {
        case .screenshot: return "Screenshot"
        case .copied:
            if case .file = item.kind { return isImage ? "Copied image" : item.displayName }
            return "Copied"
        case .dropped, .downloaded: return item.displayName
        }
    }

    /// "now", "4 min", "2 h", "3 d".
    nonisolated static func age(of date: Date, now: Date = Date()) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        switch seconds {
        case ..<60: return "now"
        case ..<3600: return "\(Int(seconds / 60)) min"
        case ..<86_400: return "\(Int(seconds / 3600)) h"
        default: return "\(Int(seconds / 86_400)) d"
        }
    }
}
