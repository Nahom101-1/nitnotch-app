//
//  Feedback.swift
//  NitNotch
//
//  "Send Feedback…": a small window that posts what the user typed to the feedback
//  endpoint baked into release builds. Builds without one open a prefilled GitHub issue.
//

import AppKit
import SwiftUI

struct FeedbackPayload: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case bug, idea, other
        var id: Self { self }
        var title: String {
            switch self {
            case .bug: "Something's wrong"
            case .idea: "An idea"
            case .other: "Something else"
            }
        }
    }

    var kind: Kind
    var message: String
    var email: String?
    var appVersion: String?
    var macOS: String?
    /// Left empty by people; bots fill every field. The server drops anything with it set.
    var website = ""

    static let maxMessage = 4000

    /// What would be sent, trimmed; nil when there's nothing to send.
    static func make(kind: Kind, message: String, email: String, includeSystem: Bool) -> FeedbackPayload? {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let mail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        return FeedbackPayload(
            kind: kind,
            message: String(text.prefix(maxMessage)),
            email: mail.isEmpty ? nil : mail,
            appVersion: includeSystem ? Bundle.main.releaseVersionNumber : nil,
            macOS: includeSystem ? ProcessInfo.processInfo.operatingSystemVersionString : nil
        )
    }
}

enum FeedbackSender {
    static let endpoint: URL? = {
        let value = (Bundle.main.object(forInfoDictionaryKey: "NitFeedbackURL") as? String)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        return value.isEmpty ? nil : URL(string: value)
    }()

    static let issuesURL = URL(string: "https://github.com/Nahom101-1/nitnotch-releases/issues/new")!

    static func send(_ payload: FeedbackPayload, to endpoint: URL) async -> Bool {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(payload)
        request.timeoutInterval = 20
        guard let (_, response) = try? await URLSession.shared.data(for: request) else { return false }
        return (200..<300).contains((response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    /// A new GitHub issue with the text filled in, for builds without an endpoint.
    static func issueURL(for payload: FeedbackPayload) -> URL {
        var body = payload.message
        if let version = payload.appVersion { body += "\n\nNitNotch \(version)" }
        if let macOS = payload.macOS { body += ", macOS \(macOS)" }
        var components = URLComponents(url: issuesURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "title", value: "[\(payload.kind.rawValue)] " + String(payload.message.prefix(60))),
            URLQueryItem(name: "body", value: body),
        ]
        return components.url ?? issuesURL
    }
}

struct FeedbackView: View {
    let onDone: () -> Void

    @State private var kind: FeedbackPayload.Kind = .idea
    @State private var message = ""
    @State private var email = ""
    @State private var includeSystem = true
    @State private var sending = false
    @State private var result: String?
    @State private var sent = false

    var body: some View {
        VStack(alignment: .leading, spacing: NitTheme.Space.m) {
            Text("Send feedback")
                .font(NitTheme.titleSerif(NitTheme.Size.title))
            Picker("", selection: $kind) {
                ForEach(FeedbackPayload.Kind.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            TextEditor(text: $message)
                .font(.system(size: NitTheme.Size.body))
                .scrollContentBackground(.hidden)
                .padding(NitTheme.Space.s)
                .background(RoundedRectangle(cornerRadius: NitTheme.Radius.medium).fill(.quaternary))
                .frame(minHeight: 140)
                .overlay(alignment: .topLeading) {
                    if message.isEmpty {
                        Text(placeholder)
                            .foregroundStyle(.tertiary)
                            .padding(NitTheme.Space.s + 5)
                            .allowsHitTesting(false)
                    }
                }
            TextField("Email (optional, if you'd like a reply)", text: $email)
                .textFieldStyle(.roundedBorder)
            Toggle("Include app and macOS version", isOn: $includeSystem)
            if let result {
                Text(result)
                    .font(.callout)
                    .foregroundStyle(sent ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
            }
            HStack {
                Text("Only what you type here is sent.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", action: onDone)
                    .keyboardShortcut(.cancelAction)
                Button(sent ? "Done" : "Send") { sent ? onDone() : send() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!sent && (sending || message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            }
        }
        .padding(NitTheme.Space.xl)
        .frame(width: 440)
    }

    private var placeholder: String {
        switch kind {
        case .bug: "What happened, and what did you expect?"
        case .idea: "What would make NitNotch better for you?"
        case .other: "What's on your mind?"
        }
    }

    private func send() {
        guard let payload = FeedbackPayload.make(kind: kind, message: message, email: email,
                                                 includeSystem: includeSystem) else { return }
        guard let endpoint = FeedbackSender.endpoint else {
            NSWorkspace.shared.open(FeedbackSender.issueURL(for: payload))
            onDone()
            return
        }
        sending = true
        Task {
            let ok = await FeedbackSender.send(payload, to: endpoint)
            sending = false
            sent = ok
            result = ok ? "Thank you — it's on its way." : "Couldn't send it. Check your connection and try again."
        }
    }
}

@MainActor
final class FeedbackWindowController {
    static let shared = FeedbackWindowController()
    private var window: NSWindow?

    func show() {
        if window?.isVisible != true {
            // A fresh form each time it opens
            let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable],
                                  backing: .buffered, defer: false)
            window.title = "Send Feedback"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: FeedbackView { [weak window] in window?.close() })
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
