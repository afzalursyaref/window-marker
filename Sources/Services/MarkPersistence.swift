import Foundation
import AppKit

/// Persists marks to UserDefaults as JSON, and finds matching live windows
/// when restoring across restarts.
enum MarkPersistence {
    /// v1 = `[PersistedMark]`. v2 wraps marks + groups + active filter.
    private static let stateKeyV2 = "WindowMarker.persistedState.v2"
    private static let legacyMarksKeyV1 = "WindowMarker.persistedMarks.v1"

    // MARK: - Save / Load

    static func saveState(_ state: PersistedState) {
        do {
            let data = try JSONEncoder().encode(state)
            UserDefaults.standard.set(data, forKey: stateKeyV2)
        } catch {
            NSLog("MarkPersistence.saveState error: \(error)")
        }
    }

    /// Returns the current persisted state. Migrates the old v1 marks-only format
    /// transparently — `marks` carry over, `groups` start empty.
    static func loadState() -> PersistedState {
        if let data = UserDefaults.standard.data(forKey: stateKeyV2) {
            do {
                return try JSONDecoder().decode(PersistedState.self, from: data)
            } catch {
                NSLog("MarkPersistence.loadState v2 error: \(error)")
            }
        }
        // Migrate from v1 if present.
        if let data = UserDefaults.standard.data(forKey: legacyMarksKeyV1) {
            do {
                let marks = try JSONDecoder().decode([PersistedMark].self, from: data)
                let migrated = PersistedState(marks: marks, groups: [], activeFilter: .all)
                saveState(migrated)
                UserDefaults.standard.removeObject(forKey: legacyMarksKeyV1)
                return migrated
            } catch {
                NSLog("MarkPersistence migration v1 error: \(error)")
            }
        }
        return PersistedState()
    }

    /// Convenience for callers that only care about marks (legacy path).
    static func save(_ marks: [MarkedWindow]) {
        var state = loadState()
        state.marks = marks.map(PersistedMark.init(from:))
        saveState(state)
    }

    static func load() -> [PersistedMark] { loadState().marks }

    // MARK: - Title matching

    /// Find a single live window that best fits the persisted mark.
    /// Strategy:
    ///   1. Filter candidates to the same app (bundleID, fallback appName).
    ///   2. Within candidates, pick the first whose title matches per matchMode.
    ///   3. If nothing matches, return the first candidate (better than nothing).
    /// Returns nil if there are no candidate windows at all.
    static func findMatch(
        for mark: PersistedMark,
        in windows: [WindowInfo],
        usedIDs: Set<CGWindowID> = []
    ) -> WindowInfo? {
        let candidates = windows.filter { w in
            if usedIDs.contains(w.cgWindowID) { return false }
            if let bid = mark.bundleIdentifier, let wid = w.bundleIdentifier {
                return bid == wid
            }
            return w.appName == mark.appName
        }
        guard !candidates.isEmpty else { return nil }

        // Prefer real titled windows over splash / loader / hidden windows that
        // have empty titles — picking the splash strands the mark on a transient ID.
        let titled = candidates.filter {
            !$0.title.trimmingCharacters(in: .whitespaces).isEmpty
        }
        let pool = titled.isEmpty ? candidates : titled

        for w in pool where titleMatches(window: w.title, original: mark.originalTitle, mode: mark.titleMatchMode) {
            return w
        }
        // Last-resort fallback only when we have at least one real titled window.
        // Otherwise return nil so we don't bind to a doomed splash window.
        return titled.first
    }

    private static func titleMatches(window winTitle: String, original: String, mode: TitleMatchMode) -> Bool {
        let w = winTitle.trimmingCharacters(in: .whitespaces).lowercased()
        let o = original.trimmingCharacters(in: .whitespaces).lowercased()
        switch mode {
        case .exact:
            return w == o
        case .contains:
            if o.isEmpty || w.isEmpty { return o == w }
            return w.contains(o) || o.contains(w)
        case .fuzzy:
            let tokens = o.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
            guard !tokens.isEmpty else { return false }
            return tokens.contains { token in
                token.count >= 3 && w.contains(token)
            }
        }
    }
}
