import Foundation
import Combine
import Carbon.HIToolbox
import AppKit

/// Identifies the configurable global hotkeys.
enum GlobalHotkeyAction: String, CaseIterable, Identifiable {
    case picker
    case quickMark
    case switcher
    case preferences
    case cycleGroupNext
    case cycleGroupPrev

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .picker:          return "Buka picker (mark window baru)"
        case .quickMark:       return "Quick-mark window aktif sekarang"
        case .switcher:        return "Buka switcher (pindah ke marked window)"
        case .preferences:     return "Buka pengaturan"
        case .cycleGroupNext:  return "Cycle ke grup berikutnya"
        case .cycleGroupPrev:  return "Cycle ke grup sebelumnya"
        }
    }

    var defaultBinding: HotkeyBinding {
        switch self {
        case .picker:
            return HotkeyBinding(
                keyCode: UInt32(kVK_ANSI_M),
                modifiers: UInt32(cmdKeyMask | shiftKeyMask)
            )
        case .quickMark:
            return HotkeyBinding(
                keyCode: UInt32(kVK_ANSI_M),
                modifiers: UInt32(controlKeyMask | optionKeyMask)
            )
        case .switcher:
            return HotkeyBinding(
                keyCode: UInt32(kVK_ANSI_Grave),
                modifiers: UInt32(controlKeyMask)
            )
        case .preferences:
            return HotkeyBinding(
                keyCode: UInt32(kVK_ANSI_Comma),
                modifiers: UInt32(cmdKeyMask | shiftKeyMask)
            )
        case .cycleGroupNext:
            return HotkeyBinding(
                keyCode: UInt32(kVK_ANSI_RightBracket),
                modifiers: UInt32(controlKeyMask | optionKeyMask)
            )
        case .cycleGroupPrev:
            return HotkeyBinding(
                keyCode: UInt32(kVK_ANSI_LeftBracket),
                modifiers: UInt32(controlKeyMask | optionKeyMask)
            )
        }
    }

    var userDefaultsKey: String {
        "WindowMarker.hotkey." + rawValue
    }
}

/// Owns:
/// - the three global hotkeys (picker / switcher / preferences)
/// - per-marked-window hotkeys (auto-rebound when marks change)
final class HotkeyCoordinator: ObservableObject {
    static let autoNumberedKey = "WindowMarker.autoNumberedEnabled"

    /// Carbon key codes for digit 1..9.
    static let digitKeyCodes: [Int] = [
        kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
        kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9
    ]
    /// Modifier used for auto-numbered shortcuts: ⌘⌥
    static let autoNumberedModifiers: UInt32 = UInt32(cmdKeyMask | optionKeyMask)

    private let store: MarkStore
    private weak var appDelegate: AppDelegate?
    private var perMarkTokens: [UUID: UInt32] = [:]
    private var globalTokens: [GlobalHotkeyAction: UInt32] = [:]
    private var autoNumberedTokens: [UInt32] = []
    private var cancellables: Set<AnyCancellable> = []

    /// Bumped whenever any global hotkey changes — UI can observe this.
    @Published private(set) var globalChangeCounter: Int = 0

    init(store: MarkStore, appDelegate: AppDelegate) {
        self.store = store
        self.appDelegate = appDelegate
    }

