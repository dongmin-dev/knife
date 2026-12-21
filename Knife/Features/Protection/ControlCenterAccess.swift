import Foundation

final class ControlCenterAccess {
    static let folder = FileManager.default.homeDirectoryForCurrentUser
        .appending(
            path: "Library/Group Containers/group.com.apple.controlcenter/Library/Preferences",
            directoryHint: .isDirectory)

    private let defaults: UserDefaults
    private var resource: URL?
    var isOpen: Bool { resource != nil }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    static func accepts(_ url: URL) -> Bool {
        url.isFileURL && (url.host() ?? "").isEmpty && url.standardizedFileURL.path == folder.path
            && url.resolvingSymlinksInPath().path == folder.path
    }

    func remember(_ url: URL) throws {
        guard Self.accepts(url) else { throw IconError.folder }
        let data = try url.bookmarkData(
            options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        defaults.set(data, forKey: "controlCenterBookmark")
    }

    func open() throws {
        if resource != nil { return }
        var stale = false
        guard let data = defaults.data(forKey: "controlCenterBookmark"),
            let url = try? URL(
                resolvingBookmarkData: data, options: [.withSecurityScope, .withoutUI],
                relativeTo: nil, bookmarkDataIsStale: &stale
            ), Self.accepts(url), url.startAccessingSecurityScopedResource()
        else { throw IconError.access }
        resource = url
        if stale {
            do {
                try remember(url)
            } catch {
                forget()
                throw IconError.access
            }
        }
    }

    func close() {
        resource?.stopAccessingSecurityScopedResource()
        resource = nil
    }

    func forget() {
        close()
        defaults.removeObject(forKey: "controlCenterBookmark")
    }

    deinit {
        close()
    }
}
