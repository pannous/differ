import Foundation

let wordToken = #/\w+|\s+|./#
/// Below this share of unchanged text a block counts as rewritten: word highlights would only be noise.
let minimumSimilarity = 0.4
let lineBreak = "\n"

/// A run of removed lines followed by the added lines replacing it; either side may be empty.
struct ChangeBlock {
    let removed: Range<Int>
    let added: Range<Int>
}

func changeBlocks(in lines: [String]) -> [ChangeBlock] {
    var blocks: [ChangeBlock] = []
    var index = 0
    func skip(_ kind: LineKind) -> Range<Int> {
        let start = index
        while index < lines.count, LineKind(lines[index]) == kind { index += 1 }
        return start..<index
    }
    while index < lines.count {
        let removed = skip(.removed), added = skip(.added)
        if removed.isEmpty && added.isEmpty { index += 1 } else { blocks.append(ChangeBlock(removed: removed, added: added)) }
    }
    return blocks
}

/// Changed character ranges per diff line. Each block's removed and added lines are compared as one stream
/// of words in which a line break counts as a space, so rewrapped text marks only the words that really changed.
func changedWords(in lines: [String]) -> [Int: [NSRange]] {
    var changes: [Int: [NSRange]] = [:]
    for block in changeBlocks(in: lines) {
        guard let words = wordChanges(block, in: lines) else { continue }
        for (line, ranges) in words { changes[line] = merged(ranges) }
    }
    return changes
}

/// The diff with every block that only moves line breaks (or the indentation after them) shown as unchanged
/// context in its new layout.
func withoutLayoutChanges(_ lines: [String]) -> [String] {
    var result = lines
    for block in changeBlocks(in: lines).reversed() {
        guard !block.removed.isEmpty, !block.added.isEmpty,
              BlockText(block.removed, in: lines).tokens == BlockText(block.added, in: lines).tokens else { continue }
        result.replaceSubrange(block.removed.lowerBound..<block.added.upperBound, with: block.added.map { " " + lines[$0].dropFirst() })
    }
    return result
}

/// Changed ranges keyed by diff line; nil when the sides are too different.
private func wordChanges(_ block: ChangeBlock, in lines: [String]) -> [Int: [NSRange]]? {
    let old = BlockText(block.removed, in: lines), new = BlockText(block.added, in: lines)
    var changes: [Int: [NSRange]] = [:], removedLength = 0
    for change in new.tokens.difference(from: old.tokens) {
        let (side, offset, isRemoval) = switch change {
        case .remove(let offset, _, _): (old, offset, true)
        case .insert(let offset, _, _): (new, offset, false)
        }
        guard let (line, range) = side.lineRange(of: offset) else { continue }
        changes[line, default: []].append(range)
        if isRemoval { removedLength += range.length }
    }
    let longer = max(old.length, new.length)
    guard longer == 0 || Double(old.length - removedLength) / Double(longer) >= minimumSimilarity else { return nil }
    return changes
}

/// One side of a block as a single text: each line's content preceded by a line break.
private struct BlockText {
    let lines: Range<Int>
    let tokens: [Token]
    let ranges: [NSRange]
    /// Offset of the line break that starts each line.
    let lineStarts: [Int]
    let length: Int

    init(_ lines: Range<Int>, in diff: [String]) {
        self.lines = lines
        let contents = lines.map { lineBreak + diff[$0].dropFirst() }
        lineStarts = contents.reduce(into: [0]) { $0.append($0.last! + $1.utf16.count) }.dropLast()
        let text = contents.joined()
        length = text.utf16.count
        let matches = text.matches(of: wordToken)
        tokens = matches.map { Token(text: $0.output) }
        ranges = matches.map { NSRange($0.range, in: text) }
    }

    /// The token's range within the diff line it starts on (the marker sits where the line break was);
    /// nil for a bare line break, which has nothing to highlight.
    func lineRange(of token: Int) -> (Int, NSRange)? {
        let range = ranges[token]
        let line = lineStarts.lastIndex { $0 <= range.location }!
        let start = max(range.location, lineStarts[line] + 1)
        let end = min(NSMaxRange(range), lineStarts.indices.contains(line + 1) ? lineStarts[line + 1] : length)
        guard end > start else { return nil }
        return (lines.lowerBound + line, NSRange(location: start - lineStarts[line], length: end - start))
    }
}

/// A word, symbol or whitespace run. Whitespace with a line break matches whitespace without one, so moving a
/// break is no change; blank lines (paragraphs) and the indentation after a break still count.
private struct Token: Equatable {
    let text: Substring

    static func == (left: Token, right: Token) -> Bool {
        guard let leftSpace = left.space, let rightSpace = right.space else { return left.text == right.text }
        if leftSpace.isParagraph != rightSpace.isParagraph { return false }
        if leftSpace.breaks > 0 && rightSpace.breaks > 0 { return leftSpace.indentation == rightSpace.indentation }
        return leftSpace.breaks > 0 || rightSpace.breaks > 0 || left.text == right.text
    }

    private var space: (breaks: Int, isParagraph: Bool, indentation: Substring)? {
        guard text.allSatisfy(\.isWhitespace) else { return nil }
        let breaks = text.filter(\.isNewline).count
        let indentation = text.lastIndex(where: \.isNewline).map { text[text.index(after: $0)...] } ?? text
        return (breaks, breaks > 1, indentation)
    }
}

/// Neighbouring changed tokens become one highlighted run.
private func merged(_ ranges: [NSRange]) -> [NSRange] {
    ranges.sorted { $0.location < $1.location }.reduce(into: []) { result, range in
        if let last = result.last, NSMaxRange(last) == range.location { result[result.count - 1].length += range.length }
        else { result.append(range) }
    }
}
