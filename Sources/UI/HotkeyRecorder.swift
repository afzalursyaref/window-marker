import SwiftUI
import AppKit
import Carbon.HIToolbox

/// A SwiftUI control that records a keyboard shortcut.
/// Click to focus → press the desired combo → it's captured.
struct HotkeyRecorder: View {
    @Binding var binding: HotkeyBinding?
    var onChange: (HotkeyBinding?) -> Void = { _ in }

    var body: some View {
        HStack(spacing: 8) {
            HotkeyRecorderRepresentable(binding: $binding, onChange: onChange)
                .frame(minWidth: 130, minHeight: 24)
            if binding != nil {
                Button {
                    binding = nil
                    onChange(nil)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Hapus shortcut")
            }
        }
    }
}

private struct HotkeyRecorderRepresentable: NSViewRepresentable {
    @Binding var binding: HotkeyBinding?
    var onChange: (HotkeyBinding?) -> Void

    func makeNSView(context: Context) -> HotkeyRecorderNSView {
        let v = HotkeyRecorderNSView()
        v.binding = binding
        v.onChange = { hk in
            self.binding = hk
            onChange(hk)
        }
        return v
    }

    func updateNSView(_ nsView: HotkeyRecorderNSView, context: Context) {
        nsView.binding = binding
        nsView.needsDisplay = true
    }
}

final class HotkeyRecorderNSView: NSView {
    var binding: HotkeyBinding?
    var onChange: ((HotkeyBinding?) -> Void)?
    private var isRecording = false

    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.borderWidth = 1
        updateBorder()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.borderWidth = 1
        updateBorder()
    }

    private func updateBorder() {
        layer?.borderColor = (isRecording
            ? NSColor.controlAccentColor.cgColor
            : NSColor.separatorColor.cgColor)
        layer?.backgroundColor = (isRecording
            ? NSColor.controlAccentColor.withAlphaComponent(0.1).cgColor
            : NSColor.controlBackgroundColor.cgColor)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        isRecording = true
        updateBorder()
        needsDisplay = true
    }

    override func becomeFirstResponder() -> Bool {
        isRecording = true
        updateBorder()
        needsDisplay = true
        return true
    }

    override func resignFirstResponder() -> Bool {
        isRecording = false
        updateBorder()
        needsDisplay = true
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else { return super.keyDown(with: event) }
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var carbonMods: UInt32 = 0
        if mods.contains(.command) { carbonMods |= UInt32(cmdKey) }
        if mods.contains(.shift) { carbonMods |= UInt32(shiftKey) }
        if mods.contains(.option) { carbonMods |= UInt32(optionKey) }
        if mods.contains(.control) { carbonMods |= UInt32(controlKey) }

        // Require at least one modifier to avoid stealing plain keys.
        guard carbonMods != 0 else {
            NSSound.beep()
            return
        }
        let keyCode = UInt32(event.keyCode)
        let new = HotkeyBinding(keyCode: keyCode, modifiers: carbonMods)
        binding = new
        onChange?(new)
        window?.makeFirstResponder(nil)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let label: String
        if isRecording {
            label = "Tekan kombinasi…"
        } else if let b = binding {
            label = b.displayString
        } else {
            label = "Klik untuk set"
        }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.labelColor
        ]
        let str = NSAttributedString(string: label, attributes: attrs)
        let size = str.size()
        let pt = NSPoint(
            x: (bounds.width - size.width) / 2,
            y: (bounds.height - size.height) / 2
        )
        str.draw(at: pt)
    }
}
