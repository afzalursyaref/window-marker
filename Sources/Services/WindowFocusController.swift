import Foundation
import AppKit
import ApplicationServices

@_silgen_name("_AXUIElementGetWindow") @discardableResult
func _AXUIElementGetWindow(_ element: AXUIElement, _ identifier: UnsafeMutablePointer<CGWindowID>) -> AXError

enum WindowFocusError: Error {
    case appNotFound
    case windowNotFound
    case accessibilityDenied
}

enum WindowFocusController {
    /// Focus a window identified by CGWindowID + owning PID.
    /// Activates the app, unhides if hidden, raises the specific window.
    @discardableResult
    static func focus(cgWindowID: CGWindowID, pid: pid_t) -> Result<Void, WindowFocusError> {
        guard let runningApp = NSRunningApplication(processIdentifier: pid) else {
            return .failure(.appNotFound)
        }

        if runningApp.isHidden {
            runningApp.unhide()
        }

        // Activate the app first so its windows can come to front.
        runningApp.activate(options: [.activateIgnoringOtherApps])

        let axApp = AXUIElementCreateApplication(pid)

        var windowsRef: AnyObject?
        let err = AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsRef)
        guard err == .success, let windows = windowsRef as? [AXUIElement] else {
            // Likely missing accessibility permission.
            if err == .apiDisabled || err == .notImplemented || err == .cannotComplete {
                return .failure(.accessibilityDenied)
            }
            return .failure(.windowNotFound)
        }

        var match: AXUIElement?
        for w in windows {
            var winID: CGWindowID = 0
            if _AXUIElementGetWindow(w, &winID) == .success, winID == cgWindowID {
                match = w
                break
            }
        }

        guard let target = match else {
            return .failure(.windowNotFound)
        }

        // If the window is minimized, unminimize it first.
        var minimizedValue: AnyObject?
        if AXUIElementCopyAttributeValue(target, kAXMinimizedAttribute as CFString, &minimizedValue) == .success,
           let isMin = minimizedValue as? Bool, isMin {
            AXUIElementSetAttributeValue(target, kAXMinimizedAttribute as CFString, false as CFTypeRef)
        }

        // Raise + make main + focused.
        AXUIElementPerformAction(target, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(target, kAXMainAttribute as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(target, kAXFocusedAttribute as CFString, kCFBooleanTrue)

        // Re-activate to ensure focus actually lands on this app/window.
        runningApp.activate(options: [.activateIgnoringOtherApps])

        return .success(())
    }

    static func ensureAccessibilityPermission(prompt: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let opts = [key: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(opts)
    }
}
