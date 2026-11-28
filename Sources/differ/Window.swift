import AppKit
import SwiftUI

let quitCharacters: Set<String> = ["q", "\u{1B}"]
let keyCodes: [UInt16: Key] = [126: .up, 125: .down, 123: .left, 124: .right]
let windowSize = NSSize(width: 1000, height: 750)

func makeDiffWindow(for navigator: Navigator) -> NSWindow {
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: windowSize),
                          styleMask: [.titled, .closable, .resizable, .miniaturizable],
                          backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.subtitle = navigator.repository.lastPathComponent
    window.contentView = NSHostingView(rootView: DiffView(navigator: navigator))
    showLocation(of: navigator, inTitleOf: window)
    return window
}

/// Title bar shows "commit i/N · file j/M path" and follows every navigation step.
func showLocation(of navigator: Navigator, inTitleOf window: NSWindow) {
    window.title = withObservationTracking { navigator.location } onChange: {
        DispatchQueue.main.async { showLocation(of: navigator, inTitleOf: window) }
    }
}

/// Arrow keys navigate, q/Esc quit; everything else goes on to the window.
func installKeyMonitor(for navigator: Navigator) -> Any? {
    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
        if let key = keyCodes[event.keyCode] { navigator.handle(key); return nil }
        if quitCharacters.contains(event.charactersIgnoringModifiers ?? "") { NSApp.terminate(nil); return nil }
        return event
    }
}
