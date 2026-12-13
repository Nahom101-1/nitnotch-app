//
//  MenuBarSpace.swift
//  NitNotch
//
//  How much empty menu bar there is on each side of the hardware notch, so the
//  closed notch never grows over pinned menu bar apps or the app's own menus.
//

import AppKit
import ApplicationServices

enum MenuBarSpace {
    /// Breathing room kept between the notch and the nearest menu bar item.
    static let margin: CGFloat = 10

    /// Free points beside a notch of `notchWidth` on `screen`. The left side reads the
    /// frontmost app's menus through Accessibility; without that permission it is nil.
    static func free(on screen: NSScreen, notchWidth: CGFloat) -> (left: CGFloat?, right: CGFloat) {
        let notchLeft = screen.frame.midX - notchWidth / 2
        let notchRight = screen.frame.midX + notchWidth / 2
        let screenRight = screen.frame.maxX
        let right = (leftmostStatusItem(on: screen, after: notchRight) ?? screenRight) - notchRight - margin
        let left = rightmostMenuEdge(on: screen, before: notchLeft).map { notchLeft - $0 - margin }
        return (left.map { max(0, $0) }, max(0, right))
    }

    /// Status items (pinned menu bar apps, Control Center, the clock) are windows at the
    /// status level; their bounds are readable without any permission.
    private static func leftmostStatusItem(on screen: NSScreen, after x: CGFloat) -> CGFloat? {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return nil }
        let band = menuBarBand(of: screen)
        return windows.compactMap { info -> CGFloat? in
            guard (info[kCGWindowLayer as String] as? Int) == Int(CGWindowLevelForKey(.statusWindow)),
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict),
                  bounds.intersects(band), bounds.minX >= x - 1
            else { return nil }
            return bounds.minX
        }
        .min()
    }

    /// The right edge of the frontmost app's last menu left of the notch, in screen x.
    private static func rightmostMenuEdge(on screen: NSScreen, before x: CGFloat) -> CGFloat? {
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        var menuBar: AnyObject?
        guard AXUIElementCopyAttributeValue(element, kAXMenuBarAttribute as CFString, &menuBar) == .success,
              let menuBar, CFGetTypeID(menuBar) == AXUIElementGetTypeID() else { return nil }
        var children: AnyObject?
        // Checked, not forced: this reads whichever app is in front, and some answer oddly
        guard AXUIElementCopyAttributeValue(menuBar as! AXUIElement, kAXChildrenAttribute as CFString, &children) == .success,
              let items = children as? [AXUIElement] else { return nil }
        let band = menuBarBand(of: screen)
        let edges = items.compactMap { item -> CGFloat? in
            guard let frame = frame(of: item), frame.intersects(band), frame.maxX <= x + 1 else { return nil }
            return frame.maxX
        }
        return edges.max() ?? screen.frame.minX
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        var positionValue: AnyObject?
        var sizeValue: AnyObject?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionValue) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeValue) == .success,
              let positionValue, CFGetTypeID(positionValue) == AXValueGetTypeID(),
              let sizeValue, CFGetTypeID(sizeValue) == AXValueGetTypeID()
        else { return nil }
        var position = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(positionValue as! AXValue, .cgPoint, &position),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: position, size: size)
    }

    /// The menu bar strip of `screen` in global top-left coordinates (CGWindow and AX space).
    private static func menuBarBand(of screen: NSScreen) -> CGRect {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let top = primaryHeight - screen.frame.maxY
        let height = max(screen.frame.maxY - screen.visibleFrame.maxY, 24)
        return CGRect(x: screen.frame.minX, y: top, width: screen.frame.width, height: height)
    }
}
