import Foundation

let gitExecutable = "/usr/bin/git"
let commitFieldSeparator = "\u{1F}"
let commitLogFormat = ["%H", "%h", "%an", "%ad", "%s"].joined(separator: commitFieldSeparator)
let fileHeaderPrefix = "diff --git "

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
    static func run(_ arguments: [String], in repository: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: gitExecutable)
        process.arguments = ["-C", repository.path] + arguments
        let output = Pipe(), errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let errorData = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(decoding: errorData, as: UTF8.self)
            throw GitError(description: "git \(arguments.joined(separator: " ")) failed: \(message)")
        }
        return String(decoding: data, as: UTF8.self)
    }

    /// Newest first, as `git log` lists them.
    static func commits(in repository: URL) throws -> [Commit] {
        let log = try run(["log", "--date=short", "--format=\(commitLogFormat)"], in: repository)
        return log.split(separator: "\n").map { line in
            let fields = line.components(separatedBy: commitFieldSeparator)
            return Commit(hash: fields[0], shortHash: fields[1], author: fields[2], date: fields[3], subject: fields[4])
        }
    }

    /// The diff of a commit against its (first) parent, split into one entry per file.
    static func fileDiffs(of commit: Commit, in repository: URL) throws -> [FileDiff] {
        let patch = try run(["show", "--format=", "--no-color", "-M", "--diff-merges=first-parent", commit.hash], in: repository)
        var files: [FileDiff] = []
        var path = "", lines: [String] = []
        func flush() { if !lines.isEmpty { files.append(FileDiff(path: path, lines: lines)) } }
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
