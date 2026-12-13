import Foundation

public enum TextMetrics {
    // Keep combining marks, contractions, and hyphenated words together.
    private static let words = try! NSRegularExpression(
        pattern: #"[\p{L}\p{N}][\p{L}\p{N}\p{M}]*(?:[’'-][\p{L}\p{N}][\p{L}\p{N}\p{M}]*)*"#
    )

    public static func title(_ text: String) -> String {
        let line = nonemptyLines(text).first ?? ""
        let title = line.replacingOccurrences(of: #"^#{1,6}[ \t]+"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? "Untitled" : String(title.prefix(120))
    }

    public static func preview(_ text: String) -> String {
        String(nonemptyLines(text).dropFirst().joined(separator: " ").prefix(220))
    }

    public static func wordCount(_ text: String) -> Int {
        words.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    private static func nonemptyLines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}
