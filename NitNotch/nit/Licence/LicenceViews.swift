//
//  LicenceViews.swift
//  NitNotch
//
//  The Licence settings page and the card the open notch shows once the trial is over.
//

import SwiftUI

extension LicenceState {
    /// One line for Settings and the menu bar.
    var summary: String {
        switch self {
        case .unlocked: "Unlocked"
        case .trial(let days): days == 1 ? "Free trial · last day" : "Free trial · \(days) days left"
        case .licensed: "Licensed"
        case .expired(.trialOver): "Your free trial has ended"
        case .expired(.subscriptionEnded): "Your subscription has ended"
        case .expired(.checkOverdue): "Connect to the internet to confirm your licence"
        }
    }
}

struct LicenceSettings: View {
    @ObservedObject private var licence = LicenceStore.shared
    @State private var keyField = ""

    var body: some View {
        SettingsPage(title: "Licence", symbol: "key",
                     subtitle: "\(licence.config.price), with a \(LicenceStore.trialDays)-day free trial.", tint: .orange) {
            Section {
                HStack {
                    Text("Status")
                    Spacer()
                    Text(licence.state.summary)
                        .foregroundStyle(licence.isLocked ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                }
                if let masked = licence.maskedKey {
                    HStack {
                        Text("Key")
                        Spacer()
                        Text(masked).font(NitTheme.mono(NitTheme.Size.data)).foregroundStyle(.secondary)
                    }
                }
            }

            if licence.state != .licensed {
                Section {
                    HStack {
                        TextField("Licence key", text: $keyField, prompt: Text("Paste the key from your receipt"))
                            .textFieldStyle(.roundedBorder)
                            .font(NitTheme.mono(NitTheme.Size.data))
                            .onSubmit(activate)
                        Button("Activate", action: activate)
                            .disabled(keyField.trimmingCharacters(in: .whitespaces).isEmpty || licence.isWorking)
                    }
                    if licence.isWorking { ProgressView().controlSize(.small) }
                    if let error = licence.lastError {
                        Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    }
                    if licence.config.checkoutURL != nil {
                        Button("Subscribe — \(licence.config.price)") { licence.openCheckout() }
                            .nitGlassButton()
                    }
                } header: {
                    Text("Activate")
                } footer: {
                    Text("Your key arrives by email after you subscribe. It works on up to 3 Macs.")
                }
            }

            if licence.hasKey {
                Section {
                    if licence.config.portalURL != nil {
                        Button("Manage Subscription") { licence.openPortal() }
                    }
                    Button("Check Now") { Task { await licence.refresh() } }
                        .disabled(licence.isWorking)
                    Button("Deactivate This Mac", role: .destructive) { Task { await licence.deactivate() } }
                        .disabled(licence.isWorking)
                } header: {
                    Text("Subscription")
                } footer: {
                    Text("Deactivating frees this Mac's place so you can use the key on another one.")
                }
            }
        }
    }

    private func activate() {
        let key = keyField
        Task { if await licence.activate(key) { keyField = "" } }
    }
}

/// Shown in the open notch instead of its content once the trial is over.
struct PaywallCard: View {
    @ObservedObject private var licence = LicenceStore.shared

    var body: some View {
        HStack(spacing: NitTheme.Space.xl) {
            Image("AppMark")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: NitTheme.Space.s) {
                Text(licence.state.summary)
                    .font(NitTheme.titleSerif(NitTheme.Size.title))
                    .foregroundStyle(NitTheme.moon)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(detail)
                    .font(.system(size: NitTheme.Size.body))
                    .foregroundStyle(NitTheme.moon.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: NitTheme.Space.s) {
                    if licence.config.checkoutURL != nil, licence.state != .expired(.checkOverdue) {
                        Button("Subscribe — \(licence.config.price)") { licence.openCheckout() }
                            .buttonStyle(.borderedProminent)
                            .tint(NitTheme.coral)
                    }
                    Button(licence.state == .expired(.checkOverdue) ? "Check Now" : "Enter Key") {
                        if licence.state == .expired(.checkOverdue) {
                            Task { await licence.refresh() }
                        } else {
                            SettingsWindowController.shared.showWindow(page: .licence)
                        }
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.regular)
                .padding(.top, NitTheme.Space.xs)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, NitTheme.Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var detail: String {
        switch licence.state {
        case .expired(.checkOverdue):
            "NitNotch couldn't check your licence for two weeks."
        case .expired(.subscriptionEnded):
            "Renew to keep the record spinning. Your settings and shelf are kept."
        default:
            "Subscribe to keep the music player, shelf, calendar and the rest. Your settings are kept."
        }
    }
}

/// "Free trial · 2 days left" in the menu bar menu while there's something to buy.
struct LicenceMenuItem: View {
    @ObservedObject private var licence = LicenceStore.shared

    var body: some View {
        switch licence.state {
        case .unlocked, .licensed:
            EmptyView()
        case .trial, .expired:
            Button("\(licence.state.summary) — Subscribe…") {
                SettingsWindowController.shared.showWindow(page: .licence)
            }
            Divider()
        }
    }
}
