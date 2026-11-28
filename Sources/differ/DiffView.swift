import AppKit
import SwiftUI

let addedBackground = NSColor.systemGreen.withAlphaComponent(0.2)
let removedBackground = NSColor.systemRed.withAlphaComponent(0.2)
let addedWordBackground = NSColor.systemGreen.withAlphaComponent(0.55)
let removedWordBackground = NSColor.systemRed.withAlphaComponent(0.55)
/// Full-width line color, painted by FullWidthBackgroundLayoutManager beneath word highlights and the selection.
let lineBackground = NSAttributedString.Key("differLineBackground")
let hunkColor = NSColor.systemCyan
let metaColor = NSColor.secondaryLabelColor
let contextColor = NSColor.labelColor
let defaultFontSize: CGFloat = 12
let fontSizeRange: ClosedRange<CGFloat> = 8...40
let diffInset = NSSize(width: 8, height: 8)
let helpText = "↓↑ file   →← commit (older/newer)   ⌘± text size   ⌘E edit   ⌘U undo file   q quit"

@Observable
final class TextSize {
    private(set) var points = defaultFontSize

    func change(by step: CGFloat) {
        points = min(max(points + step, fontSizeRange.lowerBound), fontSizeRange.upperBound)
    }
}

enum LineKind: Equatable {
    case added, removed, hunk, meta, context

    init(_ line: String) {
        if line.hasPrefix("+++") || line.hasPrefix("---") || line.hasPrefix(fileHeaderPrefix) { self = .meta }
        else if line.hasPrefix("+") { self = .added }
        else if line.hasPrefix("-") { self = .removed }
        else if line.hasPrefix("@@") { self = .hunk }
        else if line.hasPrefix(" ") || line.isEmpty { self = .context }
        else { self = .meta }
    }

    func attributes(font: NSFont) -> [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: foreground]
        if let background { attributes[lineBackground] = background }
        return attributes
    }

    private var background: NSColor? {
        switch self {
        case .added: addedBackground
        case .removed: removedBackground
        default: nil
        }
    }

    var wordBackground: NSColor? {
        switch self {
        case .added: addedWordBackground
        case .removed: removedWordBackground
        default: nil
        }
    }

    private var foreground: NSColor {
        switch self {
        case .hunk: hunkColor
        case .meta: metaColor
        default: contextColor
        }
    }
}

struct DiffView: View {
    let navigator: Navigator
    let textSize: TextSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(navigator.header).font(.subheadline)
                Spacer()
                Text(helpText).font(.caption).foregroundStyle(.secondary)
            }
            .padding(10)
            Divider()
            DiffText(lines: navigator.file?.lines ?? [], fontSize: textSize.points)
        }
        .frame(minWidth: 600, minHeight: 400)
    }
}

/// Read-only AppKit text view: fast for large diffs, selectable, scrolls back to the top for each new file.
struct DiffText: NSViewRepresentable {
    let lines: [String]
    let fontSize: CGFloat

    final class Coordinator {
        var shownLines: [String]?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        let textView = scrollView.documentView as! NSTextView
        textView.textContainer?.replaceLayoutManager(FullWidthBackgroundLayoutManager())
        textView.isEditable = false
        textView.textContainerInset = diffInset
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let textView = scrollView.documentView as! NSTextView
        let selection = textView.selectedRange()
        textView.textStorage?.setAttributedString(render(lines))
        if context.coordinator.shownLines == lines {
            textView.setSelectedRange(selection)          // e.g. after a text size change
        } else {
            textView.setSelectedRange(NSRange(location: 0, length: 0))
            textView.scrollToBeginningOfDocument(nil)
        }
        context.coordinator.shownLines = lines
    }

    private func render(_ lines: [String]) -> NSAttributedString {
        let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let words = changedWords(in: lines)
        let text = NSMutableAttributedString()
        for (index, line) in lines.enumerated() {
            let lineStart = text.length, kind = LineKind(line)
            text.append(NSAttributedString(string: line + "\n", attributes: kind.attributes(font: font)))
            for range in words[index] ?? [] {
                text.addAttribute(.backgroundColor, value: kind.wordBackground!, range: NSRange(location: lineStart + range.location, length: range.length))
            }
        }
        return text
    }
}

/// Paints added/removed line colors across the whole width first; AppKit then draws the changed-word
/// highlights and the selection on top, each exactly on its own text.
final class FullWidthBackgroundLayoutManager: NSLayoutManager {
    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        enumerateLineFragments(forGlyphRange: glyphsToShow) { fragment, _, container, glyphs, _ in
            let characters = self.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            guard let color = self.textStorage?.attribute(lineBackground, at: characters.location, effectiveRange: nil) as? NSColor
            else { return }
            color.setFill()
            NSRect(x: origin.x, y: origin.y + fragment.minY, width: container.size.width, height: fragment.height).fill()
        }
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
    }
}
