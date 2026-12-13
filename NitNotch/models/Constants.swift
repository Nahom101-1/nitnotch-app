//
//  Constants.swift
//  NitNotch
//
//  Settings keys, and the small types they store. The stored names (the strings) must never
//  change: they're where every user's settings live.
//

import Defaults
import SwiftUI

enum CalendarSelectionState: Codable, Defaults.Serializable {
    case all
    case selected(Set<String>)
}

/// In full screen, NitNotch's own notch or pill steps aside: always, only for the music app, never.
enum HideNotchOption: String, Defaults.Serializable {
    case always, nowPlayingOnly, never
}

extension Notification.Name {
    /// The music source was changed in settings or onboarding.
    static let mediaControllerChanged = Notification.Name("mediaControllerChanged")
}

/// Where NitNotch follows music from. Raw values are what's saved.
enum MediaControllerType: String, CaseIterable, Identifiable, Defaults.Serializable {
    case nowPlaying = "Now Playing"
    case appleMusic = "Apple Music"
    case spotify = "Spotify"
    // "YouTube Music" was removed; a saved value of it no longer decodes and reads as the
    // default, Now Playing, which follows YouTube Music in a browser

    var id: String { rawValue }
}

/// What ⌥ with a volume or brightness key does. Raw values are what's saved.
enum OptionKeyAction: String, CaseIterable, Identifiable, Defaults.Serializable {
    case openSettings = "Open System Settings"
    case showHUD = "Show HUD"
    case none = "No Action"

    var id: String { rawValue }
}

extension Defaults.Keys {
    /// A key with its default, typed by the default.
    fileprivate static func key<Value: Defaults.Serializable>(_ name: String, _ value: Value) -> Key<Value> {
        Key(name, default: value)
    }

    // MARK: The notch and its window
    static let menubarIcon = key("menubarIcon", true)
    static let showOnAllDisplays = key("showOnAllDisplays", false)
    static let automaticallySwitchDisplay = key("automaticallySwitchDisplay", true)
    static let minimumHoverDuration = key("minimumHoverDuration", TimeInterval(0.3))
    static let enableHaptics = key("enableHaptics", true)
    static let openNotchOnHover = key("openNotchOnHover", true)
    static let extendHoverArea = key("extendHoverArea", false)
    static let notchHeightMode = key("notchHeightMode", WindowHeightMode.matchRealNotchSize)
    static let notchHeight = key("notchHeight", CGFloat(32))
    static let showOnLockScreen = key("showOnLockScreen", false)
    static let hideFromScreenRecording = key("hideFromScreenRecording", false)
    static let hideTitleBar = key("hideTitleBar", true)
    static let hideNotchOption = key("hideNotchOption", HideNotchOption.nowPlayingOnly)

    // MARK: Look
    static let showMirror = key("showMirror", true)
    static let mirrorShape = key("mirrorShape", MirrorShapeEnum.rectangle)
    static let settingsIconInNotch = key("settingsIconInNotch", true)
    static let enableShadow = key("enableShadow", true)
    static let cornerRadiusScaling = key("cornerRadiusScaling", true)
    static let showNotHumanFace = key("showNotHumanFace", false)
    static let useCustomAccentColor = key("useCustomAccentColor", false)
    static let customAccentColorData = key("customAccentColorData", Data?.none)

    // MARK: Gestures
    static let enableGestures = key("enableGestures", true)
    static let closeGestureEnabled = key("closeGestureEnabled", true)
    static let gestureSensitivity = key("gestureSensitivity", CGFloat(200.0))

    // MARK: Music
    static let mediaController = key("mediaController", MediaControllerType.nowPlaying)
    static let waitInterval = key("waitInterval", Double(3))
    static let enableLyrics = key("enableLyrics", false)
    static let musicControlSlots = key("musicControlSlots", MusicControlButton.defaultLayout)
    static let musicControlSlotLimit = key("musicControlSlotLimit", MusicControlButton.defaultLayout.count)

    // MARK: Battery and levels
    static let showPowerStatusNotifications = key("showPowerStatusNotifications", true)
    static let showBatteryPercentage = key("showBatteryPercentage", true)
    static let showPowerStatusIcons = key("showPowerStatusIcons", true)
    static let hudReplacement = key("hudReplacement", false)
    static let showOpenNotchHUD = key("showOpenNotchHUD", true)
    static let showOpenNotchHUDPercentage = key("showOpenNotchHUDPercentage", true)
    static let optionKeyAction = key("optionKeyAction", OptionKeyAction.openSettings)

    // MARK: Tray
    static let showShelf = key("showShelf", true)
    static let openShelfByDefault = key("openShelfByDefault", true)
    static let quickShareProvider = key("quickShareProvider", ShareTarget.airDropID)
    static let copyOnDrag = key("copyOnDrag", false)
    static let autoRemoveShelfItems = key("autoRemoveShelfItems", false)
    static let expandedDragDetection = key("expandedDragDetection", true)

    // MARK: Calendar
    static let showCalendar = key("showCalendar", false)
    static let hideCompletedReminders = key("hideCompletedReminders", true)
    static let calendarSelectionState = key("calendarSelectionState", CalendarSelectionState.all)
    static let hideAllDayEvents = key("hideAllDayEvents", false)
    static let showFullEventTitles = key("showFullEventTitles", false)
    static let autoScrollToNextEvent = key("autoScrollToNextEvent", true)
}
