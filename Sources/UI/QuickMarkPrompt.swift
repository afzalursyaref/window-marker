import AppKit
import SwiftUI

/// Tiny Spotlight-style overlay that captures a label for the currently-focused
/// window and creates a mark — without going through the full picker.
final class QuickMarkPromptController {
    private weak var store: MarkStore?
    private var window: QuickMarkPanel?
    private var resignObserver: NSObjectProtocol?

    init(store: MarkStore) {
        self.store = store
    }

    func show() {
        guard let store else { return }

        // Capture the window that was focused BEFORE we activate ourselves.
        let myPID = ProcessInfo.processInfo.processIdentifier
        guard let target = WindowEnumerator.currentlyFocusedWindow(excludingPID: myPID) else {
            HUDOverlay.shared.show(
                symbolName: "exclamationmark.circle",
                caption: "Tidak ada window aktif untuk di-mark"
            )
            return
        }

        if window == nil { createWindow(store: store) }
        guard let window else { return }

        if let view = window.contentViewController as? NSHostingController<QuickMarkPromptView> {
            view.rootView = makeView(store: store, target: target)
        }

        // Center on screen, slightly above middle.
        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let f = screen.visibleFrame
            let size = window.frame.size
            let x = f.midX - size.width / 2
            let y = f.midY - size.height / 2 + f.height * 0.10
            window.setFrameOrigin(NSPoint(x: x, y: y))
        }

        NSApp.activate(ignoringOtherApps: true)
        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            window.animator().alphaValue = 1.0
        }

        if resignObserver == nil {
            resignObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in self?.hide() }
        }
    }

    func hide() {
        guard let window else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.10
            window.animator().alphaValue = 0
        }, completionHandler: {
            window.orderOut(nil)
        })
    }

    private func createWindow(store: MarkStore) {
        let panel = QuickMarkPanel(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 200),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true

        // Placeholder content; replaced on each show() with actual target.
        let placeholder = makeView(
            store: store,
            target: WindowInfo(
                cgWindowID: 0, pid: 0, appName: "", bundleIdentifier: nil,
                title: "", bounds: .zero, isOnScreen: false
            )
        )
        panel.contentViewController = NSHostingController(rootView: placeholder)
        panel.onEscape = { [weak self] in self?.hide() }
        self.window = panel
    }

    private func makeView(store: MarkStore, target: WindowInfo) -> QuickMarkPromptView {
        QuickMarkPromptView(
            target: target,
            groups: store.groups,
            onCommit: { [weak self] label, hotkey, groupID in
                let mark = MarkedWindow(label: label, from: target, hotkey: hotkey, groupID: groupID)
                store.add(mark)
                self?.hide()
                HUDOverlay.shared.show(
                    symbolName: "bookmark.fill",
                    caption: "Mark dibuat: \(label)"
                )
            },
            onCancel: { [weak self] in self?.hide() }
        )
    }
}

/// NSPanel that becomes key (so TextField gets input) but intercepts Escape.
final class QuickMarkPanel: NSPanel {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 53 /* Escape */ {
            onEscape?()
            return
        }
        super.sendEvent(event)
    }
}

/// SwiftUI body of the Quick-mark prompt.
struct QuickMarkPromptView: View {
    let target: WindowInfo
    let groups: [MarkGroup]
    var onCommit: (_ label: String, _ hotkey: HotkeyBinding?, _ groupID: UUID?) -> Void
    var onCancel: () -> Void

    @State private var label: String = ""
    @State private var hotkey: HotkeyBinding?
    @State private var selectedGroupID: UUID?
    @FocusState private var labelFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.3)
            inputArea
            Divider().opacity(0.3)
            footer
        }
        .frame(width: 540)
        .background(VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
        .onAppear {
            // Pre-fill label with the window title (or app name fallback).
            let trimmed = target.title.trimmingCharacters(in: .whitespaces)
            label = trimmed.isEmpty ? target.appName : trimmed
            labelFocused = true
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            if let icon = target.icon {
                Image(nsImage: icon).resizable().frame(width: 28, height: 28)
            } else {
                Image(systemName: "macwindow")
                    .frame(width: 28, height: 28)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Mark window aktif")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                Text(target.appName + " · " + target.displayTitle)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var inputArea: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Label")
                    .font(.caption.weight(.medium))
                    .foregroundColor(.secondary)
                    .frame(width: 60, alignment: .leading)
                TextField("misal: Dashboard SIPD", text: $label)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($labelFocused)
                    .onSubmit { commit() }
            }
            HStack {
                Text("Shortcut")
                    .font(.caption.weight(.medium))
                    .foregroundColor(.secondary)
                    .frame(width: 60, alignment: .leading)
                HotkeyRecorder(binding: $hotkey)
                Spacer()
                if !groups.isEmpty {
                    groupPicker
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var groupPicker: some View {
        Menu {
            Button {
                selectedGroupID = nil
            } label: {
                if selectedGroupID == nil {
                    Label("Tanpa grup", systemImage: "checkmark")
                } else {
                    Text("Tanpa grup")
                }
            }
            Divider()
            ForEach(groups) { g in
                Button {
                    selectedGroupID = g.id
                } label: {
                    if selectedGroupID == g.id {
                        Label(g.name, systemImage: "checkmark")
                    } else {
                        Text(g.name)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "folder")
                Text(currentGroupName).lineLimit(1)
            }
            .font(.caption)
            .frame(maxWidth: 130)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var currentGroupName: String {
        if let id = selectedGroupID, let g = groups.first(where: { $0.id == id }) { return g.name }
        return "Grup…"
    }

    private var footer: some View {
        HStack(spacing: 10) {
            hint("↩", "Mark")
            hint("⎋", "Batal")
            Spacer()
            Button("Batal") { onCancel() }
                .keyboardShortcut(.cancelAction)
            Button {
                commit()
            } label: {
                Label("Mark", systemImage: "bookmark.fill")
            }
            .keyboardShortcut(.defaultAction)
            .disabled(label.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func hint(_ key: String, _ desc: String) -> some View {
        HStack(spacing: 3) {
            Text(key)
                .font(.caption2.monospaced())
                .padding(.horizontal, 5).padding(.vertical, 1)
                .background(Color.white.opacity(0.14))
                .cornerRadius(4)
            Text(desc).font(.caption).foregroundColor(.secondary)
        }
    }

    private func commit() {
        let trimmed = label.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        onCommit(trimmed, hotkey, selectedGroupID)
    }
}

/// Helper that mirrors the VisualEffectBlur used in SwitcherView (keep them
/// independent so this file is self-contained).
private struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = blendingMode
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
