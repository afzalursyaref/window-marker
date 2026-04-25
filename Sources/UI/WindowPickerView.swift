import SwiftUI
import AppKit

struct WindowPickerView: View {
    @ObservedObject var store: MarkStore
    /// When non-nil, the picker is in "rebind" mode: instead of creating a new mark,
    /// it updates the given mark's bound window.
    var rebindTarget: MarkedWindow?
    var onClose: () -> Void

    @State private var windows: [WindowInfo] = []
    @State private var selection: WindowInfo.ID?
    @State private var query: String = ""
    @State private var label: String = ""
    @State private var hotkey: HotkeyBinding?
    @State private var refreshTimer: Timer?
    @State private var lastSavedLabel: String?
    @State private var feedbackResetWork: DispatchWorkItem?

    private var isRebinding: Bool { rebindTarget != nil }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            HStack(spacing: 0) {
                listSection
                    .frame(minWidth: 380)
                Divider()
                detailSection
                    .frame(width: 280)
            }
            Divider()
            footer
        }
        .frame(minWidth: 700, minHeight: 480)
        .onAppear {
            refresh()
            // Pre-fill label + hotkey when rebinding so user keeps existing config.
            if let target = rebindTarget {
                label = target.label
                hotkey = target.hotkey
            }
            refreshTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { _ in
                refresh()
            }
        }
        .onDisappear {
            refreshTimer?.invalidate()
            refreshTimer = nil
        }
    }

    private var header: some View {
        HStack {
            Image(systemName: isRebinding ? "arrow.triangle.2.circlepath" : "macwindow.on.rectangle")
                .foregroundColor(.accentColor)
            if let target = rebindTarget {
                Text("Re-bind: ")
                    .font(.headline)
                    + Text("\"\(target.label)\"")
                    .font(.headline.weight(.semibold))
                    .foregroundColor(.accentColor)
            } else {
                Text("Pilih window untuk di-mark")
                    .font(.headline)
            }
            Spacer()
            TextField("Cari aplikasi atau judul…", text: $query)
                .textFieldStyle(.roundedBorder)
                .frame(width: 240)
            Button {
                refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .help("Refresh daftar window")
        }
        .padding(12)
    }

    private var filtered: [WindowInfo] {
        if query.isEmpty { return windows }
        let q = query.lowercased()
        return windows.filter {
            $0.appName.lowercased().contains(q) || $0.displayTitle.lowercased().contains(q)
        }
    }

    private var listSection: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(groupedByApp(), id: \.0) { group in
                    appHeader(group.0)
                    ForEach(group.1) { w in
                        pickerRow(for: w)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func appHeader(_ name: String) -> some View {
        Text(name)
            .font(.subheadline.weight(.semibold))
            .foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 4)
    }

    @ViewBuilder
    private func pickerRow(for w: WindowInfo) -> some View {
        let isSelected = (selection == w.id)
        HStack(spacing: 8) {
            if let icon = w.icon {
                Image(nsImage: icon).resizable().frame(width: 18, height: 18)
            }
            Text(w.displayTitle)
                .lineLimit(1)
            Spacer(minLength: 8)
            if isMarked(w) {
                Image(systemName: "bookmark.fill")
                    .foregroundColor(.accentColor)
                    .help("Sudah di-mark")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .background(isSelected ? Color.accentColor.opacity(0.18) : Color.clear)
        .onTapGesture {
            selectWindow(w)
        }
    }

    private func selectWindow(_ w: WindowInfo) {
        selection = w.id
        label = suggestLabel(for: w)
        // Preview-focus the target window so the user can verify their pick visually.
        _ = WindowFocusController.focus(cgWindowID: w.cgWindowID, pid: w.pid)
        // Glowing border around the target so the user instantly sees which one was picked.
        WindowHighlighter.shared.highlight(cgBounds: w.bounds)
        // Bring the picker back so the user can keep choosing / typing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private var detailSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Detail").font(.headline)
            if let w = selectedWindow {
                HStack(alignment: .top, spacing: 10) {
                    if let icon = w.icon {
                        Image(nsImage: icon)
                            .resizable().frame(width: 36, height: 36)
                    }
                    VStack(alignment: .leading) {
                        Text(w.appName).font(.subheadline.weight(.semibold))
                        Text(w.displayTitle)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(3)
                        if !w.isOnScreen {
                            Label("Tersembunyi / minimized", systemImage: "eye.slash")
                                .font(.caption2)
                                .foregroundColor(.orange)
                        }
                    }
                    Spacer()
                }

                Divider()

                Text("Label")
                    .font(.subheadline.weight(.medium))
                TextField("misal: Dashboard SIPD", text: $label)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { saveMark() }

                Text("Shortcut (opsional)")
                    .font(.subheadline.weight(.medium))
                HotkeyRecorder(binding: $hotkey)

                Spacer()
                Button {
                    selectWindow(w)
                } label: {
                    Label("Fokuskan window ini (preview)", systemImage: "eye")
                }
                .buttonStyle(.bordered)
            } else {
                Spacer()
                Text("Pilih window dari daftar di sebelah kiri.\nWindow akan otomatis di-fokus untuk preview.")
                    .multilineTextAlignment(.center)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity)
                Spacer()
            }
        }
        .padding(12)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Text("\(filtered.count) window")
                .font(.caption)
                .foregroundColor(.secondary)
            if let lastSavedLabel {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    Text("\"\(lastSavedLabel)\" berhasil di-mark")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .transition(.opacity)
            }
            Spacer()
            Button("Tutup") { onClose() }
                .keyboardShortcut(.cancelAction)
            Button {
                saveMark()
            } label: {
                Label(isRebinding ? "Re-bind" : "Mark",
                      systemImage: isRebinding ? "arrow.triangle.2.circlepath" : "bookmark.fill")
            }
            .keyboardShortcut(.defaultAction)
            .disabled(selectedWindow == nil || label.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(12)
    }

    private var selectedWindow: WindowInfo? {
        guard let id = selection else { return nil }
        return windows.first(where: { $0.id == id })
    }

    private func groupedByApp() -> [(String, [WindowInfo])] {
        let grouped = Dictionary(grouping: filtered, by: { $0.appName })
        return grouped.sorted { $0.key.lowercased() < $1.key.lowercased() }
    }

    private func isMarked(_ w: WindowInfo) -> Bool {
        store.marks.contains { $0.cgWindowID == w.cgWindowID }
    }

    private func suggestLabel(for w: WindowInfo) -> String {
        if !w.title.isEmpty { return w.title }
        return w.appName
    }

    private func refresh() {
        let myPID = ProcessInfo.processInfo.processIdentifier
        let newWindows = WindowEnumerator.listAllWindows(excludingPID: myPID)
        // Only reassign if something actually changed — avoids forcing the
        // list to re-render on every 2s tick.
        if !sameStructure(newWindows, windows) {
            windows = newWindows
        }
        if let sel = selection, !windows.contains(where: { $0.id == sel }) {
            selection = nil
            label = ""
            hotkey = nil
        }
    }

    private func sameStructure(_ a: [WindowInfo], _ b: [WindowInfo]) -> Bool {
        guard a.count == b.count else { return false }
        for (x, y) in zip(a, b) {
            if x.cgWindowID != y.cgWindowID || x.title != y.title || x.appName != y.appName {
                return false
            }
        }
        return true
    }

    private func saveMark() {
        guard let w = selectedWindow else { return }
        let trimmed = label.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }

        if let target = rebindTarget {
            // Rebind mode: update existing mark + close picker.
            store.rebind(id: target.id, to: w, newLabel: trimmed)
            onClose()
            return
        }

        let mark = MarkedWindow(label: trimmed, from: w, hotkey: hotkey)
        store.add(mark)

        // Reset form so the user can keep marking more windows without reopening the picker.
        selection = nil
        label = ""
        hotkey = nil

        // Show success feedback for ~2.5s.
        withAnimation(.easeOut(duration: 0.18)) {
            lastSavedLabel = trimmed
        }
        feedbackResetWork?.cancel()
        let work = DispatchWorkItem {
            withAnimation(.easeOut(duration: 0.25)) {
                lastSavedLabel = nil
            }
        }
        feedbackResetWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: work)
    }
}

