//
//  AppleScriptHelper.swift
//  NitNotch
//
//  Created by Alexander on 2025-03-29.
//  NitNotch: one serial queue for every script, and never wake a music app up.
//

import AppKit
import Foundation

enum AppleScriptError: LocalizedError {
    case appNotRunning(String)
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .appNotRunning(let app): "\(app) isn't running."
        case .failed(let message): message
        }
    }
}

enum AppleScriptHelper {
    /// NSAppleScript isn't thread-safe; every script runs here, one at a time.
    private static let queue = DispatchQueue(label: "com.nahom101.nitnotch.applescript", qos: .userInitiated)

    /// Apps a script addresses that must already be running. A `tell application`
    /// to a closed app launches it, which is how quitting Spotify used to relaunch it.
    private static let guardedApps = [
        "Spotify": "com.spotify.client",
        "Music": "com.apple.Music",
    ]

    @discardableResult
    static func execute(_ scriptText: String) async throws -> NSAppleEventDescriptor? {
        if let app = targetApp(of: scriptText), let bundleID = guardedApps[app], !isRunning(bundleID) {
            throw AppleScriptError.appNotRunning(app)
        }
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                var error: NSDictionary?
                if let descriptor = NSAppleScript(source: scriptText)?.executeAndReturnError(&error) {
                    continuation.resume(returning: descriptor)
                } else {
                    let message = error?[NSAppleScript.errorMessage] as? String ?? "Unknown AppleScript error"
                    continuation.resume(throwing: AppleScriptError.failed(message))
                }
            }
        }
    }

    static func executeVoid(_ scriptText: String) async throws {
        _ = try await execute(scriptText)
    }

    static func isRunning(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    /// The app in the script's first `tell application "…"`.
    private static func targetApp(of script: String) -> String? {
        guard let start = script.range(of: "tell application \"") else { return nil }
        let rest = script[start.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        return String(rest[..<end])
    }
}
