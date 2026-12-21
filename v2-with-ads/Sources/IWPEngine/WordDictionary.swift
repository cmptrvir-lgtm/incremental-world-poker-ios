import Foundation

/// Bundled word list (ENABLE + A, I, O) with a fast anagram index.
/// Words longer than `maxHandSize` are counted but not indexed (a hand never has more than 8 cards).
public final class WordDictionary: @unchecked Sendable {
    public let totalWordCount: Int
    private let bySortedLetters: [String: [String]]
    private let allWords: Set<String>

    private init(total: Int, bySorted: [String: [String]], all: Set<String>) {
        self.totalWordCount = total
        self.bySortedLetters = bySorted
        self.allWords = all
    }

    public var indexedWordCount: Int { allWords.count }

    public func contains(_ word: String) -> Bool { allWords.contains(word.uppercased()) }

    private static func sortedKey(_ upper: String) -> String {
        String(decoding: Array(upper.utf8).sorted(), as: UTF8.self)
    }

    /// Every dictionary word that can be spelled from a sub-multiset of `cards`.
    public func solveHand(_ cards: [Card]) -> Set<String> {
        let n = cards.count
        if n == 0 { return [] }
        let sorted: [UInt8] = cards.map { $0.letter.asciiValue ?? 0 }.sorted()
        var result = Set<String>()
        var visited = Set<String>()
        var buf = [UInt8](repeating: 0, count: n)

        func dfs(_ index: Int, _ len: Int) {
            if len > 0 {
                let key = String(decoding: buf[0..<len], as: UTF8.self)
                if visited.insert(key).inserted, let words = bySortedLetters[key] {
                    for w in words { result.insert(w) }
                }
            }
            var i = index
            while i < n {
                if i > index && sorted[i] == sorted[i - 1] { i += 1; continue }
                buf[len] = sorted[i]
                dfs(i + 1, len + 1)
                i += 1
            }
        }
        dfs(0, 0)
        return result
    }

    /// Parses newline-separated words. Blank lines are skipped, matching is case-insensitive.
    public static func load(data: Data, maxHandSize: Int = 8, extraWords: [String] = []) -> WordDictionary {
        var bySorted = [String: [String]](minimumCapacity: 65536)
        var all = Set<String>(minimumCapacity: 90000)
        var total = 0

        func add(_ raw: Substring) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return }
            total += 1
            if trimmed.utf8.count <= maxHandSize {
                let upper = trimmed.uppercased()
                if all.insert(upper).inserted {
                    bySorted[sortedKey(upper), default: []].append(upper)
                }
            }
        }

        let text = String(decoding: data, as: UTF8.self)
        text.split(whereSeparator: { $0 == "\n" || $0 == "\r" }).forEach { add($0) }
        // Extra one-letter words (A, I, O) are added only if the file does not already contain them.
        for w in extraWords where !all.contains(w.uppercased()) { add(Substring(w)) }
        return WordDictionary(total: total, bySorted: bySorted, all: all)
    }

    public static func load(url: URL, maxHandSize: Int = 8, extraWords: [String] = []) throws -> WordDictionary {
        load(data: try Data(contentsOf: url), maxHandSize: maxHandSize, extraWords: extraWords)
    }
}
