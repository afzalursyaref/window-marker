import AppKit

/// Tiny centered HUD that briefly announces a filter / group switch.
/// Looks like the standard macOS volume HUD — rounded blurred panel.
final class HUDOverlay {
    static let shared = HUDOverlay()

    private var panel: NSPanel?
    private var fadeWork: DispatchWorkItem?

    private init() {}

    /// Show a HUD with an SF Symbol + caption. Auto-fades after `duration`.
    func show(symbolName: String, caption: String, duration: TimeInterval = 1.0) {
        fadeWork?.cancel()

        let panel = ensurePanel()
        if let view = panel.contentView as? HUDContentView {
            view.update(symbolName: symbolName, caption: caption)
        }
        positionCentered(panel)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            panel.animator().alphaValue = 1.0
        }

        let work = DispatchWorkItem { [weak self] in
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.35
                panel.animator().alphaValue = 0
            }, completionHandler: {
                panel.orderOut(nil)
                if self?.panel === panel { /* keep cached for next call */ }
            })
        }
        fadeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    func dismiss() {
        fadeWork?.cancel()
        fadeWork = nil
        panel?.orderOut(nil)
    }

    // MARK: - Internal

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 110),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        p.ignoresMouseEvents = true
        p.contentView = HUDContentView(frame: NSRect(x: 0, y: 0, width: 220, height: 110))
        self.panel = p
        return p
    }

    private func positionCentered(_ panel: NSPanel) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let f = screen.visibleFrame
        let size = panel.frame.size
        // Slightly above vertical center — feels like the macOS volume HUD.
        let x = f.midX - size.width / 2
        let y = f.midY - size.height / 2 - f.height * 0.10
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
}

private final class HUDContentView: NSView {
    private let symbolView = NSImageView()
    private let captionView = NSTextField(labelWithString: "")
    private let blurView = NSVisualEffectView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 16
        layer?.masksToBounds = true

        blurView.frame = bounds
        blurView.autoresizingMask = [.width, .height]
        blurView.material = .hudWindow
        blurView.blendingMode = .behindWindow
        blurView.state = .active
        addSubview(blurView)

        symbolView.translatesAutoresizingMaskIntoConstraints = false
        symbolView.imageScaling = .scaleProportionallyUpOrDown
        symbolView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 36, weight: .semibold)
        addSubview(symbolView)

        captionView.translatesAutoresizingMaskIntoConstraints = false
        captionView.font = .systemFont(ofSize: 14, weight: .semibold)
        captionView.alignment = .center
        captionView.textColor = .labelColor
        captionView.lineBreakMode = .byTruncatingTail
        captionView.maximumNumberOfLines = 1
        addSubview(captionView)

        NSLayoutConstraint.activate([
            symbolView.centerXAnchor.constraint(equalTo: centerXAnchor),
            symbolView.topAnchor.constraint(equalTo: topAnchor, constant: 18),
            symbolView.widthAnchor.constraint(equalToConstant: 40),
            symbolView.heightAnchor.constraint(equalToConstant: 40),
            captionView.centerXAnchor.constraint(equalTo: centerXAnchor),
            captionView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
            captionView.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 12),
            captionView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -12),
        ])
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    func update(symbolName: String, caption: String) {
        if let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
            symbolView.image = img
        }
        captionView.stringValue = caption
    }
}
