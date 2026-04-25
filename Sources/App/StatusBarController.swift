import AppKit
import Combine

final class StatusBarController: NSObject, NSMenuDelegate {
    private let store: MarkStore
    private weak var appDelegate: AppDelegate?
    private weak var hotkeyCoordinator: HotkeyCoordinator?
    private let statusItem: NSStatusItem
    private var cancellables: Set<AnyCancellable> = []

    init(store: MarkStore, appDelegate: AppDelegate, hotkeyCoordinator: HotkeyCoordinator) {
        self.store = store
        self.appDelegate = appDelegate
        self.hotkeyCoordinator = hotkeyCoordinator
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        configureButton()
        rebuildMenu()
        store.didChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.rebuildMenu() }
            .store(in: &cancellables)
        // Rebuild whenever a global hotkey changes so menu shortcuts stay in sync.
        hotkeyCoordinator.$globalChangeCounter
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.rebuildMenu() }
            .store(in: &cancellables)
    }

    // MARK: - NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        let live = WindowEnumerator.liveWindowIDs()
        store.pruneMissing(liveIDs: live)
    }

    private func configureButton() {
        guard let button = statusItem.button else { return }
        let img = NSImage(systemSymbolName: "macwindow.on.rectangle", accessibilityDescription: "Window Marker")
        img?.isTemplate = true
        button.image = img
        button.toolTip = "Window Marker"
    }

    private func rebuildMenu() {
        let menu = NSMenu()
        menu.autoenablesItems = false

        // Group filter at the top — only shown when at least one user group exists.
        if !store.groups.isEmpty {
            menu.addItem(buildGroupFilterItem())
            menu.addItem(NSMenuItem.separator())
        }

        if store.marks.isEmpty {
            let empty = NSMenuItem(title: "Belum ada window yang di-mark", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            let visible = store.visibleMarks
            let activeMarks = visible.filter { $0.isBound }
            let unboundMarks = visible.filter { !$0.isBound }

            let headerTitle: String = {
                switch store.activeFilter {
                case .all:           return "Marked Windows"
                case .ungrouped:     return "Marked Windows — Tanpa grup"
                case .group(let id): return "Marked Windows — \(store.group(by: id)?.name ?? "?")"
                }
            }()
            let header = NSMenuItem(title: headerTitle, action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)

            if visible.isEmpty {
                let none = NSMenuItem(
                    title: "(grup ini kosong)",
                    action: nil, keyEquivalent: ""
                )
                none.isEnabled = false
                menu.addItem(none)
            } else if activeMarks.isEmpty {
                let none = NSMenuItem(
                    title: "(semua mark tidak aktif — buka pengaturan)",
                    action: nil, keyEquivalent: ""
                )
                none.isEnabled = false
                menu.addItem(none)
            } else {
                for mark in activeMarks {
                    menu.addItem(buildMarkItem(mark, enabled: true))
                }
            }

            // Show unbound marks in a sub-section so user knows they exist.
            if !unboundMarks.isEmpty {
                menu.addItem(NSMenuItem.separator())
                let unboundHeader = NSMenuItem(
                    title: "Tidak aktif (\(unboundMarks.count))",
                    action: nil, keyEquivalent: ""
                )
                unboundHeader.isEnabled = false
                menu.addItem(unboundHeader)
                for mark in unboundMarks {
                    menu.addItem(buildMarkItem(mark, enabled: false))
                }
            }
        }

        menu.addItem(NSMenuItem.separator())

        let switcher = NSMenuItem(
            title: "Buka Switcher…",
            action: #selector(openSwitcher),
            keyEquivalent: ""
        )
        switcher.target = self
        applyShortcut(.switcher, to: switcher)
        menu.addItem(switcher)

        let quickMark = NSMenuItem(
            title: "Quick-mark window aktif",
            action: #selector(quickMark),
            keyEquivalent: ""
        )
        quickMark.target = self
        applyShortcut(.quickMark, to: quickMark)
        menu.addItem(quickMark)

        let openPicker = NSMenuItem(
            title: "Mark Window Baru…",
            action: #selector(openPicker),
            keyEquivalent: ""
        )
        openPicker.target = self
        applyShortcut(.picker, to: openPicker)
        menu.addItem(openPicker)

        let manage = NSMenuItem(
            title: "Kelola Marks…",
            action: #selector(openPreferences),
            keyEquivalent: ""
        )
        manage.target = self
        applyShortcut(.preferences, to: manage)
        menu.addItem(manage)

        menu.addItem(NSMenuItem.separator())

        let quit = NSMenuItem(
            title: "Keluar Window Marker",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quit.target = self
        menu.addItem(quit)

        menu.delegate = self
        statusItem.menu = menu
    }

    private func buildGroupFilterItem() -> NSMenuItem {
        let parent = NSMenuItem(
            title: "Grup aktif: \(store.activeFilterDisplayName)",
            action: nil,
            keyEquivalent: ""
        )
        let submenu = NSMenu()

        // "Semua" — no filter.
        let all = NSMenuItem(
            title: "Semua  (\(store.marks.count))",
            action: #selector(setActiveFilterAll),
            keyEquivalent: ""
        )
        all.target = self
        if store.activeFilter == .all { all.state = .on }
        submenu.addItem(all)

        // "Tanpa grup" — distinct sentinel state now.
        let ungroupedCount = store.count(in: nil)
        if ungroupedCount > 0 {
            let item = NSMenuItem(
                title: "Tanpa grup  (\(ungroupedCount))",
                action: #selector(setActiveFilterUngrouped),
                keyEquivalent: ""
            )
            item.target = self
            if store.activeFilter == .ungrouped { item.state = .on }
            submenu.addItem(item)
        }

        if !store.groups.isEmpty { submenu.addItem(NSMenuItem.separator()) }
        for g in store.groups {
            let count = store.count(in: g.id)
            let item = NSMenuItem(
                title: "\(g.name)  (\(count))",
                action: #selector(setActiveGroupFilter(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = g.id
            if store.activeFilter == .group(g.id) { item.state = .on }
            if let img = NSImage(systemSymbolName: g.symbolName, accessibilityDescription: nil) {
                item.image = img
            }
            submenu.addItem(item)
        }

        submenu.addItem(NSMenuItem.separator())
        let manage = NSMenuItem(
            title: "Kelola grup…",
            action: #selector(openPreferences),
            keyEquivalent: ""
        )
        manage.target = self
        submenu.addItem(manage)

        parent.submenu = submenu
        return parent
    }

    @objc private func setActiveFilterAll() {
        store.setActiveFilter(.all)
    }

    @objc private func setActiveFilterUngrouped() {
        store.setActiveFilter(.ungrouped)
    }

    @objc private func setActiveGroupFilter(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        store.setActiveFilter(.group(id))
    }

    private func buildMarkItem(_ mark: MarkedWindow, enabled: Bool) -> NSMenuItem {
        let item = NSMenuItem(
            title: mark.label,
            action: enabled ? #selector(focusMark(_:)) : #selector(rebindMark(_:)),
            keyEquivalent: ""
        )
        item.target = self
        item.representedObject = mark.id
        item.isEnabled = true  // even unbound is clickable (opens rebind picker)

        let effectiveHK = hotkeyCoordinator?.displayHotkey(for: mark) ?? mark.hotkey
        var tooltipParts: [String] = [mark.appName]

        if enabled {
            let displayBadge = WindowEnumerator
                .liveState(for: mark.cgWindowID).bounds
                .flatMap { WindowEnumerator.displayLabel(forCGBounds: $0) }
            if let dl = displayBadge { tooltipParts.append(dl) }
            if let hk = effectiveHK {
                tooltipParts.insert("Shortcut: \(hk.displayString)", at: 0)
                item.keyEquivalent = KeyCodeMap.nsMenuKeyEquivalent(for: hk.keyCode)
                item.keyEquivalentModifierMask = hk.nsEventModifierFlags
            }
        } else {
            tooltipParts.append("klik untuk re-bind")
        }
        item.toolTip = tooltipParts.joined(separator: "  •  ")

        // Icon — try running app first, fallback to bundle URL even if not running.
        if let app = NSRunningApplication(processIdentifier: mark.pid),
           let icon = app.icon {
            item.image = resizeIcon(icon)
        } else if let bundleID = mark.bundleIdentifier,
                  let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            item.image = resizeIcon(NSWorkspace.shared.icon(forFile: url.path))
        }
        return item
    }

    private func resizeIcon(_ icon: NSImage) -> NSImage {
        let copy = icon.copy() as! NSImage
        copy.size = NSSize(width: 16, height: 16)
        return copy
    }

    @objc private func rebindMark(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let mark = store.mark(by: id) else { return }
        appDelegate?.showWindowPicker(rebindTarget: mark)
    }

    private func applyShortcut(_ action: GlobalHotkeyAction, to item: NSMenuItem) {
        guard let hk = hotkeyCoordinator?.currentHotkey(for: action) else {
            item.keyEquivalent = ""
            item.keyEquivalentModifierMask = []
            return
        }
        item.keyEquivalent = KeyCodeMap.nsMenuKeyEquivalent(for: hk.keyCode)
        item.keyEquivalentModifierMask = hk.nsEventModifierFlags
    }

    @objc private func focusMark(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let mark = store.mark(by: id) else { return }
        let result = store.focusMark(id: id)
        if case .failure(let err) = result {
            handleFocusError(err, markID: id, label: mark.label)
        }
    }

    @objc private func openSwitcher() {
        appDelegate?.showSwitcher()
    }

    @objc private func openPicker() {
        appDelegate?.showWindowPicker()
    }

    @objc private func quickMark() {
        appDelegate?.showQuickMark()
    }

    @objc private func openPreferences() {
        appDelegate?.showPreferences()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func handleFocusError(_ err: WindowFocusError, markID: UUID, label: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        switch err {
        case .accessibilityDenied:
            alert.messageText = "Izin Accessibility belum diberikan"
            alert.informativeText = """
            Buka System Settings → Privacy & Security → Accessibility, lalu aktifkan Window Marker.

            Jika toggle sudah ON tapi peringatan ini tetap muncul, signature app berubah \
            (biasanya setelah rebuild). Buka pengaturan lalu hapus + tambahkan kembali \
            Window Marker, atau jalankan di Terminal:
              tccutil reset Accessibility com.afzalursyaref.WindowMarker
            """
            alert.addButton(withTitle: "Buka System Settings")
            alert.addButton(withTitle: "Tutup")
            if alert.runModal() == .alertFirstButtonReturn {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    NSWorkspace.shared.open(url)
                }
            }
        case .appNotFound, .windowNotFound:
            alert.messageText = "Window “\(label)” tidak tersedia"
            alert.informativeText = """
            Aplikasinya belum dibuka, atau window-nya beda dari yang di-mark.

            Mark di-non-aktifkan (tidak dihapus). Buka aplikasinya \
            dan tunggu sebentar — mark akan auto-bind. Atau klik \
            “Cari window…” untuk pilih window baru sekarang.
            """
            alert.addButton(withTitle: "Cari window…")
            alert.addButton(withTitle: "OK")
            if alert.runModal() == .alertFirstButtonReturn,
               let mark = store.mark(by: markID) {
                appDelegate?.showWindowPicker(rebindTarget: mark)
            }
        }
    }
}
