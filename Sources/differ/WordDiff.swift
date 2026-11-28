import Foundation

let wordToken = #/\w+|\s+|./#
/// Below this share of unchanged text a line pair counts as rewritten: word highlights would only be noise.
let minimumSimilarity = 0.4

/// Changed character ranges per diff line: each removed line is paired with the added line replacing it,
/// and only the words that differ between the two are marked.
func changedWords(in lines: [String]) -> [Int: [NSRange]] {
    var changes: [Int: [NSRange]] = [:]
    var index = 0
    while index < lines.count {
        guard LineKind(lines[index]) == .removed else { index += 1; continue }
        let removed = index
        while index < lines.count, LineKind(lines[index]) == .removed { index += 1 }
        let added = index
        while index < lines.count, LineKind(lines[index]) == .added { index += 1 }
        for (old, new) in zip(removed..<added, added..<index) {
            guard let (oldRanges, newRanges) = wordChanges(from: lines[old], to: lines[new]) else { continue }
            changes[old] = oldRanges
            changes[new] = newRanges
        }
    }
    return changes
}

/// Ranges of removed and inserted words, both lines including their +/- marker; nil when they are too different.
private func wordChanges(from old: String, to new: String) -> ([NSRange], [NSRange])? {
    let oldTokens = tokens(of: old), newTokens = tokens(of: new)
    let difference = newTokens.map(\.text).difference(from: oldTokens.map(\.text))
    var removedRanges: [NSRange] = [], insertedRanges: [NSRange] = []
    for change in difference {
        switch change {
        case .remove(let offset, _, _): removedRanges.append(oldTokens[offset].range)
        case .insert(let offset, _, _): insertedRanges.append(newTokens[offset].range)
        }
    }
    let changed = removedRanges.reduce(0) { $0 + $1.length }
    let longer = max(old.utf16.count, new.utf16.count) - 1
    guard longer > 0, Double(old.utf16.count - 1 - changed) / Double(longer) >= minimumSimilarity else { return nil }
    return (merged(removedRanges), merged(insertedRanges))
}

/// Tokens after the +/- marker, with their ranges in the whole line.
private func tokens(of line: String) -> [(text: Substring, range: NSRange)] {
    let content = line.dropFirst()
    return content.matches(of: wordToken).map { match in (match.output, NSRange(match.range, in: line)) }
}

/// Neighbouring changed tokens become one highlighted run.
private func merged(_ ranges: [NSRange]) -> [NSRange] {
    ranges.sorted { $0.location < $1.location }.reduce(into: []) { result, range in
        if let last = result.last, NSMaxRange(last) == range.location { result[result.count - 1].length += range.length }
        else { result.append(range) }
    }
}
