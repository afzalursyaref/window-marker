import SwiftUI
import AppKit

final class SwitcherState: ObservableObject {
    @Published var query: String = "" {
        didSet { selectedIndex = 0 }
    }
    @Published var selectedIndex: Int = 0
    @Published private(set) var allMarks: [MarkedWindow] = []
    /// Active filter inherited from MarkStore.
    @Published var activeFilter: ActiveGroupFilter = .all
    /// Read-only snapshot of groups so card UI can show the group name.
    @Published var groups: [MarkGroup] = []

    var filtered: [MarkedWindow] {
        // Switcher only switches to live, focusable windows. Unbound marks are
        // managed in Preferences ("Cari window…").
        let scoped: [MarkedWindow]
        switch activeFilter {
        case .all:           scoped = allMarks
        case .ungrouped:     scoped = allMarks.filter { $0.groupID == nil }
        case .group(let id): scoped = allMarks.filter { $0.groupID == id }
        }
        let bound = scoped.filter { $0.isBound }
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return bound }
        let q = trimmed.lowercased()
        return bound.filter {
            $0.label.lowercased().contains(q) ||
            $0.appName.lowercased().contains(q)
        }
    }

    func update(marks: [MarkedWindow], groups: [MarkGroup], activeFilter: ActiveGroupFilter) {
        self.allMarks = marks
        self.groups = groups
        self.activeFilter = activeFilter
        if filtered.isEmpty {
            selectedIndex = 0
        } else if selectedIndex >= filtered.count {
            selectedIndex = filtered.count - 1
        }
    }

    func groupName(for id: UUID?) -> String? {
        guard let id else { return nil }
        return groups.first(where: { $0.id == id })?.name
    }

    func selectPrev() {
        let n = filtered.count
        guard n > 0 else { return }
        selectedIndex = (selectedIndex - 1 + n) % n
    }

    func selectNext() {
        let n = filtered.count
        guard n > 0 else { return }
        selectedIndex = (selectedIndex + 1) % n
    }

    var currentMark: MarkedWindow? {
        let f = filtered
        guard selectedIndex >= 0, selectedIndex < f.count else { return nil }
        return f[selectedIndex]
    }
}

