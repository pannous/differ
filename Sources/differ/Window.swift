import AppKit
import SwiftUI

let quitCharacters: Set<String> = ["q", "\u{1B}"]
let keyCodes: [UInt16: Key] = [126: .up, 125: .down, 123: .left, 124: .right]
let copyCharacter = "c"                                            // with Command or Control (some mice send ⌃C)
let fontSizeSteps: [String: CGFloat] = ["+": 1, "=": 1, "-": -1]   // with Control; "=" is the unshifted "+" key
let windowSize = NSSize(width: 1000, height: 750)

func makeDiffWindow(for navigator: Navigator, textSize: TextSize) -> NSWindow {
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: windowSize),
                          styleMask: [.titled, .closable, .resizable, .miniaturizable],
                          backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.subtitle = navigator.repository.lastPathComponent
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

/// Arrow keys navigate, Control +/− resize the text, ⌘C/⌃C copy, q/Esc quit; everything else goes on to the window.
func installKeyMonitor(for navigator: Navigator, textSize: TextSize) -> Any? {
    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
        let character = event.charactersIgnoringModifiers ?? ""
        let modifiers = event.modifierFlags
        if modifiers.contains(.control), let step = fontSizeSteps[character] { textSize.change(by: step); return nil }
        if !modifiers.isDisjoint(with: [.control, .command]), character == copyCharacter {
            event.window?.firstResponder?.tryToPerform(#selector(NSText.copy(_:)), with: nil)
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
