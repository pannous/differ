import AppKit
import SwiftUI

let usage = """
usage: differ [repository] [--print] [--keys down,right,...]
  repository   git repository to browse (default: current directory)
  --print      print the selected diff to stdout instead of opening a window
  --keys       arrow keys to apply before showing (up, down, left, right)
"""

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("differ: \(message)\n".utf8))
    exit(1)
}

var repositoryPath = FileManager.default.currentDirectoryPath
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
    default: repositoryPath = argument
    }
}

let navigator: Navigator
do {
    navigator = try Navigator(repository: URL(fileURLWithPath: repositoryPath))
} catch {
    fail("\(error)")
}
initialKeys.forEach(navigator.handle)

if printOnly {
    print(navigator.plainText)
    exit(0)
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var keyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = makeDiffWindow(for: navigator)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.mainMenu = quitMenu()
        keyMonitor = installKeyMonitor(for: navigator)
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
