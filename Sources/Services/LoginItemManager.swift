import Foundation
import ServiceManagement

/// Wrapper around `SMAppService.mainApp` for launch-at-login.
/// Requires macOS 13+; the app's deployment target is 14, so always available.
enum LoginItemManager {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// Returns a human-readable status string for surfaces that want to show why
    /// launch-at-login may have failed (e.g. user denied in System Settings).
    static var statusDescription: String {
        switch SMAppService.mainApp.status {
        case .notRegistered:    return "Belum terdaftar"
        case .enabled:          return "Aktif"
        case .requiresApproval: return "Butuh persetujuan di System Settings"
        case .notFound:         return "App tidak ditemukan"
        @unknown default:       return "Tidak diketahui"
        }
    }

    static func setEnabled(_ enabled: Bool) throws {
        let svc = SMAppService.mainApp
        if enabled {
            if svc.status != .enabled {
                try svc.register()
            }
        } else {
            if svc.status == .enabled || svc.status == .requiresApproval {
                try svc.unregister()
            }
        }
    }
}
