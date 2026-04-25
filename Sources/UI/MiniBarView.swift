import SwiftUI
import AppKit

/// SwiftUI view rendered inside the floating MiniBarPanel.
/// Layout: horizontal pill of buttons, one per visible mark, plus a small
/// drag handle on the leading edge for repositioning.
struct MiniBarView: View {
    @ObservedObject var store: MarkStore
    @ObservedObject var coordinator: HotkeyCoordinator
    var onPick: (MarkedWindow) -> Void

    var body: some View {
        HStack(spacing: 6) {
            dragHandle
            if store.visibleMarks.isEmpty {
                emptyState
            } else {
                ForEach(store.visibleMarks) { mark in
                    MarkButton(
                        mark: mark,
                        shortcut: coordinator.displayHotkey(for: mark),
                        action: { onPick(mark) }
                    )
                }
            }
            filterIndicator
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(.thinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color.white.opacity(0.1), lineWidth: 1)
        )
        .padding(2)  // leave shadow room
    }

    private var dragHandle: some View {
        Image(systemName: "line.3.horizontal")
            .font(.caption)
            .foregroundColor(.secondary)
            .padding(.horizontal, 4)
            .help("Drag untuk pindahkan posisi")
    }

    private var emptyState: some View {
        Text(store.activeFilter == .all
             ? "Belum ada mark"
             : "Tidak ada mark di grup ini")
            .font(.caption)
            .foregroundColor(.secondary)
            .padding(.horizontal, 8)
    }

    @ViewBuilder
    private var filterIndicator: some View {
        if store.activeFilter != .all {
            Divider().frame(height: 18)
            HStack(spacing: 3) {
                Image(systemName: "folder.fill").font(.system(size: 9))
                Text(store.activeFilterDisplayName)
                    .font(.caption)
                    .lineLimit(1)
            }
            .foregroundColor(.accentColor)
            .padding(.horizontal, 6)
        }
    }
}

private struct MarkButton: View {
    let mark: MarkedWindow
    let shortcut: HotkeyBinding?
    let action: () -> Void

    @State private var isHovering = false

    private var icon: NSImage? {
        if let app = NSRunningApplication(processIdentifier: mark.pid), let img = app.icon {
            return img
        }
        if let bundleID = mark.bundleIdentifier,
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return nil
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 20, height: 20)
                        .opacity(mark.isBound ? 1.0 : 0.45)
                } else {
                    Image(systemName: "macwindow")
                        .frame(width: 20, height: 20)
                }
                if isHovering {
                    Text(mark.label)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isHovering
                          ? Color.accentColor.opacity(0.25)
                          : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) { isHovering = hovering }
        }
        .help(tooltip)
    }

    private var tooltip: String {
        var parts = ["\(mark.label)  •  \(mark.appName)"]
        if let shortcut { parts.append("Shortcut: \(shortcut.displayString)") }
        if !mark.isBound { parts.append("(tidak aktif)") }
        return parts.joined(separator: "\n")
    }
}
