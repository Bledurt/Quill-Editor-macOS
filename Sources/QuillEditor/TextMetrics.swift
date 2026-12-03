import Foundation

enum TextMetrics {
    // Keep combining marks, contractions, and hyphenated words together.
    private static let words = try! NSRegularExpression(
        pattern: #"[\p{L}\p{N}][\p{L}\p{N}\p{M}]*(?:[’'-][\p{L}\p{N}][\p{L}\p{N}\p{M}]*)*"#
    )

    static func wordCount(_ text: String) -> Int {
        words.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }
}
