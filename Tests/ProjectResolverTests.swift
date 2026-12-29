import Foundation
import Testing

struct ProjectResolverTests {
    let home: String

    init() throws {
        home = NSTemporaryDirectory() + "mooring-" + UUID().uuidString
        let fm = FileManager.default
        try fm.createDirectory(atPath: home + "/code/shop/.git", withIntermediateDirectories: true)
        try fm.createDirectory(atPath: home + "/code/shop/web/src", withIntermediateDirectories: true)
        try fm.createDirectory(atPath: home + "/plain", withIntermediateDirectories: true)
        try fm.createDirectory(atPath: home + "/tree", withIntermediateDirectories: true)
        try "gitdir: x".write(toFile: home + "/tree/.git", atomically: true, encoding: .utf8)
    }

    func project(_ cwd: String, exe: String = "/opt/homebrew/bin/node") -> String? {
        ProjectResolver.project(cwd: cwd, executable: exe, home: home)
    }

    @Test func usesGitRoot() { #expect(project(home + "/code/shop/web/src") == "shop") }
    @Test func acceptsWorktreeGitFile() { #expect(project(home + "/tree") == "tree") }
    @Test func fallsBackToFolderName() { #expect(project(home + "/plain") == "plain") }
    @Test func homeAndRootAreNotProjects() {
        #expect(project(home) == nil)
        #expect(project("/") == nil)
        #expect(project("") == nil)
    }
    @Test func homebrewAndLibraryAreNotProjects() {
        #expect(project("/opt/homebrew/var/postgresql@16") == nil)
        #expect(project(home + "/Library/Containers/x") == nil)
    }
    @Test func similarPrefixIsNotHome() { #expect(project(home + "-other/app") == nil) }
    @Test func installedAppsAreNotProjects() {
        #expect(project(home + "/code/shop", exe: "/Applications/Foo.app/Contents/MacOS/Foo") == nil)
        #expect(project(home + "/code/shop", exe: home + "/Applications/Foo.app/Contents/MacOS/Foo") == nil)
        #expect(project(home + "/code/shop", exe: "/System/Library/x") == nil)
    }
}
