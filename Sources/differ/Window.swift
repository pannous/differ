import AppKit
import SwiftUI

let quitCharacters: Set<String> = ["q", "\u{1B}"]
let keyCodes: [UInt16: Key] = [126: .up, 125: .down, 123: .left, 124: .right]
let copyCharacter = "c"                                            // with Command or Control (some mice send ⌃C)
let copyPasteboard = ProcessInfo.processInfo.environment["DIFFER_PASTEBOARD"]
    .map { NSPasteboard(name: NSPasteboard.Name($0)) } ?? .general
let editCharacter = "e"                                            // with Command: open in the editor
let revertCharacter = "u"                                          // with Command: undo the shown file's change
let fontSizeSteps: [String: CGFloat] = ["+": 1, "=": 1, "-": -1]   // with Command or Control; "=" is the unshifted "+" key
let hasReaderOnStderr = isatty(STDERR_FILENO) == 1 || CommandLine.arguments.contains("--print")
let windowSize = NSSize(width: 1000, height: 750)

func makeDiffWindow(for navigator: Navigator, textSize: TextSize) -> NSWindow {
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: windowSize),
                          styleMask: [.titled, .closable, .resizable, .miniaturizable],
                          backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.subtitle = ([navigator.repository.lastPathComponent] + [navigator.scope].compactMap { $0 }).joined(separator: " · ")
    window.contentView = NSHostingView(rootView: DiffView(navigator: navigator, textSize: textSize))
    showLocation(of: navigator, inTitleOf: window)
    return window
}

/// Title bar shows "commit i/N · file j/M path" and follows every navigation step.
func showLocation(of navigator: Navigator, inTitleOf window: NSWindow) {
    window.title = withObservationTracking { navigator.location } onChange: {
        DispatchQueue.main.async { showLocation(of: navigator, inTitleOf: window) }
    }
}

/// Arrow keys navigate, ⌘/⌃ +/− resize the text, ⌘C/⌃C copy, q/Esc quit; everything else goes on to the window.
func installKeyMonitor(for navigator: Navigator, textSize: TextSize) -> Any? {
    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
        let character = event.charactersIgnoringModifiers ?? ""
        let modifiers = event.modifierFlags
        let commandOrControl = !modifiers.isDisjoint(with: [.control, .command])
        if commandOrControl, let step = fontSizeSteps[character] { textSize.change(by: step); return nil }
        if commandOrControl, character == copyCharacter {
            copySelection(in: event.window)
            return nil
        }
        if modifiers.contains(.command), character == editCharacter {
            do { try navigator.openInEditor(atDiffLine: selectedDiffLine(in: event.window)) } catch { report(error) }
            return nil
        }
        if modifiers.contains(.command), character == revertCharacter {
            do {
                if let question = try navigator.revertQuestion, confirm(question) { try navigator.revertShownFile() }
            } catch { report(error) }
            return nil
        }
        if let key = keyCodes[event.keyCode] { navigator.handle(key); return nil }
        if quitCharacters.contains(character) { NSApp.terminate(nil); return nil }
        return event
    }
}

/// App menu with Quit, Edit menu with Copy / Select All: key equivalents like ⌘C only work through a menu.
func makeMainMenu() -> NSMenu {
    let menu = NSMenu()
    for (title, items) in [
        ("differ", [("Quit differ", #selector(NSApplication.terminate(_:)), "q")]),
        ("Edit", [("Copy", #selector(NSText.copy(_:)), "c"), ("Select All", #selector(NSText.selectAll(_:)), "a")]),
    ] {
        let submenu = NSMenu(title: title)
        for (itemTitle, action, key) in items { submenu.addItem(withTitle: itemTitle, action: action, keyEquivalent: key) }
        let item = NSMenuItem()
        item.submenu = submenu
        menu.addItem(item)
    }
    return menu
}

/// Plain text of the selection (several selected ranges joined by newlines).
func copySelection(in window: NSWindow?) {
    guard let textView = window?.firstResponder as? NSTextView else { return }
    let text = textView.string as NSString
    let selected = textView.selectedRanges.map(\.rangeValue).filter { $0.length > 0 }.map(text.substring(with:))
    guard !selected.isEmpty else { return }
    copyPasteboard.clearContents()
    copyPasteboard.setString(selected.joined(separator: "\n"), forType: .string)
}

/// The diff line holding the cursor, once the user has clicked into the diff.
func selectedDiffLine(in window: NSWindow?) -> Int? {
    guard let textView = window?.firstResponder as? NSTextView else { return nil }
    let prefix = textView.string.prefix(textView.selectedRange().location)
    return prefix.reduce(0) { $1 == "\n" ? $0 + 1 : $0 }
}

func warn(_ message: String) {
    FileHandle.standardError.write(Data("differ: \(message)\n".utf8))
}

/// Cannot start. Launched by another app (Sublime Text, MarkdownPreview) nobody reads stderr, so the reason is shown.
func fail(_ message: String) -> Never {
    if hasReaderOnStderr { warn(message) } else { report(GitError(description: message)) }
    exit(1)
}

/// Failures the user caused are shown, not swallowed. Swappable so tests stay invisible.
var report: (Error) -> Void = { error in
    warn("\(error)")
    NSApplication.shared.setActivationPolicy(.regular)
    NSApp.activate()
    let alert = NSAlert()
    alert.messageText = "\(error)"
    alert.runModal()
}

/// Asks before changing the repository. Swappable so tests stay invisible.
var confirm: (String) -> Bool = { question in
    let alert = NSAlert()
    alert.messageText = question
    alert.addButton(withTitle: "Undo")
    alert.addButton(withTitle: "Cancel")
    return alert.runModal() == .alertFirstButtonReturn
}
