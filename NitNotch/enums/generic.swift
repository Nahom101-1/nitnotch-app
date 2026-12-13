//
//  generic.swift
//  NitNotch
//
//  Small shared types: the notch's state and tabs, and two saved choices.
//

import Defaults

enum NotchState {
    case closed, open
}

/// The open notch's tabs.
enum NotchViews {
    case home, shelf, calendar
}

/// The mirror's shape. Raw values are what's saved.
enum MirrorShapeEnum: String, Defaults.Serializable {
    case rectangle = "Rectangular"
    case circle = "Circular"
}

/// How tall the notch is on a display with a real notch. Raw values are what's saved.
enum WindowHeightMode: String, Defaults.Serializable {
    case matchMenuBar = "Match menubar height"
    case matchRealNotchSize = "Match real notch height"
    /// No longer offered (migrated to matchRealNotchSize); kept so old saved values decode.
    case custom = "Custom height"
}
