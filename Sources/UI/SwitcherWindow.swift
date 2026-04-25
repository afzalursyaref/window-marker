import AppKit
import SwiftUI
import Carbon.HIToolbox
import Combine

/// Borderless transparent NSWindow that intercepts arrow / enter / escape
/// before forwarding the rest to the SwiftUI text field.
final class SwitcherNSWindow: NSWindow {
    var onArrowLeft: (() -> Void)?
    var onArrowRight: (() -> Void)?
    var onEnter: (() -> Void)?
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            switch Int(event.keyCode) {
            case kVK_LeftArrow:
                onArrowLeft?()
                return
            case kVK_RightArrow:
                onArrowRight?()
                return
            case kVK_Return, kVK_ANSI_KeypadEnter:
                onEnter?()
                return
            case kVK_Escape:
                onEscape?()
                return
            default:
                break
            }
        }
        super.sendEvent(event)
    }
}

final class SwitcherWindowController {
    private weak var store: MarkStore?
    private weak var coordinator: HotkeyCoordinator?
    private let state = SwitcherState()
    private var window: SwitcherNSWindow?
    private var resignKeyObserver: NSObjectProtocol?
    private var isHiding = false
    private var cancellables: Set<AnyCancellable> = []

    // Cmd+Tab style cycle state
    private var cycleMonitor: Any?
    private var hasCycled: Bool = false

    init(store: MarkStore, coordinator: HotkeyCoordinator) {
        self.store = store
        self.coordinator = coordinator
    }

    func toggle() {
        if let window, window.isVisible {
            hide()
        } else {
            show()
        }
    }

    func show(triggeredByHotkey hotkey: HotkeyBinding? = nil) {
        guard let store = store else { return }
        state.query = ""
        state.selectedIndex = 0
        state.update(marks: store.marks, groups: store.groups, activeFilter: store.activeFilter)
        isHiding = false

        if window == nil {
            createWindow()
        }
        guard let window else { return }

        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let visible = screen.visibleFrame
            let size = window.frame.size
            let x = visible.midX - size.width / 2
            // Sit a bit above center — feels more "Spotlight"
            let y = visible.midY - size.height / 2 + visible.height * 0.10
            window.setFrameOrigin(NSPoint(x: x, y: y))
        }

        NSApp.activate(ignoringOtherApps: true)
        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            window.animator().alphaValue = 1.0
        }

        if resignKeyObserver == nil {
            resignKeyObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                // Dismiss on losing key (e.g., user clicked outside).
                self?.hide()
            }
        }

        // Subscribe once: keep the on-screen border highlight in sync with the
        // currently selected card.
        if cancellables.isEmpty {
            state.$selectedIndex
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.refreshHighlight() }
                .store(in: &cancellables)
            state.$query
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.refreshHighlight() }
                .store(in: &cancellables)
        }
        refreshHighlight()

        // Cmd+Tab style cycle: only if invoked via a hotkey (not menu).
        hasCycled = false
        if let hotkey {
            installCycleMonitor(hotkey: hotkey)
        }
    }

    func hide() {
        WindowHighlighter.shared.dismiss()
        uninstallCycleMonitor()
        guard let window, !isHiding else { return }
        isHiding = true
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            window.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            window.orderOut(nil)
            self?.isHiding = false
        })
    }

    // MARK: - Cmd+Tab style cycle

    private func installCycleMonitor(hotkey: HotkeyBinding) {
        uninstallCycleMonitor()
        // Suspend the Carbon global hotkey so subsequent taps of the trigger key
        // (while the modifier is still held) are caught by *this* local monitor
        // for cycling — instead of re-firing showSwitcher().
        coordinator?.suspendHotkey(.switcher)
        let nsMods = hotkey.nsEventModifierFlags
        let triggerKey = hotkey.keyCode
        cycleMonitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { [weak self] event in
            guard let self else { return event }
            switch event.type {
            case .flagsChanged:
                // When the hotkey's modifiers are no longer all held, leave cycle mode.
                if !nsMods.isSubset(of: event.modifierFlags) {
                    if self.hasCycled {
                        // User cycled at least once → commit the current selection.
                        self.commitCurrent()
                    }
                    // Either way, cycle mode is over. (Switcher stays open if no cycle happened.)
                    self.uninstallCycleMonitor()
                }
            case .keyDown:
                // Only intercept the trigger key while our modifiers are still held.
                if nsMods.isSubset(of: event.modifierFlags),
                   UInt32(event.keyCode) == triggerKey {
                    self.hasCycled = true
                    if event.modifierFlags.contains(.shift) {
                        self.state.selectPrev()
                    } else {
                        self.state.selectNext()
                    }
                    return nil  // consume — don't let it reach the search field
                }
            default:
                break
            }
            return event
        }
    }

    private func uninstallCycleMonitor() {
        if let m = cycleMonitor {
            NSEvent.removeMonitor(m)
            cycleMonitor = nil
            // Re-arm the global Carbon hotkey now that we're done cycling.
            coordinator?.resumeHotkey(.switcher)
        }
    }

    private func commitCurrent() {
        if let mark = state.currentMark {
            pickMark(mark)
        } else {
            hide()
        }
    }

    private func refreshHighlight() {
        guard let mark = state.currentMark else {
            WindowHighlighter.shared.dismiss()
            return
        }
        let live = WindowEnumerator.liveState(for: mark.cgWindowID)
        // Only highlight when the window is actually visible. Skip for minimized
        // / hidden / windows on another Space.
        if live.isOnScreen, let bounds = live.bounds {
            WindowHighlighter.shared.highlightSticky(cgBounds: bounds)
        } else {
            WindowHighlighter.shared.dismiss()
        }
    }

    private func createWindow() {
        guard let coordinator else { return }
        let view = SwitcherView(
            state: state,
            coordinator: coordinator,
            onPick: { [weak self] mark in self?.pickMark(mark) },
            onCancel: { [weak self] in self?.hide() }
        )
        let hosting = NSHostingController(rootView: view)
        // Let SwiftUI determine height; give a sane default frame.
        let win = SwitcherNSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 320),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.contentViewController = hosting
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = true
        win.level = .floating
        win.isMovableByWindowBackground = false
        win.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.standardWindowButton(.closeButton)?.isHidden = true
        win.standardWindowButton(.miniaturizeButton)?.isHidden = true
        win.standardWindowButton(.zoomButton)?.isHidden = true

        win.onArrowLeft = { [weak self] in self?.state.selectPrev() }
        win.onArrowRight = { [weak self] in self?.state.selectNext() }
        win.onEscape = { [weak self] in self?.hide() }
        win.onEnter = { [weak self] in
            if let m = self?.state.currentMark { self?.pickMark(m) }
        }

        self.window = win
    }

    private func pickMark(_ mark: MarkedWindow) {
        WindowHighlighter.shared.dismiss()
        uninstallCycleMonitor()
        // Order out instantly (no fade) so the target window can come forward cleanly.
        window?.orderOut(nil)
        isHiding = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak store] in
            // Smart focus — does auto-rebind retry; on permanent failure the
            // store unbinds the mark (it stays in the list, ready to rebind).
            _ = store?.focusMark(id: mark.id)
        }
    }

    deinit {
        if let obs = resignKeyObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }
}
