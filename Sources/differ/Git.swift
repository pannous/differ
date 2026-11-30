import Foundation

let gitExecutable = "/usr/bin/git"
let commitFieldSeparator = "\u{1F}"
let commitLogFormat = ["%H", "%h", "%an", "%ad", "%s"].joined(separator: commitFieldSeparator)
let fileHeaderPrefix = "diff --git "
let hunkHeader = #/^@@ -\d+(?:,\d+)? \+(\d+)/#

struct Commit {
    let hash, shortHash, author, date, subject: String
}

struct FileDiff {
    let path: String
    let lines: [String]
}

struct GitError: Error, CustomStringConvertible {
    let description: String
}

enum Git {
    static func run(_ arguments: [String], input: String? = nil, in repository: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: gitExecutable)
        process.arguments = ["-C", repository.path] + arguments
        let output = Pipe(), errors = Pipe(), standardInput = Pipe()
        process.standardOutput = output
        process.standardError = errors
        if input != nil { process.standardInput = standardInput }
        // A semaphore, not waitUntilExit(): that spins the run loop, letting key presses and timers run mid-command.
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        try process.run()
        if let input {
            standardInput.fileHandleForWriting.write(Data(input.utf8))
            try standardInput.fileHandleForWriting.close()
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let errorData = errors.fileHandleForReading.readDataToEndOfFile()
        exited.wait()
        guard process.terminationStatus == 0 else {
            let message = String(decoding: errorData, as: UTF8.self)
            throw GitError(description: "git \(arguments.joined(separator: " ")) failed: \(message)")
        }
        return String(decoding: data, as: UTF8.self)
    }

    static func pathArguments(_ scope: String?) -> [String] { scope.map { ["--", $0] } ?? [] }

    /// Newest first, as `git log` lists them.
    static func commits(in repository: URL, scope: String?) throws -> [Commit] {
        let log = try run(["log", "--date=short", "--format=\(commitLogFormat)"] + pathArguments(scope), in: repository)
        return log.split(separator: "\n").map { line in
            let fields = line.components(separatedBy: commitFieldSeparator)
            return Commit(hash: fields[0], shortHash: fields[1], author: fields[2], date: fields[3], subject: fields[4])
        }
    }

    /// The diff of a commit against its (first) parent, split into one entry per file.
    static func fileDiffs(of commit: Commit, scope: String?, in repository: URL) throws -> [FileDiff] {
        let patch = try run(["show", "--format=", "--no-color", "-M", "--diff-merges=first-parent", commit.hash]
                            + pathArguments(scope), in: repository)
        var files: [FileDiff] = []
        var path = "", lines: [String] = []
        func flush() { if !lines.isEmpty { files.append(FileDiff(path: path, lines: withoutLayoutChanges(lines))) } }
        for line in patch.components(separatedBy: "\n") {
            if line.hasPrefix(fileHeaderPrefix) {
                flush()
                path = line.components(separatedBy: " b/").last ?? line
                lines = []
            }
            if !path.isEmpty { lines.append(line) }
        }
        flush()
        return files
    }
}

extension FileDiff {
    /// Line in the commit's version of the file that a diff line points at (a removed line: where it was).
    /// Before the first hunk (file header lines) or without a diff line: where the first hunk starts.
    func fileLine(atDiffLine index: Int?) -> Int {
        let firstHunk = lines.firstIndex { $0.firstMatch(of: hunkHeader) != nil } ?? 0
        let target = max(index ?? firstHunk, firstHunk)
        var next = 1, result = 1
        for line in lines.prefix(target + 1) {
            if let header = line.firstMatch(of: hunkHeader) { next = Int(header.1)!; result = next; continue }
            result = next
            if line.hasPrefix("+") || line.hasPrefix(" ") { next += 1 }
        }
        return result
    }
}
