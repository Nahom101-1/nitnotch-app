//
//  UsageConsent.swift
//  NitNotch
//
//  Asking for anonymous usage data: an onboarding page and the same switch in About.
//  Both say exactly what is sent and what never is.
//

import Defaults
import SwiftUI

struct UsageConsentView: View {
    let onContinue: () -> Void
    @Default(.shareUsage) private var shareUsage

    var body: some View {
        OnboardingPage(
            eyebrow: "Help improve NitNotch",
            title: "Share how you use it?",
            message: "Once a day, an anonymous count of which parts of the notch you used. Off unless you turn it on.",
            action: "Continue",
            onAction: onContinue
        ) {
            VStack(alignment: .leading, spacing: NitTheme.Space.l) {
                Toggle("Share anonymous usage", isOn: $shareUsage)
                    .toggleStyle(.switch)
                    .font(.system(size: NitTheme.Size.body, weight: .semibold))
                    .foregroundStyle(NitTheme.moon)
                UsageDetails()
            }
        }
    }
}

/// What is and isn't sent, in plain words.
struct UsageDetails: View {
    var body: some View {
        VStack(alignment: .leading, spacing: NitTheme.Space.s) {
            line("checkmark", NitTheme.mint, "How often the notch opens and which tabs, shelf, clips and timer you use.")
            line("checkmark", NitTheme.mint, "Which settings are on, the app and macOS version, and crash types.")
            line("xmark", NitTheme.coral, "Never songs, files, clipboard, calendar events, your name or your IP.")
        }
    }

    private func line(_ symbol: String, _ tint: Color, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: NitTheme.Space.s) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 14)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview {
    UsageConsentView {}
        .frame(width: 420, height: 600)
        .background(NitTheme.ink)
        .preferredColorScheme(.dark)
}
