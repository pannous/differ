// Delivers real keyDown events to an invisible differ window (transparent, off-screen, no focus taken),
// then prints the navigation location, window title, first diff line shown and its font size.
import AppKit

struct KeyPress { let code: UInt16; let characters: String; let flags: NSEvent.ModifierFlags }
let keyPresses: [String: KeyPress] = [
    "up": KeyPress(code: 126, characters: "", flags: []),
    "down": KeyPress(code: 125, characters: "", flags: []),
    "left": KeyPress(code: 123, characters: "", flags: []),
    "right": KeyPress(code: 124, characters: "", flags: []),
    "control+plus": KeyPress(code: 24, characters: "=", flags: .control),
    "control+minus": KeyPress(code: 27, characters: "-", flags: .control),
]
let settleDelay = 0.3
let hiddenOrigin = NSPoint(x: -20000, y: -20000)

let navigator = try! Navigator(repository: URL(fileURLWithPath: CommandLine.arguments[1]))
let textSize = TextSize()
let keys = CommandLine.arguments.dropFirst(2).map { keyPresses[$0]! }
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let window = makeDiffWindow(for: navigator, textSize: textSize)
window.alphaValue = 0
window.ignoresMouseEvents = true
window.setFrameOrigin(hiddenOrigin)
window.orderFrontRegardless()
let keyMonitor = installKeyMonitor(for: navigator, textSize: textSize)

func textViews(in view: NSView) -> [NSTextView] {
    ((view as? NSTextView).map { [$0] } ?? []) + view.subviews.flatMap(textViews)
}

DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay) {
    for key in keys {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: key.flags, timestamp: 0,
                                     windowNumber: window.windowNumber, context: nil, characters: key.characters,
                                     charactersIgnoringModifiers: key.characters, isARepeat: false, keyCode: key.code)!
        app.postEvent(event, atStart: false)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay) {
        window.contentView!.layoutSubtreeIfNeeded()
        let textView = textViews(in: window.contentView!)[0]
        let font = textView.textStorage!.attribute(.font, at: 0, effectiveRange: nil) as! NSFont
        print(navigator.location)
        print("title:", window.title)
        print(textView.string.components(separatedBy: "\n")[0])
        print("font size:", Int(font.pointSize))
        print("window on screen:", NSScreen.screens.contains { $0.frame.intersects(window.frame) } && window.alphaValue > 0)
        exit(0)
    }
}
app.run()
