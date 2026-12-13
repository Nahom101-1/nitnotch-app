//
//  OnboardingView.swift
//  NitNotch
//
//  Created by Alexander on 2025-06-23.
//  Rewritten for NitNotch: welcome, music source, permissions in one place, done.
//

import SwiftUI

enum OnboardingStep {
    case welcome
    case musicPermission
    case permissions
    case usage
    case finished
}

struct OnboardingView: View {
    @State var step: OnboardingStep = .welcome
    let onFinish: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        ZStack {
            NitTheme.ink.ignoresSafeArea()
            switch step {
            case .welcome:
                WelcomeView { go(.musicPermission) }
                    .transition(NitMotion.contentTransition)
            case .musicPermission:
                MusicControllerSelectionView {
                    NotchCoordinator.shared.firstLaunch = false
                    go(.permissions)
                }
                .transition(NitMotion.contentTransition)
            case .permissions:
                // Builds without a metrics app ID have nothing to ask about
                PermissionsView { go(Metrics.shared.isAvailable ? .usage : .finished) }
                    .transition(NitMotion.contentTransition)
            case .usage:
                UsageConsentView { go(.finished) }
                    .transition(NitMotion.contentTransition)
            case .finished:
                OnboardingFinishView(onFinish: {
                    Metrics.shared.onboardingFinished()
                    onFinish()
                }, onOpenSettings: onOpenSettings)
                    .transition(NitMotion.contentTransition)
            }
        }
        .frame(width: 420, height: 600)
        .preferredColorScheme(.dark)
        .tint(NitTheme.coral)
    }

    private func go(_ next: OnboardingStep) {
        withAnimation(NitMotion.open) { step = next }
    }
}

/// A page of onboarding: serif title, a line of explanation, content, and one action.
struct OnboardingPage<Content: View>: View {
    let eyebrow: String
    let title: String
    let message: String
    let action: String
    let onAction: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: NitTheme.Space.l) {
            Text(eyebrow).nitLabel(NitTheme.coral)
            Text(title)
                .font(NitTheme.titleSerif(34))
                .foregroundStyle(NitTheme.moon)
                .fixedSize(horizontal: false, vertical: true)
            Text(message)
                .font(.system(size: NitTheme.Size.body))
                .foregroundStyle(NitTheme.moon.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
            content
                .frame(maxHeight: .infinity, alignment: .top)
            Button(action: onAction) {
                Text(action)
                    .font(.system(size: NitTheme.Size.body, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 36)
        .padding(.top, 56)
        .padding(.bottom, 32)
    }
}
