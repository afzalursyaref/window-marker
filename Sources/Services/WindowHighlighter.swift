import AppKit

/// Briefly draws a glowing colored border around a window so the user can visually
/// confirm which window has just been preview-focused from the picker.
final class WindowHighlighter {
    static let shared = WindowHighlighter()

    private var activePanel: NSPanel?
    private var fadeOutWork: DispatchWorkItem?

    private init() {}

    /// `cgBounds` is in CGWindowList coordinates (top-left origin, global).
    /// Auto-fades out after `duration` seconds.
    func highlight(
        cgBounds: CGRect,
        color: NSColor = .systemBlue,
        duration: TimeInterval = 1.4
    ) {
        guard let panel = showPanel(cgBounds: cgBounds, color: color) else { return }
        let work = DispatchWorkItem { [weak self] in
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.45
                panel.animator().alphaValue = 0
            }, completionHandler: {
                panel.orderOut(nil)
                if self?.activePanel === panel {
                    self?.activePanel = nil
                }
            })
        }
        fadeOutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    /// Shows the highlight without an auto-fade — caller must call `dismiss()`.
    /// Used by the switcher so the border stays as long as the user is hovering.
    func highlightSticky(cgBounds: CGRect, color: NSColor = .systemBlue) {
        _ = showPanel(cgBounds: cgBounds, color: color)
    }

    /// Removes any active highlight panel (animated).
    func dismiss() {
        fadeOutWork?.cancel()
        fadeOutWork = nil
        guard let panel = activePanel else { return }
        activePanel = nil
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            panel.animator().alphaValue = 0
        }, completionHandler: {
            panel.orderOut(nil)
        })
    }

    @discardableResult
    private func showPanel(cgBounds: CGRect, color: NSColor) -> NSPanel? {
        // Tear down any in-flight highlight first.
        fadeOutWork?.cancel()
        fadeOutWork = nil
        if let prev = activePanel {
            prev.orderOut(nil)
        }
        activePanel = nil

        let nsRect = WindowEnumerator.nsRect(fromCGBounds: cgBounds)
        guard nsRect.width > 0, nsRect.height > 0 else { return nil }

        let inflated = nsRect.insetBy(dx: -6, dy: -6)

        let panel = NSPanel(
            contentRect: inflated,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = false

        let view = HighlightBorderView(frame: NSRect(origin: .zero, size: inflated.size))
        view.apply(color: color, borderWidth: 5, cornerRadius: 12)
        panel.contentView = view

        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            panel.animator().alphaValue = 1.0
        }
        activePanel = panel
        return panel
    }

}

private final class HighlightBorderView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
    }

    func apply(color: NSColor, borderWidth: CGFloat, cornerRadius: CGFloat) {
        guard let layer else { return }
        layer.cornerRadius = cornerRadius
        layer.borderWidth = borderWidth
        layer.borderColor = color.cgColor
        // Soft outer glow so the border pops on any background.
        layer.shadowColor = color.cgColor
        layer.shadowOpacity = 0.85
        layer.shadowRadius = 10
        layer.shadowOffset = .zero
        layer.masksToBounds = false
    }
}
