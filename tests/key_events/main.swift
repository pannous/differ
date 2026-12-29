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
    "command+plus": KeyPress(code: 24, characters: "=", flags: .command),
    "command+shift+plus": KeyPress(code: 24, characters: "+", flags: [.command, .shift]),
    "command+minus": KeyPress(code: 27, characters: "-", flags: .command),
    "control+c": KeyPress(code: 8, characters: "c", flags: .control),
    "command+c": KeyPress(code: 8, characters: "c", flags: .command),
    "command+u": KeyPress(code: 32, characters: "u", flags: .command),
    "command+e": KeyPress(code: 14, characters: "e", flags: .command),
]
let selectStep = "select"                     // "select" or "select:N": selects the start of diff line N before any key press
let selectedRange = NSRange(location: 0, length: 4)
let blankRowOffset: CGFloat = 400             // a point well below the fixture's short diff
let sampleFraction: CGFloat = 0.8             // across the line, far right of the selected word
let settleDelay = 0.3
let hiddenOrigin = NSPoint(x: -20000, y: -20000)

confirm = { question in print("confirm:", question.components(separatedBy: "\n")[0]); return true }
report = { error in print("error:", error) }
func openedNavigator() -> Navigator {
    do { return try Navigator(path: URL(fileURLWithPath: CommandLine.arguments[1])) } catch { fail("\(error)") }
}
let navigator = openedNavigator()
let textSize = TextSize()
let steps = Array(CommandLine.arguments.dropFirst(2))
let selectedLine = steps.first { $0.hasPrefix(selectStep) }.map { Int($0.split(separator: ":").last!) ?? 0 }
let keys = steps.filter { !$0.hasPrefix(selectStep) }.map { keyPresses[$0]! }
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let window = makeDiffWindow(for: navigator, textSize: textSize)
window.alphaValue = 0
window.ignoresMouseEvents = true
window.setFrameOrigin(hiddenOrigin)
window.orderFrontRegardless()
let keyMonitor = installKeyMonitor(for: navigator, textSize: textSize)
let pasteboard = copyPasteboard                // a private one under test (DIFFER_PASTEBOARD), never the user's clipboard
pasteboard.clearContents()

/// Whether the far right of a diff line looks like blank space below the text (bitmap rows run top-down,
/// like the flipped text view).
func rightEdgeIsBlank(atDiffLine diffLine: Int, in textView: NSTextView) -> Bool {
    let bitmap = textView.bitmapImageRepForCachingDisplay(in: textView.bounds)!
    textView.cacheDisplay(in: textView.bounds, to: bitmap)
    let lineStart = textView.string.components(separatedBy: "\n").prefix(diffLine).reduce(0) { $0 + $1.utf16.count + 1 }
    let glyph = textView.layoutManager!.glyphIndexForCharacter(at: lineStart)
    let line = textView.layoutManager!.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
    let lineY = line.midY + textView.textContainerOrigin.y
    let scale = CGFloat(bitmap.pixelsWide) / textView.bounds.width
    let sampleX = Int(CGFloat(bitmap.pixelsWide) * sampleFraction)
    func pixel(_ y: CGFloat) -> NSColor? { bitmap.colorAt(x: sampleX, y: Int(y * scale)) }
    return pixel(lineY) == pixel(lineY + blankRowOffset)
}

/// The text of every run shown with this word highlight, joined by "|".
func highlighted(_ color: NSColor, in textView: NSTextView) -> String {
    let storage = textView.textStorage!
    var runs: [String] = []
    storage.enumerateAttribute(.backgroundColor, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
        if value as? NSColor == color { runs.append(storage.attributedSubstring(from: range).string) }
    }
    return runs.joined(separator: "|")
}

func textViews(in view: NSView) -> [NSTextView] {
    ((view as? NSTextView).map { [$0] } ?? []) + view.subviews.flatMap(textViews)
}

DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay) {
    if let selectedLine {
        let textView = textViews(in: window.contentView!)[0]
        let lineStart = textView.string.components(separatedBy: "\n").prefix(selectedLine).reduce(0) { $0 + $1.utf16.count + 1 }
        window.makeFirstResponder(textView)
        textView.setSelectedRange(NSRange(location: lineStart, length: selectedRange.length))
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
        print("added words:", highlighted(addedWordBackground, in: textView))
        print("removed words:", highlighted(removedWordBackground, in: textView))
        print("selection stays on text:", rightEdgeIsBlank(atDiffLine: 0, in: textView))   // line 0 holds the selection
        let lastAdded = textView.string.components(separatedBy: "\n").lastIndex { $0.hasPrefix("+") && !$0.hasPrefix("+++") }
        print("added line spans the width:", lastAdded.map { !rightEdgeIsBlank(atDiffLine: $0, in: textView) } ?? false)
        print("copied:", pasteboard.string(forType: .string) ?? "")
        print("window on screen:", NSScreen.screens.contains { $0.frame.intersects(window.frame) } && window.alphaValue > 0)
        exit(0)
    }
}
app.run()
