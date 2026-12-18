import Foundation
import Observation

let editorCommand = ProcessInfo.processInfo.environment["DIFFER_EDITOR"] ?? "/usr/local/bin/subl"

enum Key: String, CaseIterable {
    case up, down, left, right
}

/// Position in history: arrow down/up walk files (spilling into the neighbouring commit),
/// arrow right/left walk to the older/newer commit.
@Observable
final class Navigator {
    /// The repository's top folder: diff paths are relative to it.
    let repository: URL
    /// Path relative to the top folder that limits history and diffs (a file or subfolder), or nil for everything.
    let scope: String?
    private(set) var commits: [Commit] = []
    private(set) var commitIndex = 0
    private(set) var fileIndex = 0
    @ObservationIgnored private var fileCache: [Int: [FileDiff]] = [:]

    /// `path` may be the repository, a folder inside it or a file inside it.
    init(path: URL) throws {
        let target = path.resolvingSymlinksInPath()
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: target.path, isDirectory: &isFolder) else {
            throw GitError(description: "\(path.path) does not exist")
        }
        let folder = isFolder.boolValue ? target : target.deletingLastPathComponent()
        let topLevel = try Git.run(["rev-parse", "--show-toplevel"], in: folder).trimmingCharacters(in: .newlines)
        repository = URL(fileURLWithPath: topLevel).resolvingSymlinksInPath()
        let relative = String(target.path.dropFirst(repository.path.count)).trimmingCharacters(in: ["/"])
        scope = relative.isEmpty ? nil : relative
        try loadCommits()
        guard !commits.isEmpty else { throw GitError(description: "no commits touch \(path.path)") }
    }

    /// History newest first, led by the uncommitted changes when there are any.
    private func loadCommits() throws {
        fileCache = [:]
        commits = try Git.commits(in: repository, scope: scope)
        let uncommitted = try Git.uncommittedFileDiffs(scope: scope, in: repository)
        guard !uncommitted.isEmpty else { return }
        commits.insert(.uncommitted, at: 0)
        fileCache[0] = uncommitted
    }

    var commit: Commit { commits[commitIndex] }
    var files: [FileDiff] { files(at: commitIndex) }
    var file: FileDiff? { files.indices.contains(fileIndex) ? files[fileIndex] : nil }
    var position: String { "\(commitIndex):\(fileIndex)" }

    func files(at index: Int) -> [FileDiff] {
        if let cached = fileCache[index] { return cached }
        let diffs: [FileDiff]
        do {
            diffs = try Git.fileDiffs(of: commits[index], scope: scope, in: repository)
        } catch {
            FileHandle.standardError.write(Data("\(error)\n".utf8))
            diffs = [FileDiff(path: "git error", lines: ["-\(error)"])]
        }
        fileCache[index] = diffs
        return diffs
    }

    func handle(_ key: Key) {
        switch key {
        case .down: nextFile()
        case .up: previousFile()
        case .right: moveCommit(by: 1)
        case .left: moveCommit(by: -1)
        }
    }

    private func nextFile() {
        if fileIndex + 1 < files.count { fileIndex += 1 } else { moveCommit(by: 1) }
    }

    private func previousFile() {
        if fileIndex > 0 { fileIndex -= 1; return }
        guard commitIndex > 0 else { return }
        commitIndex -= 1
        fileIndex = max(0, files.count - 1)
    }

    private func moveCommit(by offset: Int) {
        let target = commitIndex + offset
        guard commits.indices.contains(target) else { return }
        commitIndex = target
        fileIndex = 0
    }

    var revertQuestion: String? {
        get throws {
            if commit.isUncommitted { throw GitError(description: "uncommitted changes are undone in the editor, not here") }
            return file.map { "Undo the changes to \($0.path) from \(commit.shortHash) “\(commit.subject)”?\n\nThis adds a new commit for that file only; the history stays intact." }
        }
    }

    /// Undoes the shown file's part of the shown commit (any commit, not only the newest) as a new commit.
    /// `git apply` changes nothing when the change no longer applies cleanly or the file has uncommitted edits.
    func revertShownFile() throws {
        guard let file else { throw GitError(description: "this commit changes no file") }
        let patch = try Git.run(["show", "--format=", "--binary", "--diff-merges=first-parent", commit.hash, "--", file.path], in: repository)
        _ = try Git.run(["apply", "--reverse", "--index", "-"], input: patch, in: repository)
        let message = "revert: \(file.path) from \(commit.shortHash) “\(commit.subject)”"
        _ = try Git.run(["commit", "--quiet", "-m", message, "--", file.path], in: repository)
        try loadCommits()
        commitIndex = 0
        fileIndex = 0
    }

    /// Opens the shown file in the editor at the line the diff line points at (`subl path:line`).
    func openInEditor(atDiffLine diffLine: Int?) throws {
        guard let file else { throw GitError(description: "this commit changes no file") }
        let path = repository.appendingPathComponent(file.path).path
        guard FileManager.default.fileExists(atPath: path) else { throw GitError(description: "\(file.path) no longer exists") }
        let editor = Process()
        editor.executableURL = URL(fileURLWithPath: editorCommand)
        editor.arguments = ["\(path):\(file.fileLine(atDiffLine: diffLine))"]
        try editor.run()
    }

    var header: String {
        "\(commit.shortHash)  \(commit.date)  \(commit.author)  \(commit.subject)"
    }

    var location: String {
        let fileLabel = file.map { "file \(fileIndex + 1)/\(files.count)  \($0.path)" } ?? "no file changes"
        return "commit \(commitIndex + 1)/\(commits.count)  ·  \(fileLabel)"
    }

    var plainText: String {
        ([header, location] + (file?.lines ?? [])).joined(separator: "\n")
    }
}

/// Only ever used on the main thread; observation callbacks hop back to it before touching the navigator.
extension Navigator: @unchecked Sendable {}
