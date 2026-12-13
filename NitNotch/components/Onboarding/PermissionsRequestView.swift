//
//  PermissionsRequestView.swift
//  NitNotch
//
//  Every permission on one page. Each is optional and explains what it unlocks;
//  nothing is asked for until you press its button.
//

import AVFoundation
import EventKit
import SwiftUI

struct PermissionsView: View {
    let onContinue: () -> Void

    @State private var camera = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
    @State private var calendar = EKEventStore.authorizationStatus(for: .event) == .fullAccess
    @State private var reminders = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
    @State private var accessibility = false
    @ObservedObject private var screenshots = FolderWatcher.screenshots
    @ObservedObject private var downloads = FolderWatcher.downloads
    private let calendarService = CalendarService.shared

    var body: some View {
        OnboardingPage(
            eyebrow: "Permissions",
            title: "Only what you want.",
            message: "Each of these is optional. You can change them later in System Settings.",
            action: "Continue",
            onAction: onContinue
        ) {
            VStack(spacing: NitTheme.Space.s) {
                PermissionRow(symbol: "calendar", title: "Calendar",
                              detail: "Today's events in the notch.", granted: calendar) {
                    calendar = (try? await calendarService.requestAccess(to: .event)) ?? false
                }
                PermissionRow(symbol: "checklist", title: "Reminders",
                              detail: "Reminders beside your events.", granted: reminders) {
                    reminders = (try? await calendarService.requestAccess(to: .reminder)) ?? false
                }
                PermissionRow(symbol: "dial.medium", title: "Accessibility",
                              detail: "Volume and brightness in the notch instead of the system HUD.",
                              granted: accessibility) {
                    _ = await XPCHelperClient.shared.ensureAccessibilityAuthorization(promptIfNeeded: true)
                    accessibility = await XPCHelperClient.shared.isAccessibilityAuthorized()
                }
                PermissionRow(symbol: "camera.viewfinder", title: "Screenshots folder",
                              detail: "New screenshots wait in the Tray, ready to drag or paste.",
                              granted: screenshots.hasAccess) {
                    screenshots.requestAccess()
                }
                PermissionRow(symbol: "arrow.down.circle", title: "Downloads folder",
                              detail: "Finished downloads wait in the Tray too.",
                              granted: downloads.hasAccess) {
                    downloads.requestAccess()
                }
                PermissionRow(symbol: "web.camera", title: "Camera",
                              detail: "A mirror in the notch. Nothing is recorded.", granted: camera) {
                    camera = await AVCaptureDevice.requestAccess(for: .video)
                }
            }
        }
        .task { accessibility = await XPCHelperClient.shared.isAccessibilityAuthorized() }
        // Accessibility is granted in System Settings; recheck when the user comes back
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { accessibility = await XPCHelperClient.shared.isAccessibilityAuthorized() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .accessibilityAuthorizationChanged)) { note in
            if let granted = note.userInfo?["granted"] as? Bool { accessibility = granted }
        }
    }
}

private struct PermissionRow: View {
    let symbol: String
    let title: String
    let detail: String
    let granted: Bool
    let request: () async -> Void

    var body: some View {
        HStack(spacing: NitTheme.Space.m) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(NitTheme.moon)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.white.opacity(0.08)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: NitTheme.Size.body, weight: .semibold))
                    .foregroundStyle(NitTheme.moon)
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(NitTheme.moon.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: NitTheme.Space.s)
            if granted {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(NitTheme.mint)
                    .frame(width: 56)
                    .transition(.opacity)
            } else {
                Button("Allow") { Task { await request() } }
                    .controlSize(.small)
                    .frame(width: 56)
            }
        }
        .padding(NitTheme.Space.m)
        .background(
            RoundedRectangle(cornerRadius: NitTheme.Radius.medium, style: .continuous)
                .fill(Color.white.opacity(0.04))
        )
        .animation(NitMotion.quick, value: granted)
    }
}

#Preview {
    PermissionsView {}
        .frame(width: 420, height: 600)
        .background(NitTheme.ink)
        .preferredColorScheme(.dark)
}
