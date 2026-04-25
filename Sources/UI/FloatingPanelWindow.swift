import AppKit
import SwiftUI

/// Hosts a SwiftUI view inside an NSWindow. Used for both the picker and preferences.
final class HostingWindowController: NSWindowController, NSWindowDelegate {
    private var onClose: (() -> Void)?

    convenience init<Content: View>(
        title: String,
        contentSize: NSSize,
        onClose: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = title
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: content())
        window.center()
        self.init(window: window)
        self.onClose = onClose
        window.delegate = self
    }

    func showCenteredAndFocus() {
        guard let window else { return }
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
    }
}
