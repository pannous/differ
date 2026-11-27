import SwiftUI

let addedBackground = Color.green.opacity(0.25)
let removedBackground = Color.red.opacity(0.25)
let hunkColor = Color.cyan
let metaColor = Color.secondary
let diffFont = Font.system(size: 12, design: .monospaced)
let helpText = "↓↑ file   →← commit (older/newer)   q quit"

enum LineKind {
    case added, removed, hunk, meta, context

    init(_ line: String) {
        if line.hasPrefix("+++") || line.hasPrefix("---") || line.hasPrefix(fileHeaderPrefix) { self = .meta }
        else if line.hasPrefix("+") { self = .added }
        else if line.hasPrefix("-") { self = .removed }
        else if line.hasPrefix("@@") { self = .hunk }
        else if line.hasPrefix(" ") || line.isEmpty { self = .context }
        else { self = .meta }
    }

    var background: Color {
        switch self {
        case .added: addedBackground
        case .removed: removedBackground
        default: .clear
        }
    }

    var foreground: Color {
        switch self {
        case .hunk: hunkColor
        case .meta: metaColor
        default: .primary
        }
    }
}

struct DiffView: View {
    @ObservedObject var navigator: Navigator

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(navigator.header).font(.headline).textSelection(.enabled)
                HStack {
                    Text(navigator.location).font(.subheadline)
                    Spacer()
                    Text(helpText).font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(10)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array((navigator.file?.lines ?? []).enumerated()), id: \.offset) { _, line in
                        let kind = LineKind(line)
                        Text(line.isEmpty ? " " : line)
                            .font(diffFont)
                            .foregroundStyle(kind.foreground)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(kind.background)
                    }
                }
                .textSelection(.enabled)
                .padding(8)
            }
            .id(navigator.position)
        }
        .frame(minWidth: 600, minHeight: 400)
    }
}
