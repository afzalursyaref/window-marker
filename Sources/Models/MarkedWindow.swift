import Foundation
import AppKit

struct HotkeyBinding: Codable, Hashable {
    var keyCode: UInt32
    var modifiers: UInt32

    var displayString: String {
        var parts: [String] = []
        if modifiers & UInt32(controlKeyMask) != 0 { parts.append("⌃") }
        if modifiers & UInt32(optionKeyMask) != 0 { parts.append("⌥") }
        if modifiers & UInt32(shiftKeyMask) != 0 { parts.append("⇧") }
        if modifiers & UInt32(commandKeyMask) != 0 { parts.append("⌘") }
        parts.append(KeyCodeMap.keyName(for: keyCode))
        return parts.joined()
    }

    /// Conversion of Carbon modifier mask into NSEvent.ModifierFlags so menu items
    /// can display the same shortcut the user sees in Settings.
    var nsEventModifierFlags: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if modifiers & UInt32(commandKeyMask) != 0 { flags.insert(.command) }
        if modifiers & UInt32(shiftKeyMask) != 0 { flags.insert(.shift) }
        if modifiers & UInt32(optionKeyMask) != 0 { flags.insert(.option) }
        if modifiers & UInt32(controlKeyMask) != 0 { flags.insert(.control) }
        return flags
    }
}

// Mirror of Carbon flags so we don't need to import Carbon here.
let cmdKeyMask: Int = 1 << 8
let shiftKeyMask: Int = 1 << 9
let optionKeyMask: Int = 1 << 11
let controlKeyMask: Int = 1 << 12
let commandKeyMask: Int = cmdKeyMask

/// How aggressive the title matching should be when restoring a mark to a live window.
enum TitleMatchMode: String, Codable, CaseIterable, Identifiable {
    case exact     // window.title == originalTitle
    case contains  // either contains the other (default — resilient to small suffix changes)
    case fuzzy     // any whitespace-token of originalTitle appears in window.title

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .exact:    return "Sama persis"
        case .contains: return "Mengandung"
        case .fuzzy:    return "Fuzzy (per kata)"
        }
    }
}

struct MarkedWindow: Identifiable, Hashable {
    let id: UUID
    var label: String
    var cgWindowID: CGWindowID   // 0 when unbound
    var pid: pid_t                // 0 when unbound
    let appName: String
    let bundleIdentifier: String?
    var originalTitle: String
    var titleMatchMode: TitleMatchMode
    var hotkey: HotkeyBinding?
    var groupID: UUID?            // nil = no group ("Tanpa grup")
    var isBound: Bool

    init(
        id: UUID = UUID(),
        label: String,
        from window: WindowInfo,
        titleMatchMode: TitleMatchMode = .contains,
        hotkey: HotkeyBinding? = nil,
        groupID: UUID? = nil
    ) {
        self.id = id
        self.label = label
        self.cgWindowID = window.cgWindowID
        self.pid = window.pid
        self.appName = window.appName
        self.bundleIdentifier = window.bundleIdentifier
        self.originalTitle = window.title
        self.titleMatchMode = titleMatchMode
        self.hotkey = hotkey
        self.groupID = groupID
        self.isBound = true
    }

    /// Construct an unbound mark from a persisted snapshot. Will be rebound later
    /// (on app launch / NSWorkspace.didLaunchApplication) when a matching window appears.
    init(unboundFrom p: PersistedMark) {
        self.id = p.id
        self.label = p.label
        self.cgWindowID = 0
        self.pid = 0
        self.appName = p.appName
        self.bundleIdentifier = p.bundleIdentifier
        self.originalTitle = p.originalTitle
        self.titleMatchMode = p.titleMatchMode
        self.hotkey = p.hotkey
        self.groupID = p.groupID
        self.isBound = false
    }

