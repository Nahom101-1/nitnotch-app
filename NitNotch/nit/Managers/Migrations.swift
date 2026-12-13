//
//  Migrations.swift
//  NitNotch
//
//  One-time moves from names inherited from Boring Notch to NitNotch's own, so an
//  existing install keeps its settings and shelf after the rename.
//

import Foundation
import os

enum Migrations {
    private static let log = os.Logger(subsystem: "com.nahom101.nitnotch", category: "Migrations")

    /// Settings keys renamed from upstream names: old → new.
    private static let renamedKeys = [
        "boringShelf": "showShelf",
    ]

    /// Runs at launch, before anything reads settings or the shelf. Safe to call more than once.
    /// `domain` is the defaults domain the user's own values live in. Only those count as
    /// "already set": the Defaults package registers every key's default process-wide, so
    /// `object(forKey:)` is never nil for a key it knows.
    static func run(_ defaults: UserDefaults = .standard,
                    domain: String? = Bundle.main.bundleIdentifier,
                    support: URL? = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first) {
        let stored = domain.flatMap { defaults.persistentDomain(forName: $0) } ?? [:]
        for (old, new) in renamedKeys {
            guard let value = stored[old] else { continue }
            if stored[new] == nil { defaults.set(value, forKey: new) }
            defaults.removeObject(forKey: old)
        }
        // The closed-notch music on/off switch became the "Nothing" choice
        if stored["musicLiveActivityEnabled"] as? Bool == false {
            if stored["closedNowPlaying"] == nil { defaults.set("nothing", forKey: "closedNowPlaying") }
            defaults.set(true, forKey: "musicLiveActivityEnabled")
        }
        // The mirror became the lyric selfie and took the battery's place in the header;
        // it was off by default before, so turn it on once
        if stored["mirrorIsSelfie"] == nil {
            defaults.set(true, forKey: "showMirror")
            defaults.set(true, forKey: "mirrorIsSelfie")
        }
        // Each display now sizes its own notch; a custom height on a real notch becomes the
        // real notch's height (the per-display fine-tune takes over from custom values)
        if stored["notchHeightMode"] as? String == WindowHeightMode.custom.rawValue {
            defaults.set(WindowHeightMode.matchRealNotchSize.rawValue, forKey: "notchHeightMode")
        }
        // The Tray's glass switch became the whole notch's material
        if stored["trayGlass"] as? Bool == false, stored["notchMaterial"] == nil {
            defaults.set(NotchMaterial.solid.rawValue, forKey: "notchMaterial")
        }
        defaults.removeObject(forKey: "trayGlass")
        if let support {
            copyShelfDirectory(in: support)
            // The play log behind the removed "Today's soundtrack": nothing reads it, and it
            // shouldn't keep a record of what someone listens to
            try? FileManager.default.removeItem(at: support.appendingPathComponent("NitNotch/listening.json"))
        }
    }

    /// Copies the shelf from Application Support/boringNotch to Application Support/NitNotch.
    /// A copy, not a move: an upstream Boring Notch on the same Mac keeps its own shelf.
    static func copyShelfDirectory(in support: URL) {
        let fm = FileManager.default
        let old = support.appendingPathComponent("boringNotch/Shelf", isDirectory: true)
        let new = support.appendingPathComponent("NitNotch/Shelf", isDirectory: true)
        guard fm.fileExists(atPath: old.path), !fm.fileExists(atPath: new.path) else { return }
        do {
            try fm.createDirectory(at: new.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: old, to: new)
            log.notice("Copied the shelf to \(new.path, privacy: .public)")
        } catch {
            log.error("Couldn't copy the shelf: \(error.localizedDescription, privacy: .public)")
        }
    }
}
