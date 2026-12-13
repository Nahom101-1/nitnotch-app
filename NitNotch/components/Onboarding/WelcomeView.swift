//
//  WelcomeView.swift
//  NitNotch
//
//  The first screen: the mark, the name and what the app is for.
//

import SwiftUI

struct WelcomeView: View {
    var onGetStarted: () -> Void
    @State private var appeared = false

    var body: some View {
        VStack(spacing: NitTheme.Space.l) {
            Spacer()
            Image("AppMark")
                .resizable()
                .frame(width: 128, height: 128)
                .offset(y: appeared ? 0 : -24)
                .opacity(appeared ? 1 : 0)
            VStack(spacing: NitTheme.Space.s) {
                Text("NitNotch")
                    .font(NitTheme.titleSerif(44))
                    .foregroundStyle(NitTheme.moon)
                Text("A record player that lives in your notch.")
                    .font(.system(size: NitTheme.Size.body))
                    .foregroundStyle(NitTheme.moon.opacity(0.6))
            }
            .opacity(appeared ? 1 : 0)
            Spacer()
            if LicenceStore.shared.config.isConfigured {
                Text("Free for \(LicenceStore.trialDays) days, then \(LicenceStore.shared.config.price). No card needed to try it.")
                    .font(.system(size: 11))
                    .foregroundStyle(NitTheme.moon.opacity(0.5))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 36)
            }
            Button(action: onGetStarted) {
                Text("Get Started")
                    .font(.system(size: NitTheme.Size.body, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .padding(.horizontal, 36)
            .padding(.bottom, 32)
        }
        .onAppear {
            withAnimation(NitMotion.open.delay(0.15)) { appeared = true }
        }
    }
}

#Preview {
    WelcomeView {}
        .frame(width: 420, height: 600)
        .background(NitTheme.ink)
}
