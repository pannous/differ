// Delivers real keyDown events to an off-screen differ window (no focus taken),
// then prints the navigation location and the first line the diff view displays.
import AppKit

let arrowKeyCodes: [String: UInt16] = ["up": 126, "down": 125, "left": 123, "right": 124]
let settleDelay = 0.3

let navigator = try! Navigator(repository: URL(fileURLWithPath: CommandLine.arguments[1]))
let keys = CommandLine.arguments.dropFirst(2).map { arrowKeyCodes[$0]! }
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let window = makeDiffWindow(for: navigator)
window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
window.orderFrontRegardless()
let keyMonitor = installKeyMonitor(for: navigator)

func textViews(in view: NSView) -> [NSTextView] {
    ((view as? NSTextView).map { [$0] } ?? []) + view.subviews.flatMap(textViews)
}

DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay) {
    for keyCode in keys {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                     windowNumber: window.windowNumber, context: nil, characters: "",
                                     charactersIgnoringModifiers: "", isARepeat: false, keyCode: keyCode)!
        app.postEvent(event, atStart: false)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay) {
        window.contentView!.layoutSubtreeIfNeeded()
        print(navigator.location)
        print("title:", window.title)
        print(textViews(in: window.contentView!).map { $0.string.components(separatedBy: "\n")[0] }.joined())
        exit(0)
    }
}
app.run()
