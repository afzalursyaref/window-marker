import AppKit
import SwiftUI
import Combine

/// Always-on-top floating bar that exposes the visible marks as compact buttons.
/// Position is persisted across sessions; visibility is a user setting.
final class MiniBarWindowController {
    static let visibilityKey = "WindowMarker.miniBarVisible"
    static let frameKey = "WindowMarker.miniBarFrameOrigin"

    private weak var store: MarkStore?
    private weak var coordinator: HotkeyCoordinator?
    private var window: MiniBarPanel?
    private var cancellables: Set<AnyCancellable> = []

    init(store: MarkStore, coordinator: HotkeyCoordinator) {
        self.store = store
        self.coordinator = coordinator
        if Self.isVisibleSetting {
            show()
        }
    }

    static var isVisibleSetting: Bool {
        UserDefaults.standard.bool(forKey: visibilityKey)
    }

    static func setVisibleSetting(_ visible: Bool) {
        UserDefaults.standard.set(visible, forKey: visibilityKey)
    }

    func setVisible(_ visible: Bool) {
        Self.setVisibleSetting(visible)
        if visible { show() } else { hide() }
    }

    private func show() {
        guard let store, let coordinator else { return }
        if window == nil { createWindow(store: store, coordinator: coordinator) }
        guard let window else { return }
        positionFromDefaults(window)
        window.orderFrontRegardless()
    }

    private func hide() {
        window?.orderOut(nil)
    }

    private func createWindow(store: MarkStore, coordinator: HotkeyCoordinator) {
        let view = MiniBarView(store: store, coordinator: coordinator) { [weak self] mark in
            _ = store.focusMark(id: mark.id)
            _ = self  // keep ref if needed
        }
        let hosting = NSHostingController(rootView: view)
        let panel = MiniBarPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 56),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentViewController = hosting
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.delegate = MiniBarPanelDelegate.shared
        self.window = panel

        // Auto-resize the SwiftUI hosting controller to its content; reflect in window.
        hosting.sizingOptions = [.standardBounds, .minSize, .intrinsicContentSize]
    }

    private func positionFromDefaults(_ panel: NSPanel) {
        if let dict = UserDefaults.standard.dictionary(forKey: Self.frameKey) as? [String: Double],
           let x = dict["x"], let y = dict["y"] {
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        } else if let screen = NSScreen.main {
            let f = screen.visibleFrame
            // Default position: top-center, slightly below menu bar.
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(
                x: f.midX - size.width / 2,
                y: f.maxY - size.height - 12
            ))
        }
    }
}

/// Simple delegate that saves the window's origin whenever it moves.
final class MiniBarPanelDelegate: NSObject, NSWindowDelegate {
    static let shared = MiniBarPanelDelegate()
    func windowDidMove(_ notification: Notification) {
        guard let win = notification.object as? NSWindow else { return }
        let origin = win.frame.origin
        UserDefaults.standard.set(
            ["x": origin.x, "y": origin.y],
            forKey: MiniBarWindowController.frameKey
        )
    }
}

/// Custom NSPanel that never becomes key — clicks pass straight to its buttons
/// without stealing focus from whatever app is active.
final class MiniBarPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
