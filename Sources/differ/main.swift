import AppKit
import SwiftUI

let usage = """
usage: differ [repository] [--print] [--keys down,right,...]
  repository   git repository to browse (default: the current directory if it is one,
               else the last repository opened, else a folder picker)
  --print      print the selected diff to stdout instead of opening a window
  --keys       arrow keys to apply before showing (up, down, left, right)
"""
let defaultsSuite = ProcessInfo.processInfo.environment["DIFFER_DEFAULTS_SUITE"] ?? "com.pannous.differ"
let lastRepositoryKey = "lastRepository"
let defaults = UserDefaults(suiteName: defaultsSuite)!
let currentDirectory = FileManager.default.currentDirectoryPath

func warn(_ message: String) {
    FileHandle.standardError.write(Data("differ: \(message)\n".utf8))
}

func fail(_ message: String) -> Never {
    warn(message)
    exit(1)
}

func openRepository(_ path: String) throws -> Navigator {
    try Navigator(repository: URL(fileURLWithPath: path))
}

/// Asks for a folder until it is a git repository; cancelling quits.
func pickRepository() -> Navigator {
    NSApplication.shared.setActivationPolicy(.regular)
    NSApp.activate()
    while true {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Choose a git repository"
        guard panel.runModal() == .OK, let url = panel.url else { exit(0) }
        do { return try openRepository(url.path) } catch { NSAlert(error: error).runModal() }
    }
}

func resolveNavigator() -> Navigator {
    if let path = explicitRepository {
        do { return try openRepository(path) } catch { fail("\(error)") }
    }
    if let current = try? openRepository(currentDirectory) { return current }
    if let last = defaults.string(forKey: lastRepositoryKey) {
        do { return try openRepository(last) } catch { warn("cannot reopen last repository: \(error)") }
    }
    guard !printOnly else { fail("\(currentDirectory) is not a git repository and none was opened before\n\(usage)") }
    return pickRepository()
}

var explicitRepository: String?
var printOnly = false
var initialKeys: [Key] = []
var arguments = CommandLine.arguments.dropFirst()
while let argument = arguments.popFirst() {
    switch argument {
    case "--print": printOnly = true
    case "--keys":
        guard let list = arguments.popFirst() else { fail("--keys needs a value\n\(usage)") }
        initialKeys = list.split(separator: ",").map { name in
            guard let key = Key(rawValue: String(name)) else { fail("unknown key \(name)\n\(usage)") }
            return key
        }
    case "-h", "--help": print(usage); exit(0)
    default: explicitRepository = argument
    }
}

let navigator = resolveNavigator()
defaults.set(navigator.repository.path, forKey: lastRepositoryKey)
initialKeys.forEach(navigator.handle)

if printOnly {
    print(navigator.plainText)
    exit(0)
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    let textSize = TextSize()
    var keyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = makeDiffWindow(for: navigator, textSize: textSize)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.mainMenu = quitMenu()
        keyMonitor = installKeyMonitor(for: navigator, textSize: textSize)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func quitMenu() -> NSMenu {
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit differ", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let appItem = NSMenuItem()
        appItem.submenu = appMenu
        let menu = NSMenu()
        menu.addItem(appItem)
        return menu
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
