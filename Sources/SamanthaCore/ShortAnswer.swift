import Foundation

enum ShortAnswer {
    static func word(in answer: String?) -> String? {
        let words = (answer ?? "").lowercased().split(whereSeparator: \.isNewline).map { $0.filter { !"*`. \t".contains($0) } }.filter { $0.hasPrefix("answer:") }
        return words.count == 1 ? String(words[0].dropFirst("answer:".count)) : nil
    }
}
