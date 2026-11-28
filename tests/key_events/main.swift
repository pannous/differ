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
    "control+c": KeyPress(code: 8, characters: "c", flags: .control),
    "command+c": KeyPress(code: 8, characters: "c", flags: .command),
]
let selectStep = "select"                     // selects the first characters of the diff before any key press
let selectedRange = NSRange(location: 0, length: 4)
let blankRowOffset: CGFloat = 400             // a point well below the fixture's short diff
let sampleFraction: CGFloat = 0.8             // across the line, far right of the selected word
let settleDelay = 0.3
let hiddenOrigin = NSPoint(x: -20000, y: -20000)

let navigator = try! Navigator(repository: URL(fileURLWithPath: CommandLine.arguments[1]))
let textSize = TextSize()
let steps = Array(CommandLine.arguments.dropFirst(2))
let keys = steps.filter { $0 != selectStep }.map { keyPresses[$0]! }
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let window = makeDiffWindow(for: navigator, textSize: textSize)
window.alphaValue = 0
window.ignoresMouseEvents = true
window.setFrameOrigin(hiddenOrigin)
window.orderFrontRegardless()
let keyMonitor = installKeyMonitor(for: navigator, textSize: textSize)
let pasteboard = NSPasteboard.general
let savedClipboard = pasteboard.string(forType: .string)
pasteboard.clearContents()

/// The selection highlight must cover only the selected text: far right of the selected line looks like blank space.
func selectionStaysOnText(_ textView: NSTextView) -> Bool {
    let bitmap = textView.bitmapImageRepForCachingDisplay(in: textView.bounds)!
    textView.cacheDisplay(in: textView.bounds, to: bitmap)
    let line = textView.layoutManager!.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil)
    let lineY = line.midY + textView.textContainerOrigin.y          // the text view is flipped, like bitmap rows
    let scale = CGFloat(bitmap.pixelsWide) / textView.bounds.width
    let sampleX = Int(CGFloat(bitmap.pixelsWide) * sampleFraction)
    func pixel(_ y: CGFloat) -> NSColor? { bitmap.colorAt(x: sampleX, y: Int(y * scale)) }
    return pixel(lineY) == pixel(lineY + blankRowOffset)
}

func textViews(in view: NSView) -> [NSTextView] {
    ((view as? NSTextView).map { [$0] } ?? []) + view.subviews.flatMap(textViews)
}

DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay) {
    if steps.contains(selectStep) {
        let textView = textViews(in: window.contentView!)[0]
        window.makeFirstResponder(textView)
        textView.setSelectedRange(selectedRange)
    }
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
        print("selection stays on text:", selectionStaysOnText(textView))
        print("copied:", pasteboard.string(forType: .string) ?? "")
        pasteboard.clearContents()
        if let savedClipboard { pasteboard.setString(savedClipboard, forType: .string) }
        print("window on screen:", NSScreen.screens.contains { $0.frame.intersects(window.frame) } && window.alphaValue > 0)
        exit(0)
    }
}
app.run()
