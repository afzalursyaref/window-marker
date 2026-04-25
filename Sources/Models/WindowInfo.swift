import Foundation
import AppKit

struct WindowInfo: Identifiable, Hashable {
    let cgWindowID: CGWindowID
    let pid: pid_t
    let appName: String
    let bundleIdentifier: String?
    let title: String
    let bounds: CGRect
    let isOnScreen: Bool

    var id: CGWindowID { cgWindowID }

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "(tanpa judul)" : trimmed
    }

    var icon: NSImage? {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return nil }
        return app.icon
    }
}
