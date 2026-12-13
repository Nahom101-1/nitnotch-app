//
//  BrightnessManager.swift
//  NitNotch
//
//  Screen brightness and keyboard backlight. Both are read and set through NitNotch's
//  helper (DisplayServices and the backlight controls aren't available to the sandboxed
//  app), and both show the level in the notch when changed from the keys.
//

import AppKit

@MainActor
final class LevelControl: ObservableObject {
    /// 0…1, as last read or set.
    @Published private(set) var rawBrightness: Float = 0

    private let read: () async -> Float?
    private let write: (Float) async -> Bool
    private let hud: SneakContentType

    fileprivate init(hud: SneakContentType, read: @escaping () async -> Float?, write: @escaping (Float) async -> Bool) {
        self.hud = hud
        self.read = read
        self.write = write
        Task { await refresh() }
    }

    func refresh() async {
        if let level = await read(), level != rawBrightness { rawBrightness = level }
    }

    /// Changes the level by `delta` from what it really is now, and shows it in the notch.
    func setRelative(delta: Float) {
        Task {
            let target = min(max((await read() ?? rawBrightness) + delta, 0), 1)
            await apply(target)
            NotchCoordinator.shared.toggleSneakPeek(status: true, type: hud, value: CGFloat(target))
        }
    }

    func setAbsolute(value: Float) {
        Task { await apply(min(max(value, 0), 1)) }
    }

    private func apply(_ level: Float) async {
        if await write(level) {
            rawBrightness = level
        } else {
            await refresh()
        }
    }
}

@MainActor
enum BrightnessManager {
    static let shared = LevelControl(hud: .brightness,
                                     read: { await XPCHelperClient.shared.currentScreenBrightness() },
                                     write: { await XPCHelperClient.shared.setScreenBrightness($0) })
}

@MainActor
enum KeyboardBacklightManager {
    static let shared = LevelControl(hud: .backlight,
                                     read: { await XPCHelperClient.shared.currentKeyboardBrightness() },
                                     write: { await XPCHelperClient.shared.setKeyboardBrightness($0) })
}
