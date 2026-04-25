import SwiftUI
import AppKit

struct PreferencesView: View {
    @ObservedObject var store: MarkStore
    @ObservedObject var hotkeyCoordinator: HotkeyCoordinator
    var onCloseRequest: () -> Void
    var onRebindRequest: (MarkedWindow) -> Void
    var onMiniBarToggle: (Bool) -> Void

    var body: some View {
        TabView {
            MarksTab(
                store: store,
                coordinator: hotkeyCoordinator,
                onRebindRequest: onRebindRequest
            )
            .tabItem { Label("Marks", systemImage: "bookmark.fill") }
            GroupsTab(store: store)
                .tabItem { Label("Grup", systemImage: "folder.fill") }
            GeneralTab(coordinator: hotkeyCoordinator, onMiniBarToggle: onMiniBarToggle)
                .tabItem { Label("Umum", systemImage: "gearshape") }
            ShortcutsTab(coordinator: hotkeyCoordinator)
                .tabItem { Label("Shortcut", systemImage: "command") }
        }
        .frame(minWidth: 720, minHeight: 600)
    }
}

// MARK: - Groups Tab

private struct GroupsTab: View {
    @ObservedObject var store: MarkStore
    @State private var newName: String = ""
    @State private var newSymbol: String = "folder.fill"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            addCard
            if store.groups.isEmpty {
                emptyState
            } else {
                groupsList
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Kelola Grup")
                    .font(.headline)
                Spacer()
                if !store.groups.isEmpty {
                    Text("\(store.groups.count) grup")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            Text("Kelompokkan mark berdasarkan konteks (Kerja, Personal, dll). Filter grup aktif lewat menu bar atau cycle dengan **⌃⌥]** / **⌃⌥[**.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    private var addCard: some View {
        HStack(spacing: 10) {
            SymbolPickerButton(symbol: $newSymbol)
                .frame(width: 38, height: 38)
            TextField("Nama grup baru…", text: $newName)
                .textFieldStyle(.roundedBorder)
                .onSubmit { commitNewGroup() }
            Button {
                commitNewGroup()
            } label: {
                Label("Tambah", systemImage: "plus")
            }
            .keyboardShortcut(.defaultAction)
            .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    private var groupsList: some View {
        List {
            ForEach(store.groups) { group in
                GroupRow(group: group, store: store)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
            }
            .onMove { from, to in
                store.moveGroups(fromOffsets: from, toOffset: to)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .frame(maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 44))
                .foregroundColor(.secondary)
            Text("Belum ada grup")
                .font(.title3.weight(.medium))
                .foregroundColor(.secondary)
            Text("Buat grup di kolom atas untuk mulai mengelompokkan mark.")
                .font(.callout)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func commitNewGroup() {
        let trimmed = newName.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        _ = store.addGroup(name: trimmed, symbolName: newSymbol)
        newName = ""
        newSymbol = "folder.fill"
    }
}

private struct GroupRow: View {
    let group: MarkGroup
    @ObservedObject var store: MarkStore

    @State private var name: String
    @State private var symbol: String

    init(group: MarkGroup, store: MarkStore) {
        self.group = group
        self._store = ObservedObject(wrappedValue: store)
        self._name = State(initialValue: group.name)
        self._symbol = State(initialValue: group.symbolName)
    }

    private var memberCount: Int { store.count(in: group.id) }
    private var isActive: Bool { store.activeFilter == .group(group.id) }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            dragHandle
            SymbolPickerButton(symbol: $symbol)
                .frame(width: 38, height: 38)
            content
            Spacer(minLength: 8)
            if isActive { activeBadge }
            actionButtons
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(rowBackground)
        .onChange(of: name) { _, _ in commitName() }
        .onChange(of: symbol) { _, newValue in
            store.setGroupSymbol(id: group.id, symbolName: newValue)
        }
    }

    private var dragHandle: some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 11))
            .foregroundColor(.secondary.opacity(0.55))
            .help("Drag untuk pindah urutan")
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Nama grup", text: $name)
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .semibold))
                .onSubmit { commitName() }
            HStack(spacing: 6) {
                Text("\(memberCount) mark")
                    .font(.caption)
                    .foregroundColor(.secondary)
                if memberCount == 0 {
                    Text("·")
                        .foregroundColor(.secondary)
                        .font(.caption)
                    Text("kosong")
                        .font(.caption2)
                        .foregroundColor(.secondary.opacity(0.7))
                }
            }
        }
    }

    private var activeBadge: some View {
        HStack(spacing: 3) {
            Image(systemName: "circle.fill").font(.system(size: 6))
            Text("aktif")
        }
        .font(.caption2.weight(.semibold))
        .foregroundColor(.accentColor)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.accentColor.opacity(0.18)))
    }

    private var actionButtons: some View {
        Button(role: .destructive) {
            store.removeGroup(id: group.id)
        } label: {
            Image(systemName: "trash")
                .font(.system(size: 13))
                .frame(width: 26, height: 26)
                .foregroundColor(.red.opacity(0.85))
        }
        .buttonStyle(.plain)
        .help("Hapus grup (mark di dalamnya jadi Tanpa grup)")
    }

    private var rowBackground: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(isActive
                  ? Color.accentColor.opacity(0.07)
                  : Color(nsColor: .controlBackgroundColor))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(
                        isActive ? Color.accentColor.opacity(0.4) : Color.clear,
                        lineWidth: 1
                    )
            )
    }

    private func commitName() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed != group.name else { return }
        store.renameGroup(id: group.id, to: trimmed)
    }
}

