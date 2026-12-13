//
//  OnboardingFinishView.swift
//  NitNotch
//
//  Created by Alexander on 2025-06-23.
//  Rewritten for NitNotch.
//

import SwiftUI

struct OnboardingFinishView: View {
    let onFinish: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        OnboardingPage(
            eyebrow: "Ready",
            title: "Put a record on.",
            message: "Hover over the notch to open it. Play something and the notch takes on the cover's colours.",
            action: "Done",
            onAction: onFinish
        ) {
            VStack(alignment: .leading, spacing: NitTheme.Space.m) {
                tip("hand.draw", "Two-finger swipe on the closed notch skips tracks; long-press loves a song.")
                tip("text.quote", "Lyrics can sit beside or under the notch. Settings → Music.")
                tip("heart", "Connect Spotify in Settings → Music to save to Liked Songs.")
                Button("Open Settings", action: onOpenSettings)
                    .buttonStyle(.link)
                    .padding(.top, NitTheme.Space.xs)
            }
        }
    }

    private func tip(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: NitTheme.Space.m) {
            Image(systemName: symbol)
                .foregroundStyle(NitTheme.coral)
                .frame(width: 20)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(NitTheme.moon.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview {
    OnboardingFinishView(onFinish: {}, onOpenSettings: {})
        .frame(width: 420, height: 600)
        .background(NitTheme.ink)
        .preferredColorScheme(.dark)
}
