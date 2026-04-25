import Foundation
import AppKit
import CoreGraphics

enum WindowEnumerator {
    /// Returns the on-screen application windows that the user can actually mark.
    /// Hidden / minimized windows are excluded — they can't be reliably focused via AX
    /// without first being brought back into existence by their owner app.
    /// Set `includeOffScreen: true` when matching for restore (where minimized windows count).
    static func listAllWindows(
        excludingPID excludePID: pid_t? = nil,
        includeOffScreen: Bool = false
    ) -> [WindowInfo] {
        let options: CGWindowListOption = includeOffScreen
            ? [.optionAll, .excludeDesktopElements]
            : [.optionOnScreenOnly, .excludeDesktopElements]
        guard let raw = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        var seenIDs = Set<CGWindowID>()
        var results: [WindowInfo] = []

        for entry in raw {
            guard
                let layer = entry[kCGWindowLayer as String] as? Int,
                layer == 0
            else { continue }

            guard
                let id = entry[kCGWindowNumber as String] as? CGWindowID,
                let pidNumber = entry[kCGWindowOwnerPID as String] as? pid_t,
                let appName = entry[kCGWindowOwnerName as String] as? String
            else { continue }

            if let excludePID, pidNumber == excludePID { continue }
            if seenIDs.contains(id) { continue }
            seenIDs.insert(id)

            let title = (entry[kCGWindowName as String] as? String) ?? ""

            // Filter out windows that are clearly chrome (zero-sized, palettes, etc.)
            var bounds = CGRect.zero
            if let dict = entry[kCGWindowBounds as String] as? [String: Any],
               let rect = CGRect(dictionaryRepresentation: dict as CFDictionary) {
                bounds = rect
            }
            if bounds.width < 60 || bounds.height < 40 { continue }

            // Skip windows that have no title AND don't belong to a regular foreground app.
            let runningApp = NSRunningApplication(processIdentifier: pidNumber)
            let isRegularApp = (runningApp?.activationPolicy == .regular)
            if !isRegularApp && title.isEmpty { continue }

            let bundleID = runningApp?.bundleIdentifier
            let onScreen = (entry[kCGWindowIsOnscreen as String] as? Bool) ?? false

            results.append(
                WindowInfo(
                    cgWindowID: id,
                    pid: pidNumber,
                    appName: appName,
                    bundleIdentifier: bundleID,
                    title: title,
                    bounds: bounds,
                    isOnScreen: onScreen
                )
            )
        }

        // Sort: same app windows together, then alphabetical.
        results.sort { a, b in
            if a.appName.lowercased() == b.appName.lowercased() {
                return a.displayTitle.lowercased() < b.displayTitle.lowercased()
            }
            return a.appName.lowercased() < b.appName.lowercased()
        }

        return results
    }

    /// Snapshot of a single window's live state — used to decide whether to draw
    /// a switcher highlight (we skip when the window is not visible / minimized).
    struct LiveState {
        let exists: Bool
        let isOnScreen: Bool
        let bounds: CGRect?
    }

    /// Convert CG bounds (top-left origin, global) to NS bounds (bottom-left of main screen).
    static func nsRect(fromCGBounds cg: CGRect) -> NSRect {
        let mainHeight = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.height
            ?? NSScreen.main?.frame.height
            ?? 0
        return NSRect(
            x: cg.origin.x,
            y: mainHeight - cg.origin.y - cg.height,
            width: cg.width,
            height: cg.height
        )
    }

    /// Returns 0-based screen index for the screen that contains the center of the window.
    static func screenIndex(forCGBounds cg: CGRect) -> Int? {
        let ns = nsRect(fromCGBounds: cg)
        let center = CGPoint(x: ns.midX, y: ns.midY)
        for (idx, screen) in NSScreen.screens.enumerated() {
            if screen.frame.contains(center) { return idx }
        }
        // Fallback: any intersection
        for (idx, screen) in NSScreen.screens.enumerated() {
            if screen.frame.intersects(ns) { return idx }
        }
        return nil
    }

    /// Human-readable display label like "Display 2". Returns nil for single-monitor setups.
    static func displayLabel(forCGBounds cg: CGRect) -> String? {
        let screens = NSScreen.screens
        guard screens.count > 1 else { return nil }
        guard let idx = screenIndex(forCGBounds: cg) else { return nil }
        return "Display \(idx + 1)"
    }

    static func liveState(for id: CGWindowID) -> LiveState {
        let opts: CGWindowListOption = [.optionAll, .excludeDesktopElements]
        guard let raw = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] else {
            return LiveState(exists: false, isOnScreen: false, bounds: nil)
        }
        for entry in raw {
            guard let wid = entry[kCGWindowNumber as String] as? CGWindowID, wid == id else {
                continue
            }
            let onScreen = (entry[kCGWindowIsOnscreen as String] as? Bool) ?? false
            var bounds: CGRect?
            if let dict = entry[kCGWindowBounds as String] as? [String: Any] {
                bounds = CGRect(dictionaryRepresentation: dict as CFDictionary)
            }
            return LiveState(exists: true, isOnScreen: onScreen, bounds: bounds)
        }
        return LiveState(exists: false, isOnScreen: false, bounds: nil)
    }

    /// Returns the currently-focused user window — i.e., the topmost on-screen
    /// regular-app window that doesn't belong to us. Used by Quick-mark.
    static func currentlyFocusedWindow(excludingPID excludePID: pid_t? = nil) -> WindowInfo? {
        let opts: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let raw = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        for entry in raw {
            guard
                let layer = entry[kCGWindowLayer as String] as? Int, layer == 0,
                let id = entry[kCGWindowNumber as String] as? CGWindowID,
                let pid = entry[kCGWindowOwnerPID as String] as? pid_t,
                let appName = entry[kCGWindowOwnerName as String] as? String
            else { continue }

            if let excludePID, pid == excludePID { continue }

            let runningApp = NSRunningApplication(processIdentifier: pid)
            // Skip background helpers — only "regular" apps the user actually interacts with.
            guard runningApp?.activationPolicy == .regular else { continue }

            var bounds = CGRect.zero
            if let dict = entry[kCGWindowBounds as String] as? [String: Any],
               let rect = CGRect(dictionaryRepresentation: dict as CFDictionary) {
                bounds = rect
            }
            if bounds.width < 60 || bounds.height < 40 { continue }

            let title = (entry[kCGWindowName as String] as? String) ?? ""
            return WindowInfo(
                cgWindowID: id,
                pid: pid,
                appName: appName,
                bundleIdentifier: runningApp?.bundleIdentifier,
                title: title,
                bounds: bounds,
                isOnScreen: true
            )
        }
        return nil
    }

    /// Returns the set of window IDs that currently exist in the system.
    static func liveWindowIDs() -> Set<CGWindowID> {
        let options: CGWindowListOption = [.optionAll, .excludeDesktopElements]
        guard let raw = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        var ids = Set<CGWindowID>()
        for entry in raw {
            if let id = entry[kCGWindowNumber as String] as? CGWindowID {
                ids.insert(id)
            }
        }
        return ids
    }
}
