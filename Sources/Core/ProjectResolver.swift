import Foundation

enum ProjectResolver {
    /// The project a process belongs to, or nil for system services and installed apps.
    static func project(cwd: String, executable: String, home: String) -> String? {
        // Only folders under home count. Homebrew is a git repository too, and Postgres and Redis run inside it.
        guard cwd.hasPrefix(home + "/"), !cwd.hasPrefix(home + "/Library/") else { return nil }
        let installed = ["/Applications/", home + "/Applications/", home + "/Library/", "/System/", "/usr/libexec/", "/Library/Apple/"]
        guard !installed.contains(where: executable.hasPrefix) else { return nil }

        var folder = cwd
        while folder != home {
            // A folder in a normal clone, a file in a worktree or submodule.
            if FileManager.default.fileExists(atPath: folder + "/.git") { return (folder as NSString).lastPathComponent }
            folder = (folder as NSString).deletingLastPathComponent
        }
        return (cwd as NSString).lastPathComponent
    }
}
