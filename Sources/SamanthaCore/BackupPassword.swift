import Foundation

package struct BackupPassword: Sendable {
    package enum Verdict: Equatable, Sendable { case tooShort, easy, good }

    package static let shortest = 12
    static let least = 45.0
    private static let letters = Array("abcdefghjkmnpqrstuvwxyz23456789"), groups = 5, groupLength = 4
    private static let keyboard = ["`1234567890-=", " qwertyuiop[]", " asdfghjkl;'", " zxcvbnm,./"].map(Array.init)
    private static let swaps: [[Character: Character]] = [
        ["0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "8": "b", "9": "g", "@": "a", "$": "s", "!": "i", "+": "t"], ["0": "o", "1": "l", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s", "!": "l"],
    ]
    private static let shortestName = 3, shortestWord = 4, longestWord = 24, shortestWalk = 3, shortestBraid = 6
    private static let bits = (letter: 4.7, digit: 3.3, other: 5.2, word: 12.0, own: 4.0, walk: 10.0, again: 4.0, year: 6.0)

    private let words: Set<String>, own: Set<String>

    package init(words: Set<String>, own names: [String]) {
        self.words = words
        let plain = names.map(Self.plain), parts = plain.flatMap { $0.split { !$0.isLetter }.map(String.init) }
        own = Set(plain.map { $0.filter(\.isLetter) } + parts).filter { $0.count >= Self.shortestName }
    }

    package static func ofThisMac(own names: [String]) -> BackupPassword {
        let lists = ["words", "propernames"].compactMap { try? String(contentsOfFile: "/usr/share/dict/\($0)", encoding: .utf8) }
        return BackupPassword(words: Set(lists.flatMap { $0.split(separator: "\n").filter { $0.utf8.count >= shortestWord }.map { $0.lowercased() } }), own: names)
    }

    package static func suggested() -> String {
        (0..<groups).map { _ in String((0..<groupLength).map { _ in letters.randomElement()! }) }.joined(separator: "-")
    }

    package func verdict(on password: String) -> Verdict {
        password.count < Self.shortest ? .tooShort : strength(of: password) < Self.least ? .easy : .good
    }

    func strength(of password: String) -> Double {
        let text = Array(Self.plain(password)), readings = [text] + Self.swaps.map { swap in text.map { swap[$0] ?? $0 } }
        var least = [0.0] + [Double](repeating: .infinity, count: text.count)
        for start in text.indices {
            func reach(_ end: Int, for bits: Double) { least[end] = min(least[end], least[start] + bits) }
            let goesOn = start == 0 || text[start].isLetter == text[start - 1].isLetter
            reach(start + 1, for: goesOn && text[start].isLetter ? Self.bits.letter : goesOn && text[start].isNumber ? Self.bits.digit : Self.bits.other)
            for reading in readings {
                for end in stride(from: start + Self.shortestName, through: min(text.count, start + Self.longestWord), by: 1) {
                    let word = String(reading[start..<end])
                    if own.contains(word) { reach(end, for: Self.bits.own) } else if word.count >= Self.shortestWord, isWord(word) { reach(end, for: Self.bits.word) }
                }
            }
            for (step, shortest) in [(1, Self.shortestWalk), (2, Self.shortestBraid)] {
                var end = start + step
                while end < text.count, Self.areNear(text[end - step], text[end]) { end += 1 }
                if end - start >= shortest { (start + shortest...end).forEach { reach($0, for: Self.bits.walk * Double(step)) } }
            }
            for length in 1..<max(2, start + 1) where length <= start {
                var end = start
                while end < text.count, text[end] == text[end - length] { end += 1 }
                if end - start >= max(2, length) { reach(end, for: Self.bits.again) }
            }
            if start + 4 <= text.count, let year = Int(String(text[start..<start + 4])), (1900...2099).contains(year) { reach(start + 4, for: Self.bits.year) }
        }
        return least[text.count]
    }

    private func isWord(_ word: String) -> Bool { words.contains(word) || word.last == "s" && word.count > Self.shortestWord && words.contains(String(word.dropLast())) }

    private static func plain(_ text: String) -> String { text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil) }

    private static func areNear(_ first: Character, _ second: Character) -> Bool {
        if let one = first.asciiValue, let two = second.asciiValue, first.isLetter && second.isLetter || first.isNumber && second.isNumber, abs(Int(one) - Int(two)) == 1 { return true }
        guard let (row, column) = place(of: first), let (otherRow, otherColumn) = place(of: second) else { return false }
        return abs(row - otherRow) < 2 && abs(column - otherColumn) < 2
    }

    private static func place(of key: Character) -> (Int, Int)? {
        for (row, keys) in keyboard.enumerated() { if key != " ", let column = keys.firstIndex(of: key) { return (row, column) } }
        return nil
    }
}
