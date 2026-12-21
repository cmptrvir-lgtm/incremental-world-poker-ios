import Foundation

/// Small deterministic RNG (SplitMix64) so tests and previews can seed deals.
public struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed }
    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

public final class DeckAndDealer {
    private let config: BalanceConfig
    private var rng: any RandomNumberGenerator

    public init(config: BalanceConfig, rng: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        self.config = config
        self.rng = rng
    }

    /// 52 cards: each letter A...Z in Red and Black.
    public func buildDeck() -> [Card] {
        var cards = [Card]()
        cards.reserveCapacity(config.deck.size)
        for ch in config.deck.letters {
            for color in config.deck.colors {
                cards.append(Card(letter: ch, color: CardColor(code: color)))
            }
        }
        return cards
    }

    private func pick(_ upperBound: Int) -> Int {
        var r = rng
        let v = Int.random(in: 0..<upperBound, using: &r)
        rng = r
        return v
    }

    /// Weighted sampling without replacement (each card carries its letter's weight; both colour
    /// copies share it). Redeals the whole hand if it has fewer than `minVowels` vowels
    /// (A/E/I/O/U only, Y does not count), up to `maxRedeals` tries.
    public func dealHand(handSize: Int? = nil) -> [Card] {
        let size = handSize ?? config.deal.handSize
        let base = buildDeck()
        let maxTries = config.deal.redealIfBelowMinVowels ? max(1, config.deal.maxRedeals) : 1
        var last = [Card]()

        for _ in 1...maxTries {
            var pool = base
            var weights = pool.map { max(1, config.deck.letterWeights[String($0.letter)] ?? 1) }
            var total = weights.reduce(0, +)
            let count = min(size, pool.count)
            var hand = [Card]()
            hand.reserveCapacity(count)

            for _ in 0..<count {
                var r = pick(total)
                var picked = 0
                for i in pool.indices {
                    r -= weights[i]
                    if r < 0 { picked = i; break }
                }
                hand.append(pool.remove(at: picked))
                total -= weights.remove(at: picked)
            }

            last = hand
            let vowels = hand.filter { config.deal.vowels.contains($0.letter) }.count
            let belowMin = config.deal.redealIfBelowMinVowels && vowels < config.deal.minVowels
            let aboveMax = config.deal.maxVowels.map { vowels > $0 } ?? false
            if !belowMin && !aboveMax { return hand }
        }
        return last
    }
}
