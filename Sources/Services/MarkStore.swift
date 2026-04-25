import Foundation
import AppKit
import Combine

/// Holds the list of marked windows.
/// Marks are persisted to disk (JSON in UserDefaults) and restored on launch by
/// matching against live windows. Unbound marks (window not currently open) are
/// kept around and re-bound automatically when the owning app launches again.
final class MarkStore: ObservableObject {
    @Published private(set) var marks: [MarkedWindow] = []
    @Published private(set) var groups: [MarkGroup] = []
    /// Three-state filter: .all / .ungrouped / .group(id).
    @Published private(set) var activeFilter: ActiveGroupFilter = .all

    /// Notified whenever marks change so the menu bar / hotkeys can rebuild.
    let didChange = PassthroughSubject<Void, Never>()

    private var launchObserver: NSObjectProtocol?

    init() {
        restoreFromDisk()
        installLaunchObserver()
    }

    // MARK: - Filtering by active group

    /// The marks visible under the current active-group filter. Per-mark + auto-numbered
    /// hotkeys deliberately ignore this filter so power users keep instant access.
    var visibleMarks: [MarkedWindow] {
        switch activeFilter {
        case .all:           return marks
        case .ungrouped:     return marks.filter { $0.groupID == nil }
        case .group(let id): return marks.filter { $0.groupID == id }
        }
    }

    func group(by id: UUID) -> MarkGroup? {
        groups.first { $0.id == id }
    }

    func groupName(for id: UUID?) -> String {
        guard let id else { return "Tanpa grup" }
        return group(by: id)?.name ?? "Tanpa grup"
    }

    func count(in groupID: UUID?) -> Int {
        marks.filter { $0.groupID == groupID }.count
    }

    /// Display name of the current filter — used in headers / tooltips / HUD.
    var activeFilterDisplayName: String {
        switch activeFilter {
        case .all:           return "Semua"
        case .ungrouped:     return "Tanpa grup"
        case .group(let id): return group(by: id)?.name ?? "Grup terhapus"
        }
    }

    /// Ordered list of filters the user can cycle through with the cycle hotkeys.
    /// Only includes "Tanpa grup" if there's at least one ungrouped mark.
    var filterCycleOrder: [ActiveGroupFilter] {
        var order: [ActiveGroupFilter] = [.all]
        if marks.contains(where: { $0.groupID == nil }) {
            order.append(.ungrouped)
        }
        for g in groups {
            order.append(.group(g.id))
        }
        return order
    }

