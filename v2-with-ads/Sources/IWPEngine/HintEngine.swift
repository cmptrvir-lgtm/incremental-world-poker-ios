import Foundation

/// Progressive hints: 8 steps (length / revealed letter index) with a fallback to the longest unfound word.
public struct HintEngine {
    private let config: BalanceConfig
    public init(config: BalanceConfig) { self.config = config }

    public func hints(for hand: HandState, hintLevel: Int) -> [HintItem] {
        if hintLevel <= 0 { return [] }
        let found = hand.foundWordSet
        let unfound = hand.validWords.filter { !found.contains($0) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0 < $1 }
        guard let longestUnfound = unfound.first else { return [] }

        // Group unlocked steps by word length, preserving first-seen order.
        var lengthOrder = [Int]()
        var indicesByLength = [Int: Set<Int>]()
        for step in config.hints.steps where step.level <= hintLevel {
            if indicesByLength[step.wordLength] == nil { lengthOrder.append(step.wordLength) }
            indicesByLength[step.wordLength, default: []].insert(step.letterIndex)
        }

        var items = [HintItem]()
        var fallbackShown = false
        for len in lengthOrder {
            let indices = indicesByLength[len] ?? []
            let word: String
            let isFallback: Bool
            if let match = unfound.first(where: { $0.count == len }) {
                word = match; isFallback = false
            } else {
                if fallbackShown { continue }
                word = longestUnfound; isFallback = true; fallbackShown = true
            }
            let pattern = word.enumerated().map { (i, ch) in indices.contains(i + 1) ? String(ch) : "_" }
                .joined(separator: " ")
            items.append(HintItem(targetLength: word.count, pattern: pattern, isFallback: isFallback))
        }
        return items
    }
}
