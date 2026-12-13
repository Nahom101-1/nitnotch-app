//
//  MeetingLink.swift
//  NitNotch
//
//  The video-call link in a calendar event, wherever the invite put it: the URL field,
//  the location, or somewhere in the notes. Only known meeting services count, so a
//  link to an agenda document isn't mistaken for "Join".
//

import Foundation

enum MeetingLink {
    struct Service: Equatable {
        let name: String
        let hosts: [String]
        /// Part of the path that marks a meeting (not the service's home page), if needed.
        let pathHint: String?
    }

    static let services: [Service] = [
        Service(name: "Zoom", hosts: ["zoom.us", "zoom.com", "zoomgov.com"], pathHint: "/j/"),
        Service(name: "Google Meet", hosts: ["meet.google.com"], pathHint: nil),
        Service(name: "Teams", hosts: ["teams.microsoft.com", "teams.live.com"], pathHint: nil),
        Service(name: "Webex", hosts: ["webex.com"], pathHint: nil),
        Service(name: "FaceTime", hosts: ["facetime.apple.com"], pathHint: "/join"),
        Service(name: "Whereby", hosts: ["whereby.com"], pathHint: nil),
        Service(name: "Around", hosts: ["around.co"], pathHint: nil),
        Service(name: "Chime", hosts: ["chime.aws"], pathHint: nil),
        Service(name: "Slack", hosts: ["app.slack.com"], pathHint: "/huddle"),
        Service(name: "Discord", hosts: ["discord.gg", "discord.com"], pathHint: nil),
    ]

    /// The first meeting link in the event's URL, location, then notes.
    static func find(url: URL?, location: String?, notes: String?) -> (url: URL, service: String)? {
        if let url, let service = service(for: url) { return (url, service) }
        for text in [location, notes].compactMap({ $0 }) {
            for candidate in links(in: text) {
                if let service = service(for: candidate) { return (candidate, service) }
            }
        }
        return nil
    }

    static func find(in event: EventModel) -> (url: URL, service: String)? {
        find(url: event.url, location: event.location, notes: event.notes)
    }

    static func service(for url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host()?.lowercased() else { return nil }
        return services.first { service in
            service.hosts.contains { host == $0 || host.hasSuffix("." + $0) }
                && (service.pathHint.map { url.path.lowercased().contains($0) } ?? true)
        }?.name
    }

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    static func links(in text: String) -> [URL] {
        let range = NSRange(text.startIndex..., in: text)
        return detector?.matches(in: text, range: range).compactMap(\.url) ?? []
    }
}
