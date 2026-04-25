import AppKit
import CoreGraphics

/// Lightweight in-memory cache of window screenshots, used by the switcher cards.
/// Captures are async; cached images are returned immediately and refreshed when stale.
enum WindowThumbnailCache {
    private struct Entry {
        let image: CGImage
        let timestamp: Date
    }

    private static let lock = NSLock()
    private static var cache: [CGWindowID: Entry] = [:]
    private static let staleAfter: TimeInterval = 8.0

    /// Returns the cached image (might be stale). Caller should still call `refresh()`
    /// to get a newer one.
    static func cached(for id: CGWindowID) -> CGImage? {
        lock.lock(); defer { lock.unlock() }
        return cache[id]?.image
    }

    /// True when the cached image is recent enough that we don't need to recapture.
    static func isFresh(for id: CGWindowID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let entry = cache[id] else { return false }
        return Date().timeIntervalSince(entry.timestamp) < staleAfter
    }

    /// Captures the window asynchronously and stores the result.
    /// Completion is delivered on the main queue.
    static func refresh(for id: CGWindowID, completion: @escaping (CGImage?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let image = capture(windowID: id)
            if let image {
                lock.lock()
                cache[id] = Entry(image: image, timestamp: Date())
                lock.unlock()
            }
            DispatchQueue.main.async {
                completion(image)
            }
        }
    }

    static func evict(id: CGWindowID) {
        lock.lock(); defer { lock.unlock() }
        cache.removeValue(forKey: id)
    }

    static func clearAll() {
        lock.lock(); defer { lock.unlock() }
        cache.removeAll()
    }

    /// Synchronous capture using the legacy CGWindowList API. Returns nil if the
    /// window is minimized/hidden or if Screen Recording permission isn't granted.
    private static func capture(windowID: CGWindowID) -> CGImage? {
        // Suppress deprecation warning — the modern replacement (ScreenCaptureKit)
        // adds significant async/await complexity for a small visual gain.
        return _captureLegacy(windowID: windowID)
    }

    @available(macOS, deprecated: 15.0)
    private static func _captureLegacy(windowID: CGWindowID) -> CGImage? {
        return CGWindowListCreateImage(
            .null,
            .optionIncludingWindow,
            windowID,
            [.boundsIgnoreFraming, .nominalResolution]
        )
    }
}