/// Reusable button that shows an SF Symbol and opens a curated grid picker on click.
private struct SymbolPickerButton: View {
    @Binding var symbol: String
    @State private var isPresented = false

    static let availableSymbols: [String] = [
        "folder.fill", "briefcase.fill", "star.fill", "bookmark.fill", "heart.fill", "bolt.fill",
        "house.fill", "person.fill", "person.2.fill", "gear", "doc.fill", "envelope.fill",
        "bubble.left.fill", "camera.fill", "music.note", "paintpalette.fill", "gamecontroller.fill", "moon.fill",
        "sun.max.fill", "leaf.fill", "cup.and.saucer.fill", "hammer.fill", "wrench.adjustable.fill", "graduationcap.fill",
        "tag.fill", "flag.fill", "pin.fill", "globe", "cart.fill", "creditcard.fill"
    ]

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.accentColor)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.accentColor.opacity(0.15))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .help("Pilih icon")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            symbolGrid
        }
    }

    private var symbolGrid: some View {
        let columns = Array(repeating: GridItem(.fixed(36), spacing: 4), count: 6)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Pilih icon")
                .font(.headline)
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Self.availableSymbols, id: \.self) { sym in
                    Button {
                        symbol = sym
                        isPresented = false
                    } label: {
                        Image(systemName: sym)
                            .font(.system(size: 15))
                            .frame(width: 32, height: 32)
                            .foregroundColor(symbol == sym ? .accentColor : .primary)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(symbol == sym
                                          ? Color.accentColor.opacity(0.22)
                                          : Color.clear)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(
                                        symbol == sym ? Color.accentColor : Color.clear,
                                        lineWidth: 1.5
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .help(sym)
                }
            }
        }
        .padding(12)
        .frame(width: 256)
    }
}

// MARK: - General Tab

