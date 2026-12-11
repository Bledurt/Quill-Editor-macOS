import Foundation

struct MarkdownEdit: Equatable {
    let range: NSRange
    let replacement: String
    let selection: NSRange
}

enum MarkdownFormat: String {
    case bold = "Bold"
    case italic = "Italic"
    case link = "Link"

    func edit(in text: String, selection: NSRange) -> MarkdownEdit? {
        let source = text as NSString
        // Reject selections that split an emoji or a combining sequence.
        guard selection.location <= source.length,
              selection.length <= source.length - selection.location,
              let range = Range(selection, in: text),
              range.lowerBound.samePosition(in: text) != nil,
              range.upperBound.samePosition(in: text) != nil else { return nil }
        let selected = source.substring(with: selection)
        switch self {
        case .bold, .italic:
            let marker = self == .bold ? "**" : "*"
            return MarkdownEdit(range: selection, replacement: marker + selected + marker,
                                selection: NSRange(location: selection.location + marker.utf16.count, length: selection.length))
        case .link:
            let label = selected.isEmpty ? "link text" : selected
            return MarkdownEdit(range: selection, replacement: "[\(label)](https://)",
                                selection: NSRange(location: selection.location + label.utf16.count + 3, length: 8))
        }
    }
}