    /// Construct a freshly-restored mark by binding a persisted snapshot to a live window.
    init(restoring p: PersistedMark, with window: WindowInfo) {
        self.id = p.id
        self.label = p.label
        self.cgWindowID = window.cgWindowID
        self.pid = window.pid
        self.appName = p.appName
        self.bundleIdentifier = p.bundleIdentifier
        self.originalTitle = p.originalTitle
        self.titleMatchMode = p.titleMatchMode
        self.hotkey = p.hotkey
        self.groupID = p.groupID
        self.isBound = true
    }
}

/// Codable mirror of MarkedWindow for on-disk storage. Excludes session-specific
/// fields (cgWindowID, pid) that change every restart.
struct PersistedMark: Codable, Hashable {
    let id: UUID
    let label: String
    let appName: String
    let bundleIdentifier: String?
    let originalTitle: String
    let titleMatchMode: TitleMatchMode
    let hotkey: HotkeyBinding?
    let groupID: UUID?

    init(from mark: MarkedWindow) {
        self.id = mark.id
        self.label = mark.label
        self.appName = mark.appName
        self.bundleIdentifier = mark.bundleIdentifier
        self.originalTitle = mark.originalTitle
        self.titleMatchMode = mark.titleMatchMode
        self.hotkey = mark.hotkey
        self.groupID = mark.groupID
    }

    // Backward-compatible decoding so old data without groupID still loads.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.label = try c.decode(String.self, forKey: .label)
        self.appName = try c.decode(String.self, forKey: .appName)
        self.bundleIdentifier = try c.decodeIfPresent(String.self, forKey: .bundleIdentifier)
        self.originalTitle = try c.decode(String.self, forKey: .originalTitle)
        self.titleMatchMode = try c.decodeIfPresent(TitleMatchMode.self, forKey: .titleMatchMode) ?? .contains
        self.hotkey = try c.decodeIfPresent(HotkeyBinding.self, forKey: .hotkey)
        self.groupID = try c.decodeIfPresent(UUID.self, forKey: .groupID)
    }

    enum CodingKeys: String, CodingKey {
        case id, label, appName, bundleIdentifier, originalTitle, titleMatchMode, hotkey, groupID
    }

    /// Returns a copy with groupID cleared — used when the referenced group was deleted.
    init(cleaningGroupReference original: PersistedMark) {
        self.id = original.id
        self.label = original.label
        self.appName = original.appName
        self.bundleIdentifier = original.bundleIdentifier
        self.originalTitle = original.originalTitle
        self.titleMatchMode = original.titleMatchMode
        self.hotkey = original.hotkey
        self.groupID = nil
    }
}

/// Top-level Codable wrapper saved to UserDefaults. Versioning lets us migrate
/// from earlier formats (e.g. v1 was just an array of marks).
struct PersistedState: Codable {
    var marks: [PersistedMark]
    var groups: [MarkGroup]
    var activeFilter: ActiveGroupFilter

    init(
        marks: [PersistedMark] = [],
        groups: [MarkGroup] = [],
        activeFilter: ActiveGroupFilter = .all
    ) {
        self.marks = marks
        self.groups = groups
        self.activeFilter = activeFilter
    }

    private enum CodingKeys: String, CodingKey {
        case marks, groups, activeFilter
        case activeGroupID  // legacy field — UUID? (Round 4 first pass)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.marks = try c.decodeIfPresent([PersistedMark].self, forKey: .marks) ?? []
        self.groups = try c.decodeIfPresent([MarkGroup].self, forKey: .groups) ?? []
        if let filter = try c.decodeIfPresent(ActiveGroupFilter.self, forKey: .activeFilter) {
            self.activeFilter = filter
        } else if let legacyID = try c.decodeIfPresent(UUID.self, forKey: .activeGroupID) {
            self.activeFilter = .group(legacyID)
        } else {
            self.activeFilter = .all
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(marks, forKey: .marks)
        try c.encode(groups, forKey: .groups)
        try c.encode(activeFilter, forKey: .activeFilter)
    }
}