    deinit {
        if let token = launchObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(token)
        }
    }

    // MARK: - Mutation

    func add(_ mark: MarkedWindow) {
        if let idx = marks.firstIndex(where: { $0.cgWindowID != 0 && $0.cgWindowID == mark.cgWindowID }) {
            var existing = marks[idx]
            existing.label = mark.label
            marks[idx] = existing
        } else {
            marks.append(mark)
        }
        emitChange()
    }

    func update(_ mark: MarkedWindow) {
        guard let idx = marks.firstIndex(where: { $0.id == mark.id }) else { return }
        marks[idx] = mark
        emitChange()
    }

    func remove(id: UUID) {
        marks.removeAll { $0.id == id }
        emitChange()
    }

    func setHotkey(for id: UUID, hotkey: HotkeyBinding?) {
        guard let idx = marks.firstIndex(where: { $0.id == id }) else { return }
        marks[idx].hotkey = hotkey
        emitChange()
    }

    func mark(by id: UUID) -> MarkedWindow? {
        marks.first { $0.id == id }
    }

    // MARK: - Groups CRUD

    @discardableResult
    func addGroup(name: String, symbolName: String = "folder.fill") -> MarkGroup {
        let g = MarkGroup(name: name, symbolName: symbolName)
        groups.append(g)
        emitChange()
        return g
    }

    func renameGroup(id: UUID, to name: String) {
        guard let idx = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[idx].name = name
        emitChange()
    }

    func setGroupSymbol(id: UUID, symbolName: String) {
        guard let idx = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[idx].symbolName = symbolName
        emitChange()
    }

    func removeGroup(id: UUID) {
        groups.removeAll { $0.id == id }
        // Demote any marks that belonged to it.
        for i in marks.indices where marks[i].groupID == id {
            marks[i].groupID = nil
        }
        if activeFilter == .group(id) { activeFilter = .all }
        emitChange()
    }

    func moveGroups(fromOffsets: IndexSet, toOffset: Int) {
        groups.move(fromOffsets: fromOffsets, toOffset: toOffset)
        emitChange()
    }

    func assignMark(_ markID: UUID, toGroup groupID: UUID?) {
        guard let idx = marks.firstIndex(where: { $0.id == markID }) else { return }
        marks[idx].groupID = groupID
        emitChange()
    }

    func setActiveFilter(_ filter: ActiveGroupFilter) {
        guard activeFilter != filter else { return }
        activeFilter = filter
        emitChange()
    }

    /// Cycle to the next filter in the natural order. Returns the new filter
    /// so callers can show a HUD without re-reading state.
    @discardableResult
    func cycleFilter(forward: Bool = true) -> ActiveGroupFilter {
        let order = filterCycleOrder
        guard !order.isEmpty else { return activeFilter }
        let currentIdx = order.firstIndex(of: activeFilter) ?? 0
        let next = forward
            ? (currentIdx + 1) % order.count
            : (currentIdx - 1 + order.count) % order.count
        let new = order[next]
        if new != activeFilter {
            activeFilter = new
            emitChange()
        }
        return new
    }

    /// Re-bind an existing mark to a freshly-picked live window (used by the picker
    /// when invoked in "rebind" mode).
    func rebind(id: UUID, to window: WindowInfo, newLabel: String? = nil) {
        guard let idx = marks.firstIndex(where: { $0.id == id }) else { return }
        marks[idx].cgWindowID = window.cgWindowID
        marks[idx].pid = window.pid
        marks[idx].originalTitle = window.title
        marks[idx].isBound = true
        if let newLabel, !newLabel.trimmingCharacters(in: .whitespaces).isEmpty {
            marks[idx].label = newLabel
        }
        emitChange()
    }

    // MARK: - Reordering

    func move(fromOffsets: IndexSet, toOffset: Int) {
        marks.move(fromOffsets: fromOffsets, toOffset: toOffset)
        emitChange()
    }

    func moveUp(id: UUID) {
        guard let idx = marks.firstIndex(where: { $0.id == id }), idx > 0 else { return }
        marks.swapAt(idx, idx - 1)
        emitChange()
    }

    func moveDown(id: UUID) {
        guard let idx = marks.firstIndex(where: { $0.id == id }), idx < marks.count - 1 else { return }
        marks.swapAt(idx, idx + 1)
        emitChange()
    }

    // MARK: - App lifecycle

    /// When an app quits, unbind its marks (keep them around to re-bind on relaunch).
    func unbindMarks(for pid: pid_t) {
        var changed = false
        for idx in marks.indices where marks[idx].pid == pid && marks[idx].isBound {
            marks[idx].cgWindowID = 0
            marks[idx].pid = 0
            marks[idx].isBound = false
            changed = true
        }
        if changed { emitChange() }
    }

    /// When a window closes (without the owning app quitting), unbind that mark.
    func pruneMissing(liveIDs: Set<CGWindowID>) {
        var changed = false
        for idx in marks.indices where marks[idx].isBound && !liveIDs.contains(marks[idx].cgWindowID) {
            marks[idx].cgWindowID = 0
            marks[idx].pid = 0
            marks[idx].isBound = false
            changed = true
        }
        if changed { emitChange() }
    }

    // MARK: - Restoration

    private func restoreFromDisk() {
        let state = MarkPersistence.loadState()
        groups = state.groups
        activeFilter = state.activeFilter
        // Self-heal: if active group no longer exists, drop the filter.
        if case .group(let id) = activeFilter, !groups.contains(where: { $0.id == id }) {
            activeFilter = .all
        }

        guard !state.marks.isEmpty else { return }

        let windows = WindowEnumerator.listAllWindows(includeOffScreen: true)
        var usedIDs = Set<CGWindowID>()
        var restored: [MarkedWindow] = []
        for snap in state.marks {
            // Drop dangling groupID references (group was deleted in earlier session).
            var snap = snap
            if let gid = snap.groupID, !groups.contains(where: { $0.id == gid }) {
                snap = PersistedMark(
                    cleaningGroupReference: snap
                )
            }
            if let match = MarkPersistence.findMatch(for: snap, in: windows, usedIDs: usedIDs) {
                usedIDs.insert(match.cgWindowID)
                restored.append(MarkedWindow(restoring: snap, with: match))
            } else {
                restored.append(MarkedWindow(unboundFrom: snap))
            }
        }
        marks = restored
        // Fire reactivity so hotkeys / UI pick up restored marks (no need to persist again).
        didChange.send()
    }

    /// Try to bind any unbound marks belonging to this bundle ID.
    /// Called shortly after an app launches.
    func tryAutoRebind(forBundleID bundleID: String) {
        let unbound = marks.enumerated().filter { (_, m) in
            !m.isBound && m.bundleIdentifier == bundleID
        }
        guard !unbound.isEmpty else { return }

        let windows = WindowEnumerator.listAllWindows(includeOffScreen: true)
            .filter { $0.bundleIdentifier == bundleID }
        guard !windows.isEmpty else { return }

        var usedIDs = Set<CGWindowID>(marks.compactMap { $0.isBound ? $0.cgWindowID : nil })
        var changed = false
        for (idx, mark) in unbound {
            let snapshot = PersistedMark(from: mark)
            if let match = MarkPersistence.findMatch(for: snapshot, in: windows, usedIDs: usedIDs) {
                usedIDs.insert(match.cgWindowID)
                marks[idx].cgWindowID = match.cgWindowID
                marks[idx].pid = match.pid
                marks[idx].isBound = true
                changed = true
            }
        }
        if changed { emitChange() }
    }

    /// Periodic attempt to rebind ALL unbound marks. Called by WindowMonitor
    /// every 1.5s so that closing+reopening a window inside an already-running
    /// app also restores the mark.
    func attemptRebindUnbound() {
        let unboundIndices = marks.enumerated().compactMap { $0.element.isBound ? nil : $0.offset }
        guard !unboundIndices.isEmpty else { return }

        let allWindows = WindowEnumerator.listAllWindows(includeOffScreen: true)
        var usedIDs = Set<CGWindowID>(marks.compactMap { $0.isBound ? $0.cgWindowID : nil })
        var changed = false
        for idx in unboundIndices {
            let snapshot = PersistedMark(from: marks[idx])
            if let match = MarkPersistence.findMatch(for: snapshot, in: allWindows, usedIDs: usedIDs) {
                usedIDs.insert(match.cgWindowID)
                marks[idx].cgWindowID = match.cgWindowID
                marks[idx].pid = match.pid
                marks[idx].isBound = true
                changed = true
            }
        }
        if changed { emitChange() }
    }

    /// Force a rebind attempt for a single mark. Returns true if successfully bound.
    @discardableResult
    func attemptRebind(id: UUID) -> Bool {
        guard let idx = marks.firstIndex(where: { $0.id == id }) else { return false }
        let snapshot = PersistedMark(from: marks[idx])
        let candidates = WindowEnumerator.listAllWindows(includeOffScreen: true)
        let usedIDs = Set<CGWindowID>(marks.compactMap {
            $0.id != id && $0.isBound ? $0.cgWindowID : nil
        })
        guard let match = MarkPersistence.findMatch(for: snapshot, in: candidates, usedIDs: usedIDs) else {
            return false
        }
        marks[idx].cgWindowID = match.cgWindowID
        marks[idx].pid = match.pid
        marks[idx].isBound = true
        emitChange()
        return true
    }

    /// Mark a single mark as unbound without removing it.
    func unbind(id: UUID) {
        guard let idx = marks.firstIndex(where: { $0.id == id }), marks[idx].isBound else { return }
        marks[idx].cgWindowID = 0
        marks[idx].pid = 0
        marks[idx].isBound = false
        emitChange()
    }

    // MARK: - Smart focus

    /// Focus a mark with automatic rebind retry. The flow:
    ///   1. If bound, try focus → success returns immediately.
    ///   2. On failure (or if unbound), attempt to rebind to a fresh window of
    ///      the same app, then retry focus.
    ///   3. If all that fails, leave the mark unbound (do NOT delete) so the
    ///      user can either rebind manually or wait for the app to launch again.
    @discardableResult
    func focusMark(id: UUID) -> Result<Void, WindowFocusError> {
        guard var mark = self.mark(by: id) else { return .failure(.windowNotFound) }

        if mark.isBound {
            let r = WindowFocusController.focus(cgWindowID: mark.cgWindowID, pid: mark.pid)
            if case .success = r { return .success(()) }
            if case .failure(let err) = r, err == .accessibilityDenied {
                // Permission issue — don't unbind, propagate so UI shows the right alert.
                return .failure(err)
            }
            // Window not found / app not found → fall through to rebind retry.
        }

        if attemptRebind(id: id), let updated = self.mark(by: id), updated.isBound {
            mark = updated
            let r = WindowFocusController.focus(cgWindowID: mark.cgWindowID, pid: mark.pid)
            if case .success = r { return .success(()) }
            if case .failure(let err) = r, err == .accessibilityDenied {
                return .failure(err)
            }
        }

        // Could not bind — leave mark in unbound state for user to handle.
        unbind(id: id)
        return .failure(.windowNotFound)
    }

    // MARK: - Internal

    private func emitChange() {
        didChange.send()
        let state = PersistedState(
            marks: marks.map(PersistedMark.init(from:)),
            groups: groups,
            activeFilter: activeFilter
        )
        MarkPersistence.saveState(state)
    }

    private func installLaunchObserver() {
        let nc = NSWorkspace.shared.notificationCenter
        launchObserver = nc.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                let bundleID = app.bundleIdentifier
            else { return }
            // Wait long enough for the app's main window to settle (apps often
            // open a transient splash/loader before the real window appears).
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                self?.tryAutoRebind(forBundleID: bundleID)
            }
        }
    }
}
