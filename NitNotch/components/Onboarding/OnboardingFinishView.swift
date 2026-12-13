//
//  OnboardingFinishView.swift
//  NitNotch
//
//  The last onboarding page: a few tips, and what NitNotch fitted to this Mac.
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
                tip(fittedSymbol, fittedText)
                Button("Open Settings", action: onOpenSettings)
                    .buttonStyle(.link)
                    .padding(.top, NitTheme.Space.xs)
            }
        }
    }

    /// What NitNotch drew on this Mac's own screen (notch, its own notch, or a floating
    /// pill); onboarding may be showing on an external display.
    private var fittedKind: NotchGeometry.Kind {
        let builtIn = NSScreen.screens.first { $0.displayID.map { CGDisplayIsBuiltin($0) != 0 } ?? false }
        return notchGeometry(screenUUID: builtIn?.displayUUID).kind
    }

    private var fittedSymbol: String {
        fittedKind == .pill ? "capsule" : "macbook"
    }

    private var fittedText: String {
        switch fittedKind {
        case .hardwareNotch: "NitNotch grows out of your MacBook's notch."
        case .matchedNotch: "Your screen has no notch, so NitNotch added one. Change it in Settings → Look."
        case .pill: "On your Mac NitNotch floats as a pill around the camera. Change it in Settings → Look."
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
