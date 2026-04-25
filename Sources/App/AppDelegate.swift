import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = MarkStore()
    private(set) var hotkeyCoordinator: HotkeyCoordinator?
    private var statusBarController: StatusBarController?
    private var windowMonitor: WindowMonitor?
    private var switcherController: SwitcherWindowController?
    private var miniBarController: MiniBarWindowController?
    private var quickMarkController: QuickMarkPromptController?

    private var pickerWindow: HostingWindowController?
    private var preferencesWindow: HostingWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Make sure the app behaves as a menu-bar accessory (no Dock icon).
        NSApp.setActivationPolicy(.accessory)

        let monitor = WindowMonitor(store: store)
        monitor.start()
        windowMonitor = monitor

        let coord = HotkeyCoordinator(store: store, appDelegate: self)
        coord.start()
        hotkeyCoordinator = coord

        switcherController = SwitcherWindowController(store: store, coordinator: coord)
        miniBarController = MiniBarWindowController(store: store, coordinator: coord)
        quickMarkController = QuickMarkPromptController(store: store)
        statusBarController = StatusBarController(
            store: store,
            appDelegate: self,
            hotkeyCoordinator: coord
        )

        // Ask for accessibility on first launch.
        // Calling with prompt: true both shows the system dialog AND registers the app
        // in Privacy & Security → Accessibility (so the user has a toggle to flip).
        if !WindowFocusController.ensureAccessibilityPermission(prompt: false) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                _ = WindowFocusController.ensureAccessibilityPermission(prompt: true)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                self.showAccessibilityPrompt()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        HotkeyManager.shared.unregisterAll()
        windowMonitor?.stop()
    }

    // MARK: - Window presentation

    func setMiniBarVisible(_ visible: Bool) {
        miniBarController?.setVisible(visible)
    }

    func showQuickMark() {
        quickMarkController?.show()
    }

    func cycleActiveFilter(forward: Bool) {
        let new = store.cycleFilter(forward: forward)
        let symbol: String
        switch new {
        case .all:           symbol = "rectangle.stack"
        case .ungrouped:     symbol = "tray"
        case .group(let id): symbol = store.group(by: id)?.symbolName ?? "folder.fill"
        }
        HUDOverlay.shared.show(
            symbolName: symbol,
            caption: store.activeFilterDisplayName
        )
    }

    func showSwitcher(triggeredBy hotkey: HotkeyBinding? = nil) {
        if store.marks.isEmpty {
            // Nothing to switch to — open the picker so the user can mark first.
            showWindowPicker()
            return
        }
        switcherController?.show(triggeredByHotkey: hotkey)
    }

    func showWindowPicker(rebindTarget: MarkedWindow? = nil) {
        // If picker is already open, close it so we can reopen with the new mode.
        if pickerWindow != nil, rebindTarget != nil {
            pickerWindow?.close()
            pickerWindow = nil
        }
        if let pickerWindow {
            pickerWindow.showCenteredAndFocus()
            return
        }
        let title = rebindTarget == nil ? "Mark Window" : "Re-bind Window"
        let controller = HostingWindowController(
            title: title,
            contentSize: NSSize(width: 760, height: 520),
            onClose: { [weak self] in
                self?.pickerWindow = nil
            }
        ) {
            WindowPickerView(
                store: self.store,
                rebindTarget: rebindTarget
            ) { [weak self] in
                self?.pickerWindow?.close()
            }
        }
        pickerWindow = controller
        controller.showCenteredAndFocus()
    }

    func showPreferences() {
        if let preferencesWindow {
            preferencesWindow.showCenteredAndFocus()
            return
        }
        guard let coordinator = hotkeyCoordinator else { return }
        let controller = HostingWindowController(
            title: "Window Marker — Pengaturan",
            contentSize: NSSize(width: 760, height: 640),
            onClose: { [weak self] in
                self?.preferencesWindow = nil
            }
        ) {
            PreferencesView(
                store: self.store,
                hotkeyCoordinator: coordinator,
                onCloseRequest: { [weak self] in
                    self?.preferencesWindow?.close()
                },
                onRebindRequest: { [weak self] mark in
                    self?.showWindowPicker(rebindTarget: mark)
                },
                onMiniBarToggle: { [weak self] visible in
                    self?.setMiniBarVisible(visible)
                }
            )
        }
        preferencesWindow = controller
        controller.showCenteredAndFocus()
    }

    private func showAccessibilityPrompt() {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "Window Marker butuh izin Accessibility"
        alert.informativeText = """
        Aplikasi ini menggunakan Accessibility API untuk memfokuskan window aplikasi lain. \
        Tanpa izin ini, klik dari menu bar dan shortcut tidak akan berfungsi.

        Buka System Settings → Privacy & Security → Accessibility → aktifkan Window Marker.

        Jika toggle sudah ON tapi peringatan ini masih muncul, code signature app berubah \
        (biasanya setelah rebuild). Klik "Reset Izin & Buka Pengaturan" lalu tambahkan \
        Window Marker kembali.
        """
        alert.addButton(withTitle: "Buka System Settings")
        alert.addButton(withTitle: "Reset Izin & Buka Pengaturan")
        alert.addButton(withTitle: "Nanti saja")
        let response = alert.runModal()
        switch response {
        case .alertFirstButtonReturn:
            _ = WindowFocusController.ensureAccessibilityPermission(prompt: true)
            openAccessibilityPane()
        case .alertSecondButtonReturn:
            resetAccessibilityTrust()
            openAccessibilityPane()
        default:
            break
        }
    }

    private func openAccessibilityPane() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func resetAccessibilityTrust() {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.afzalursyaref.WindowMarker"
        let task = Process()
        task.launchPath = "/usr/bin/tccutil"
        task.arguments = ["reset", "Accessibility", bundleID]
        do {
            try task.run()
            task.waitUntilExit()
        } catch {
            NSLog("Failed to reset TCC: \(error)")
            return
        }
        // Relaunch ourselves so the new process can re-trigger the AX prompt
        // (the trust result is cached per-process and won't re-prompt within the same one).
        relaunchSelf()
    }

    private func relaunchSelf() {
        let appPath = Bundle.main.bundlePath
        let openTask = Process()
        openTask.launchPath = "/usr/bin/open"
        openTask.arguments = ["-n", appPath]
        try? openTask.run()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            NSApp.terminate(nil)
        }
    }
}
