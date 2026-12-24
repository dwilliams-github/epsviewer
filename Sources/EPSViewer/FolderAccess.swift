import AppKit

/// Sandbox access to folders, granted once by the user and remembered.
///
/// Files handed over by a Finder Quick Action arrive as plain paths, which the sandboxed
/// app may not read or write. We ask for the folder (an Open dialog already pointing at
/// it) and keep a security-scoped bookmark so we never ask again for that folder.
@MainActor
enum FolderAccess {
    private static let defaultsKey = "FolderAccessBookmarks"

    /// Ensures access to every folder in `folders`, asking the user if needed.
    /// - Returns: the granted URLs now being accessed (pass to `release`), or nil if the user declined.
    static func acquire(_ folders: [URL]) async -> [URL]? {
        var active: [URL] = []
        var bookmarks = storedBookmarks()

        // Re-open what was granted before.
        for (index, data) in bookmarks.enumerated().reversed() {
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope,
                                     relativeTo: nil, bookmarkDataIsStale: &stale) else {
                bookmarks.remove(at: index)
                continue
            }
            if url.startAccessingSecurityScopedResource() { active.append(url) }
        }

        let missing = folders.filter { folder in !active.contains { covers($0, folder) } }
        if !missing.isEmpty {
            let needed = commonAncestor(of: missing)
            guard let granted = await ask(for: needed) else {
                release(active)
                return nil
            }
            if let data = try? granted.bookmarkData(options: .withSecurityScope,
                                                   includingResourceValuesForKeys: nil, relativeTo: nil) {
                bookmarks.append(data)
            }
            if granted.startAccessingSecurityScopedResource() { active.append(granted) }
        }

        UserDefaults.standard.set(bookmarks, forKey: defaultsKey)
        return active
    }

    static func release(_ urls: [URL]) {
        urls.forEach { $0.stopAccessingSecurityScopedResource() }
    }

    // MARK: -

    private static func storedBookmarks() -> [Data] {
        UserDefaults.standard.array(forKey: defaultsKey) as? [Data] ?? []
    }

    /// True if `granted` is `folder` or one of its ancestors.
    private static func covers(_ granted: URL, _ folder: URL) -> Bool {
        let g = granted.standardizedFileURL.path, f = folder.standardizedFileURL.path
        return f == g || f.hasPrefix(g.hasSuffix("/") ? g : g + "/")
    }

    nonisolated static func commonAncestor(of urls: [URL]) -> URL {
        var parts = urls[0].standardizedFileURL.pathComponents
        for url in urls.dropFirst() {
            let other = url.standardizedFileURL.pathComponents
            parts = Array(zip(parts, other).prefix { $0 == $1 }.map(\.0))
        }
        return URL(fileURLWithPath: NSString.path(withComponents: parts.isEmpty ? ["/"] : parts), isDirectory: true)
    }

    /// Shows an Open dialog pointing at `folder`; repeats if the user picks a folder that doesn't contain it.
    private static func ask(for folder: URL) async -> URL? {
        while true {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.allowsMultipleSelection = false
            panel.canCreateDirectories = false
            panel.directoryURL = folder
            panel.prompt = "Allow Access"
            panel.message = "EPS Viewer needs permission to work with the files in “\(folder.lastPathComponent)”. "
                + "Choose that folder (or one that contains it) and click Allow Access. You will only be asked once."
            NSApp.activate()
            guard await runModal(panel.runModal) == .OK, let chosen = panel.url else { return nil }
            if covers(chosen, folder) { return chosen }
            let alert = NSAlert()
            alert.messageText = "“\(chosen.lastPathComponent)” doesn't contain the selected files."
            alert.informativeText = "Please choose “\(folder.lastPathComponent)” or a folder that contains it."
            _ = await runModal(alert.runModal)
        }
    }

    /// Runs a modal dialog on the next turn of the main run loop.
    ///
    /// AppKit refuses `runModal` while a Core Animation transaction is being committed,
    /// which is exactly where SwiftUI's `.task` starts: the dialog would silently return
    /// "cancel" without appearing.
    private static func runModal(_ run: @escaping @MainActor () -> NSApplication.ModalResponse) async
        -> NSApplication.ModalResponse {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { continuation.resume(returning: run()) }
            }
        }
    }
}