struct SwitcherView: View {
    @ObservedObject var state: SwitcherState
    @ObservedObject var coordinator: HotkeyCoordinator
    var onPick: (MarkedWindow) -> Void
    var onCancel: () -> Void

    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider().opacity(0.4)
            content
                .frame(height: 240)
            Divider().opacity(0.4)
            footer
        }
        .frame(width: 720)
        .background(VisualEffectBlur(material: .hudWindow, blendingMode: .behindWindow))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
        .onAppear { searchFocused = true }
    }

    private var searchBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.title3)
                .foregroundColor(.secondary)
            TextField("Cari mark…", text: $state.query)
                .textFieldStyle(.plain)
                .font(.title2)
                .focused($searchFocused)
                .onSubmit {
                    if let m = state.currentMark { onPick(m) }
                }
            if !state.query.isEmpty {
                Button {
                    state.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    @ViewBuilder
    private var content: some View {
        if state.filtered.isEmpty {
            emptyState
        } else {
            cardsScroll
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: state.allMarks.isEmpty ? "bookmark.slash" : "questionmark.circle")
                .font(.largeTitle)
                .foregroundColor(.secondary)
            Text(state.allMarks.isEmpty
                 ? "Belum ada window yang di-mark"
                 : "Tidak ada mark cocok dengan pencarian")
                .foregroundColor(.secondary)
                .font(.callout)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var cardsScroll: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(Array(state.filtered.enumerated()), id: \.element.id) { (idx, mark) in
                        MarkSwitcherCard(
                            mark: mark,
                            position: idx + 1,
                            isSelected: idx == state.selectedIndex,
                            effectiveHotkey: coordinator.displayHotkey(for: mark),
                            displayBadge: WindowEnumerator
                                .liveState(for: mark.cgWindowID).bounds
                                .flatMap { WindowEnumerator.displayLabel(forCGBounds: $0) },
                            groupBadge: state.groupName(for: mark.groupID)
                        )
                        .id(mark.id)
                        .onTapGesture {
                            state.selectedIndex = idx
                            onPick(mark)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
            }
            .onChange(of: state.selectedIndex) { _, newIdx in
                guard newIdx >= 0, newIdx < state.filtered.count else { return }
                withAnimation(.easeInOut(duration: 0.2)) {
                    proxy.scrollTo(state.filtered[newIdx].id, anchor: .center)
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 16) {
            hintItem("← →", "Pilih")
            hintItem("↩", "Buka")
            hintItem("⎋", "Tutup")
            Spacer()
            if let m = state.currentMark {
                Text(m.label)
                    .font(.caption.weight(.medium))
                    .foregroundColor(.primary)
                Text("·")
                    .foregroundColor(.secondary)
                Text(m.appName)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .font(.caption)
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func hintItem(_ key: String, _ desc: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.caption2.monospaced())
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(Color.white.opacity(0.14))
                .cornerRadius(4)
            Text(desc).foregroundColor(.secondary)
        }
    }
}

private struct MarkSwitcherCard: View {
    let mark: MarkedWindow
    let position: Int
    let isSelected: Bool
    let effectiveHotkey: HotkeyBinding?
    let displayBadge: String?
    let groupBadge: String?

    @State private var thumbnail: CGImage?

    private static let cardWidth: CGFloat = 192
    private static let cardHeight: CGFloat = 196
    private static let thumbHeight: CGFloat = 110

    var body: some View {
        VStack(spacing: 0) {
            thumbnailArea
            infoArea
        }
        .frame(width: Self.cardWidth, height: Self.cardHeight)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(isSelected
                      ? Color.accentColor.opacity(0.22)
                      : Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(
                    isSelected ? Color.accentColor : Color.white.opacity(0.1),
                    lineWidth: isSelected ? 2 : 1
                )
        )
        .scaleEffect(isSelected ? 1.04 : 1.0)
        .shadow(
            color: isSelected ? Color.accentColor.opacity(0.45) : .clear,
            radius: 12, x: 0, y: 4
        )
        .animation(.spring(response: 0.28, dampingFraction: 0.75), value: isSelected)
        .onAppear { loadThumbnail() }
    }

    private var thumbnailArea: some View {
        ZStack(alignment: .topTrailing) {
            // Background — shown behind / instead of the thumbnail
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.black.opacity(0.18))
                .frame(height: Self.thumbHeight)
                .overlay {
                    if let thumbnail {
                        Image(decorative: thumbnail, scale: 1.0, orientation: .up)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(maxWidth: .infinity, maxHeight: Self.thumbHeight)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    } else {
                        appIcon  // fallback when no thumbnail (minimized / no permission)
                    }
                }
                .clipped()

            // Position badge top-right
            Text("\(position)")
                .font(.caption2.bold())
                .foregroundColor(.white)
                .frame(width: 20, height: 20)
                .background(Color.black.opacity(0.65))
                .clipShape(Circle())
                .padding(6)

            // Small app icon top-left for app identity even with thumbnail
            smallAppIcon
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
    }

    private var infoArea: some View {
        VStack(spacing: 4) {
            Text(mark.label)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
            HStack(spacing: 4) {
                Text(mark.appName)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                if let displayBadge {
                    Text("·").foregroundColor(.secondary).font(.caption2)
                    Text(displayBadge)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            if let groupBadge {
                HStack(spacing: 3) {
                    Image(systemName: "folder.fill").font(.system(size: 8))
                    Text(groupBadge)
                }
                .font(.system(size: 10))
                .foregroundColor(.accentColor)
                .padding(.horizontal, 5).padding(.vertical, 1)
                .background(Color.accentColor.opacity(0.15))
                .cornerRadius(3)
            }
            if let hk = effectiveHotkey {
                Text(hk.displayString)
                    .font(.caption2.monospaced())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.16))
                    .cornerRadius(4)
            } else {
                Spacer().frame(height: 18)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private func loadThumbnail() {
        let id = mark.cgWindowID
        // Show cached image immediately if available.
        if let cached = WindowThumbnailCache.cached(for: id) {
            thumbnail = cached
        }
        // Refresh in background only if stale.
        if !WindowThumbnailCache.isFresh(for: id) {
            WindowThumbnailCache.refresh(for: id) { img in
                if let img { thumbnail = img }
            }
        }
    }

    @ViewBuilder
    private var smallAppIcon: some View {
        if let app = NSRunningApplication(processIdentifier: mark.pid),
           let icon = app.icon {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 22, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.black.opacity(0.45))
                        .padding(-3)
                )
        }
    }

    @ViewBuilder
    private var appIcon: some View {
        if let app = NSRunningApplication(processIdentifier: mark.pid),
           let icon = app.icon {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 56, height: 56)
        } else {
            Image(systemName: "macwindow")
                .font(.system(size: 38))
                .frame(width: 56, height: 56)
                .foregroundColor(.secondary)
        }
    }
}

private struct VisualEffectBlur: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = blendingMode
        v.state = .active
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}