private struct GeneralTab: View {
    @ObservedObject var coordinator: HotkeyCoordinator
    var onMiniBarToggle: (Bool) -> Void
    @State private var launchAtLogin: Bool = LoginItemManager.isEnabled
    @State private var launchStatus: String = LoginItemManager.statusDescription
    @State private var autoNumbered: Bool = true
    @State private var miniBarVisible: Bool = MiniBarWindowController.isVisibleSetting
    @State private var loginErrorMessage: String?

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $launchAtLogin) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Jalankan otomatis saat login")
                        Text("Status: \(launchStatus)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .onChange(of: launchAtLogin) { _, newValue in
                    do {
                        try LoginItemManager.setEnabled(newValue)
                        loginErrorMessage = nil
                    } catch {
                        loginErrorMessage = error.localizedDescription
                        // revert toggle
                        launchAtLogin = LoginItemManager.isEnabled
                    }
                    launchStatus = LoginItemManager.statusDescription
                }
                if let loginErrorMessage {
                    Text(loginErrorMessage)
                        .font(.caption)
                        .foregroundColor(.red)
                }
            } header: {
                Text("Startup").font(.headline)
            } footer: {
                Text("Jika status “Butuh persetujuan”, buka System Settings → General → Login Items lalu aktifkan Window Marker.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section {
                Toggle(isOn: $autoNumbered) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Auto-shortcut ⌘⌥1 – ⌘⌥9 untuk 9 mark teratas")
                        Text("Saat reorder mark, shortcut otomatis berpindah mengikuti urutan baru.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .onChange(of: autoNumbered) { _, newValue in
                    coordinator.isAutoNumberedEnabled = newValue
                }
            } header: {
                Text("Shortcut Cepat").font(.headline)
            } footer: {
                Text("Shortcut manual yang sudah di-set di tab Marks tetap diutamakan; auto-shortcut hanya mengisi slot yang kosong.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section {
                Toggle(isOn: $miniBarVisible) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tampilkan floating mini-bar")
                        Text("Bar kecil melayang di atas semua window — klik icon untuk fokus mark.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .onChange(of: miniBarVisible) { _, newValue in
                    onMiniBarToggle(newValue)
                }
            } header: {
                Text("Mini-bar").font(.headline)
            } footer: {
                Text("Drag handle ≡ di kiri untuk pindahkan posisi. Mini-bar otomatis ikut filter grup aktif.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            launchAtLogin = LoginItemManager.isEnabled
            launchStatus = LoginItemManager.statusDescription
            autoNumbered = coordinator.isAutoNumberedEnabled
            miniBarVisible = MiniBarWindowController.isVisibleSetting
        }
    }
}

// MARK: - Marks Tab

private struct MarksTab: View {
    @ObservedObject var store: MarkStore
    @ObservedObject var coordinator: HotkeyCoordinator
    var onRebindRequest: (MarkedWindow) -> Void

    private var unboundCount: Int {
        store.marks.filter { !$0.isBound }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Daftar Marked Windows")
                    .font(.headline)
                Spacer()
                if unboundCount > 0 {
                    Text("\(unboundCount) tidak aktif")
                        .font(.caption)
                        .foregroundColor(.orange)
                }
                Text("\(store.marks.count) mark")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            if store.marks.isEmpty {
                emptyState
            } else {
                Text("Drag baris untuk mengubah urutan, atau pakai tombol ↑ ↓ di setiap baris.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                marksList
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var marksList: some View {
        List {
            ForEach(Array(store.marks.enumerated()), id: \.element.id) { (index, mark) in
                MarkRow(
                    mark: mark,
                    index: index,
                    store: store,
                    coordinator: coordinator,
                    onRebindRequest: onRebindRequest
                )
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                .listRowBackground(Color.clear)
            }
            .onMove { from, to in
                store.move(fromOffsets: from, toOffset: to)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .frame(maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "bookmark.slash")
                .font(.system(size: 44))
                .foregroundColor(.secondary)
            Text("Belum ada window yang di-mark")
                .font(.title3)
                .foregroundColor(.secondary)
            Text("Buka picker dari menu bar atau tekan shortcut global untuk mulai mark window.")
                .font(.callout)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Shortcuts Tab

private struct ShortcutsTab: View {
    @ObservedObject var coordinator: HotkeyCoordinator

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Shortcut Global")
                .font(.headline)

            VStack(spacing: 8) {
                ForEach(GlobalHotkeyAction.allCases) { action in
                    GlobalHotkeyRow(action: action, coordinator: coordinator)
                }
            }

            Text("Klik kotak shortcut, lalu tekan kombinasi (wajib pakai modifier ⌘ / ⌥ / ⌃ / ⇧). Tombol **Default** mengembalikan ke nilai bawaan.")
                .font(.caption)
                .foregroundColor(.secondary)

            Spacer()
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct GlobalHotkeyRow: View {
    let action: GlobalHotkeyAction
    @ObservedObject var coordinator: HotkeyCoordinator

    @State private var binding: HotkeyBinding?

    var body: some View {
        HStack(spacing: 12) {
            Text(action.displayName)
                .frame(maxWidth: .infinity, alignment: .leading)
            HotkeyRecorder(binding: $binding) { newValue in
                coordinator.setHotkey(newValue, for: action)
            }
            Button {
                let def = action.defaultBinding
                binding = def
                coordinator.setHotkey(def, for: action)
            } label: {
                Text("Default")
                    .font(.caption)
            }
            .buttonStyle(.bordered)
            .help("Reset ke nilai default")
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .onAppear {
            binding = coordinator.currentHotkey(for: action)
        }
    }
}

// MARK: - Mark row

private struct MarkRow: View {
    let mark: MarkedWindow
    let index: Int
    @ObservedObject var store: MarkStore
    @ObservedObject var coordinator: HotkeyCoordinator
    var onRebindRequest: (MarkedWindow) -> Void

    @State private var label: String
    @State private var hotkey: HotkeyBinding?
    @State private var isEditingHotkey = false

    init(
        mark: MarkedWindow,
        index: Int,
        store: MarkStore,
        coordinator: HotkeyCoordinator,
        onRebindRequest: @escaping (MarkedWindow) -> Void
    ) {
        self.mark = mark
        self.index = index
        self._store = ObservedObject(wrappedValue: store)
        self._coordinator = ObservedObject(wrappedValue: coordinator)
        self.onRebindRequest = onRebindRequest
        self._label = State(initialValue: mark.label)
        self._hotkey = State(initialValue: mark.hotkey)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            dragHandle
            iconView
            content
            Spacer(minLength: 8)
            shortcutChip
            actionButtons
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(rowBackground)
        .opacity(mark.isBound ? 1.0 : 0.92)
        .onChange(of: label) { _, _ in commitLabel() }
    }

    // MARK: - Pieces

    private var dragHandle: some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 11))
            .foregroundColor(.secondary.opacity(0.55))
            .help("Drag untuk pindah urutan")
    }

    private var iconView: some View {
        Group {
            if let img = liveIcon ?? bundleIcon {
                Image(nsImage: img).resizable()
            } else {
                Image(systemName: "macwindow")
                    .resizable()
                    .padding(8)
                    .foregroundColor(.secondary)
            }
        }
        .frame(width: 38, height: 38)
        .opacity(mark.isBound ? 1.0 : 0.55)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Label", text: $label)
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .semibold))
                .onSubmit { commitLabel() }
            metadataRow
        }
    }

    private var metadataRow: some View {
        HStack(spacing: 6) {
            Text(mark.appName)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)

            if !mark.isBound {
                badgeChip(
                    "tidak aktif",
                    system: "exclamationmark.triangle.fill",
                    color: .orange
                )
            }

            groupChip

            if let dl = displayLabel {
                badgeChip(dl, system: "display", color: .secondary)
            }
        }
    }

    private var groupChip: some View {
        Menu {
            Button {
                store.assignMark(mark.id, toGroup: nil)
            } label: {
                if mark.groupID == nil {
                    Label("Tanpa grup", systemImage: "checkmark")
                } else {
                    Text("Tanpa grup")
                }
            }
            if !store.groups.isEmpty { Divider() }
            ForEach(store.groups) { g in
                Button {
                    store.assignMark(mark.id, toGroup: g.id)
                } label: {
                    if mark.groupID == g.id {
                        Label(g.name, systemImage: "checkmark")
                    } else {
                        Text(g.name)
                    }
                }
            }
        } label: {
            badgeChip(
                currentGroupName,
                system: mark.groupID == nil ? "folder" : "folder.fill",
                color: mark.groupID == nil ? .secondary : .accentColor
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Pindahkan ke grup")
    }

    private var shortcutChip: some View {
        let manual = mark.hotkey
        let auto = coordinator.autoNumberedHotkey(forMarkAt: index)
        let effective = manual ?? auto

        return Button {
            isEditingHotkey.toggle()
        } label: {
            HStack(spacing: 4) {
                if let hk = effective {
                    Text(hk.displayString)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                    if manual == nil {
                        Text("auto")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(.secondary)
                    }
                } else {
                    Image(systemName: "command").font(.system(size: 10))
                    Text("Set shortcut")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(manual != nil
                          ? Color.accentColor.opacity(0.18)
                          : Color.secondary.opacity(0.12))
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        manual != nil ? Color.accentColor.opacity(0.5) : Color.clear,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .popover(isPresented: $isEditingHotkey, arrowEdge: .bottom) {
            hotkeyEditor
        }
        .help(manual == nil
              ? "Klik untuk set shortcut khusus"
              : "Shortcut khusus untuk mark ini — klik untuk edit")
    }

    private var hotkeyEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Shortcut untuk \"\(mark.label)\"")
                .font(.headline)
            HotkeyRecorder(binding: $hotkey) { newValue in
                store.setHotkey(for: mark.id, hotkey: newValue)
            }
            if mark.hotkey == nil,
               let auto = coordinator.autoNumberedHotkey(forMarkAt: index) {
                Text("Tanpa shortcut khusus, mark ini pakai auto-shortcut **\(auto.displayString)** (slot #\(index + 1)).")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Selesai") { isEditingHotkey = false }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(14)
        .frame(width: 280)
    }

    private var actionButtons: some View {
        HStack(spacing: 2) {
            if mark.isBound {
                iconButton(system: "eye", help: "Fokuskan window") {
                    _ = store.focusMark(id: mark.id)
                }
            } else {
                iconButton(system: "magnifyingglass", help: "Pilih ulang window") {
                    onRebindRequest(mark)
                }
            }
            iconButton(system: "trash", help: "Hapus mark", destructive: true) {
                store.remove(id: mark.id)
            }
        }
    }

    @ViewBuilder
    private func iconButton(
        system: String,
        help: String,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.system(size: 13))
                .frame(width: 26, height: 26)
                .foregroundColor(destructive ? .red.opacity(0.85) : .secondary)
                .background(
                    Circle()
                        .fill(Color.secondary.opacity(0.001))  // hit area
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private var rowBackground: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(mark.isBound
                  ? Color(nsColor: .controlBackgroundColor)
                  : Color.orange.opacity(0.08))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(
                        mark.isBound ? Color.clear : Color.orange.opacity(0.25),
                        lineWidth: 1
                    )
            )
    }

    // MARK: - Helpers

    private var liveIcon: NSImage? {
        guard let app = NSRunningApplication(processIdentifier: mark.pid) else { return nil }
        return app.icon
    }

    private var bundleIcon: NSImage? {
        guard let bundleID = mark.bundleIdentifier,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    private var displayLabel: String? {
        WindowEnumerator.liveState(for: mark.cgWindowID).bounds.flatMap { bounds in
            WindowEnumerator.displayLabel(forCGBounds: bounds)
        }
    }

    private var currentGroupName: String {
        if let id = mark.groupID, let g = store.group(by: id) { return g.name }
        return "Grup"
    }

    private func commitLabel() {
        let trimmed = label.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed != mark.label else { return }
        var updated = mark
        updated.label = trimmed
        store.update(updated)
    }

    @ViewBuilder
    private func badgeChip(_ text: String, system: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: system).font(.system(size: 9))
            Text(text)
        }
        .font(.caption2)
        .foregroundColor(color)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(
            Capsule().fill(color.opacity(0.13))
        )
    }
}