    func start() {
        for action in GlobalHotkeyAction.allCases {
            rebindGlobal(action)
        }
        rebindPerMark()
        rebindAutoNumbered()
        store.didChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in
                self?.rebindPerMark()
                self?.rebindAutoNumbered()
            }
            .store(in: &cancellables)
    }

    // MARK: - Auto-numbered ⌘⌥1-9

    var isAutoNumberedEnabled: Bool {
        get { UserDefaults.standard.object(forKey: Self.autoNumberedKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.autoNumberedKey)
            rebindAutoNumbered()
            globalChangeCounter &+= 1
        }
    }

    /// Returns the auto-numbered shortcut for a mark (if enabled and the mark
    /// is among the first 9). Used by UI to display the shortcut on cards.
    func autoNumberedHotkey(forMarkAt index: Int) -> HotkeyBinding? {
        guard isAutoNumberedEnabled, index >= 0, index < Self.digitKeyCodes.count else { return nil }
        return HotkeyBinding(
            keyCode: UInt32(Self.digitKeyCodes[index]),
            modifiers: Self.autoNumberedModifiers
        )
    }

    /// Returns the effective shortcut to display for a mark — its own if set,
    /// otherwise the auto-numbered one if applicable.
    func displayHotkey(for mark: MarkedWindow) -> HotkeyBinding? {
        if let hk = mark.hotkey { return hk }
        guard let idx = store.marks.firstIndex(where: { $0.id == mark.id }) else { return nil }
        return autoNumberedHotkey(forMarkAt: idx)
    }

    private func rebindAutoNumbered() {
        for token in autoNumberedTokens {
            HotkeyManager.shared.unregister(token: token)
        }
        autoNumberedTokens.removeAll()
        guard isAutoNumberedEnabled else { return }
        for (idx, mark) in store.marks.prefix(Self.digitKeyCodes.count).enumerated() {
            // Skip the slot if the mark already has its own per-mark hotkey
            // (avoids registering two handlers for the same mark + frees the digit).
            if mark.hotkey != nil { continue }
            let id = mark.id
            let keyCode = UInt32(Self.digitKeyCodes[idx])
            let token = HotkeyManager.shared.register(
                keyCode: keyCode,
                modifiers: Self.autoNumberedModifiers,
                handler: { [weak store] in
                    _ = store?.focusMark(id: id)
                }
            )
            if let token { autoNumberedTokens.append(token) }
        }
    }

    // MARK: - Global hotkeys

    func currentHotkey(for action: GlobalHotkeyAction) -> HotkeyBinding? {
        let key = action.userDefaultsKey
        if let dict = UserDefaults.standard.dictionary(forKey: key) as? [String: UInt32] {
            if let k = dict["k"], let m = dict["m"] {
                return HotkeyBinding(keyCode: k, modifiers: m)
            }
            // Empty dict marker = explicitly disabled
            return nil
        }
        // Never set → use default
        return action.defaultBinding
    }

    func setHotkey(_ binding: HotkeyBinding?, for action: GlobalHotkeyAction) {
        let key = action.userDefaultsKey
        if let binding {
            let dict: [String: UInt32] = ["k": binding.keyCode, "m": binding.modifiers]
            UserDefaults.standard.set(dict, forKey: key)
        } else {
            // Mark as disabled with an empty dict (distinguishes from "never set")
            UserDefaults.standard.set([String: UInt32](), forKey: key)
        }
        rebindGlobal(action)
        globalChangeCounter &+= 1
    }

    /// Temporarily unregister a global hotkey — used by the switcher so that
    /// subsequent taps of the same key are caught by its local NSEvent monitor
    /// (for Cmd+Tab style cycling) instead of re-firing the Carbon handler.
    func suspendHotkey(_ action: GlobalHotkeyAction) {
        if let token = globalTokens[action] {
            HotkeyManager.shared.unregister(token: token)
            globalTokens.removeValue(forKey: action)
        }
    }

    /// Re-register a previously suspended hotkey.
    func resumeHotkey(_ action: GlobalHotkeyAction) {
        guard globalTokens[action] == nil else { return }
        rebindGlobal(action)
    }

    private func rebindGlobal(_ action: GlobalHotkeyAction) {
        if let token = globalTokens[action] {
            HotkeyManager.shared.unregister(token: token)
            globalTokens.removeValue(forKey: action)
        }
        guard let binding = currentHotkey(for: action) else { return }
        let handler: () -> Void = { [weak self] in
            switch action {
            case .picker:         self?.appDelegate?.showWindowPicker()
            case .quickMark:      self?.appDelegate?.showQuickMark()
            case .switcher:       self?.appDelegate?.showSwitcher(triggeredBy: binding)
            case .preferences:    self?.appDelegate?.showPreferences()
            case .cycleGroupNext: self?.appDelegate?.cycleActiveFilter(forward: true)
            case .cycleGroupPrev: self?.appDelegate?.cycleActiveFilter(forward: false)
            }
        }
        if let token = HotkeyManager.shared.register(
            keyCode: binding.keyCode,
            modifiers: binding.modifiers,
            handler: handler
        ) {
            globalTokens[action] = token
        }
    }

    // MARK: - Per-mark hotkeys

    private func rebindPerMark() {
        for (_, token) in perMarkTokens {
            HotkeyManager.shared.unregister(token: token)
        }
        perMarkTokens.removeAll()

        for mark in store.marks {
            guard let hk = mark.hotkey else { continue }
            let id = mark.id
            let token = HotkeyManager.shared.register(
                keyCode: hk.keyCode,
                modifiers: hk.modifiers,
                handler: { [weak store] in
                    // Smart focus — auto-rebind retry; on permanent failure,
                    // store unbinds the mark (does NOT delete it).
                    _ = store?.focusMark(id: id)
                }
            )
            if let token {
                perMarkTokens[id] = token
            }
        }
    }
}
