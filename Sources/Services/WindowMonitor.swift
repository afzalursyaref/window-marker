import Foundation
import AppKit

/// Periodically prunes marked windows whose CGWindowID is no longer present.
/// Also reacts immediately when an app terminates.
final class WindowMonitor {
    private weak var store: MarkStore?
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []

    init(store: MarkStore) {
        self.store = store
    }

    func start() {
        stop()
        let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.prune()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t

        let nc = NSWorkspace.shared.notificationCenter
        let token = nc.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            else { return }
            // Don't delete — just unbind so the mark can be restored on relaunch.
            self?.store?.unbindMarks(for: app.processIdentifier)
        }
        observers.append(token)

        // Also prune once on start.
        prune()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        let nc = NSWorkspace.shared.notificationCenter
        for token in observers { nc.removeObserver(token) }
        observers.removeAll()
    }

    private func prune() {
        guard let store else { return }
        let live = WindowEnumerator.liveWindowIDs()
        store.pruneMissing(liveIDs: live)
        // Opportunistically rebind any unbound marks (e.g. user closed and
        // reopened a window of an already-running app).
        store.attemptRebindUnbound()
    }

    deinit {
        stop()
    }
}
