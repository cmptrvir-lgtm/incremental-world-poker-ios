import XCTest
@testable import IWPEngine

final class ConfigAndDictionaryTests: XCTestCase {
    func testV2ConfigLoadsMinVowelsWeightsAndEconomy() {
        let c = Fixture.config
        XCTAssertEqual(c.version, "0.2-proposed")
        XCTAssertEqual(c.deal.minVowels, 2)
        XCTAssertEqual(c.deal.maxRedeals, 20)
        XCTAssertEqual(c.deal.handSize, 7)
        XCTAssertNil(c.deal.maxVowels)
        XCTAssertEqual(Set(c.deal.vowels), Set("AEIOU"))
        XCTAssertFalse(c.deal.vowels.contains("Y"))
        XCTAssertEqual(c.deck.letterWeights.count, 26)
        for ch in "ABCDEFGHILMNOPRSTUY" { XCTAssertEqual(c.deck.letterWeights[String(ch)], 4, "\(ch)") }
        XCTAssertEqual(c.deck.letterWeights["V"], 3)
        XCTAssertEqual(c.deck.letterWeights["W"], 3)
        XCTAssertEqual(c.deck.letterWeights["J"], 2)
        XCTAssertEqual(c.deck.letterWeights["K"], 2)
        for ch in "QXZ" { XCTAssertEqual(c.deck.letterWeights[String(ch)], 1) }
        XCTAssertEqual(c.antes.cumulativeTargets, [1650, 13200, 110000, 880000, 6_600_000, 55_000_000, 440_000_000, 3_300_000_000])
        XCTAssertEqual(c.antes.scoreMultiplier, [1, 1.25, 1.5, 1.75, 2, 2.5, 3, 3.5, 4])
        XCTAssertEqual(c.round.baseTimerSec, 30)
        XCTAssertEqual(c.round.maxHands, 8)
        XCTAssertEqual(c.hints.steps.count, 8)
        XCTAssertEqual(c.upgradeSpecs.count, 17)
        XCTAssertEqual(c.colorBonuses.flush.base, 2.0)
        XCTAssertEqual(c.colorBonuses.alternating.base, 1.5)
        XCTAssertEqual(c.colorBonuses.pair.base, 1.5)
        XCTAssertEqual(c.letterValue("Q"), 10)
        XCTAssertEqual(c.lengthBonusPerLetter["8"], 22)
        XCTAssertEqual(c.anteMultiplier(1), 1.0)
        XCTAssertEqual(c.anteMultiplier(99), 4.0)
    }

    func testDictionaryLoadsEnablePlusOneLetterWordsAndSolvesFast() {
        let dict = Fixture.dictionary
        XCTAssertEqual(dict.totalWordCount, 172_826)
        for w in ["A", "I", "O", "STONE", "PLANET", "stone"] { XCTAssertTrue(dict.contains(w), w) }
        XCTAssertFalse(dict.contains("ZZZQ"))
        let hand = Fixture.cards("SR,TR,OR,NR,ER,AB,RB")
        let t0 = Date()
        let solved = dict.solveHand(hand)
        let ms = Date().timeIntervalSince(t0) * 1000
        for w in ["STONE", "A", "O", "STAR", "TONERS", "ATONERS", "SENATOR", "TREASON"] {
            XCTAssertTrue(solved.contains(w), w)
        }
        XCTAssertFalse(solved.contains("STONES"))   // only one S
        XCTAssertLessThan(ms, 200, "solver took \(ms) ms")
    }

    func testExtraOneLetterWordsAddedWhenMissing() {
        let tiny = WordDictionary.load(data: Data("cat\ntac\n".utf8), extraWords: ["A", "I", "O"])
        XCTAssertEqual(tiny.totalWordCount, 5)
        XCTAssertTrue(tiny.contains("I"))
        XCTAssertEqual(tiny.solveHand(Fixture.cards("CR,AB,TR,IB")), ["CAT", "TAC", "A", "I"])
    }

    func testNumberFormat() {
        XCTAssertEqual(NumberFormat.fmt(Int64(0)), "0")
        XCTAssertEqual(NumberFormat.fmt(Int64(9_999)), "9,999")
        XCTAssertEqual(NumberFormat.fmt(Int64(12_345)), "12.3K")
        XCTAssertEqual(NumberFormat.fmt(Int64(2_500_000)), "2.50M")
        XCTAssertEqual(NumberFormat.fmt(Int64(3_300_000_000)), "3.30B")
        XCTAssertEqual(NumberFormat.fmtMult(1.25), "×1.25")
        XCTAssertEqual(NumberFormat.fmtMult(2), "×2.0")
    }
}

final class DealerTests: XCTestCase {
    func testDeckIs52UniqueCardsAndDealHasAtLeastTwoVowels() {
        let dealer = DeckAndDealer(config: Fixture.config, rng: SeededGenerator(seed: 42))
        let deck = dealer.buildDeck()
        XCTAssertEqual(deck.count, 52)
        XCTAssertEqual(Set(deck).count, 52)
        XCTAssertEqual(deck.filter { $0.color == .red }.count, 26)
        XCTAssertEqual(deck.filter { $0.color == .black }.count, 26)
        for _ in 0..<2000 {
            let hand = dealer.dealHand()
            XCTAssertEqual(hand.count, 7)
            XCTAssertEqual(Set(hand).count, 7, "no duplicate cards")
            let vowels = hand.filter { "AEIOU".contains($0.letter) }.count
            XCTAssertGreaterThanOrEqual(vowels, 2)
        }
    }

    func testYDoesNotCountAsVowel() {
        // With only the vowel rule, a hand of consonants+Y has < 2 vowels and would be redealt.
        let hand = Fixture.cards("YR,BR,CR,DR,FR,GR,AB")
        XCTAssertEqual(hand.filter { Fixture.config.deal.vowels.contains($0.letter) }.count, 1)
    }

    func testWeightedSamplingFavorsWeight4OverWeight1() {
        let dealer = DeckAndDealer(config: Fixture.config, rng: SeededGenerator(seed: 2026))
        var counts = [Character: Int]()
        for _ in 0..<6000 { for c in dealer.dealHand() { counts[c.letter, default: 0] += 1 } }
        let w4 = Double("BCDFGH".map { counts[$0] ?? 0 }.reduce(0, +)) / 6.0
        let w1 = Double("QXZ".map { counts[$0] ?? 0 }.reduce(0, +)) / 3.0
        let ratio = w4 / w1
        XCTAssertTrue((2.6...5.5).contains(ratio), "ratio \(ratio)")
        let w3 = Double("VW".map { counts[$0] ?? 0 }.reduce(0, +)) / 2.0
        let w2 = Double("JK".map { counts[$0] ?? 0 }.reduce(0, +)) / 2.0
        XCTAssertTrue(w4 > w3 && w3 > w2 && w2 > w1, "w4=\(w4) w3=\(w3) w2=\(w2) w1=\(w1)")
    }

    func testSeededDealsAreDeterministic() {
        let a = DeckAndDealer(config: Fixture.config, rng: SeededGenerator(seed: 7)).dealHand()
        let b = DeckAndDealer(config: Fixture.config, rng: SeededGenerator(seed: 7)).dealHand()
        XCTAssertEqual(a, b)
    }
}

final class HintTests: XCTestCase {
    func testHintStepsAndFallback() {
        let engine = HintEngine(config: Fixture.config)
        let cards = Fixture.cards("SR,TR,OR,NR,ER,AB,RB")
        let hand = HandState(slotIndex: 0, cards: cards, validWords: Fixture.dictionary.solveHand(cards))

        XCTAssertTrue(engine.hints(for: hand, hintLevel: 0).isEmpty)
        let l1 = engine.hints(for: hand, hintLevel: 1)
        XCTAssertEqual(l1.count, 1)
        XCTAssertEqual(l1[0].targetLength, 4)
        XCTAssertEqual(l1[0].pattern.split(separator: " ").count, 4)
        XCTAssertEqual(l1[0].pattern.filter { $0 != "_" && $0 != " " }.count, 1)

        let l3 = engine.hints(for: hand, hintLevel: 3)
        XCTAssertEqual(l3.count, 2)  // 4-letter (idx 1,2) and 5-letter (idx 1)
        let four = l3.first { $0.targetLength == 4 }!
        let parts = four.pattern.split(separator: " ").map(String.init)
        XCTAssertTrue(parts[0] != "_" && parts[1] != "_" && parts[2] == "_" && parts[3] == "_")

        let l8 = engine.hints(for: hand, hintLevel: 8)
        XCTAssertEqual(l8.map { $0.targetLength }, [4, 5, 6, 7])
        XCTAssertEqual(l8[0].pattern.filter { $0 != "_" && $0 != " " }.count, 2)  // 4-letter: idx 1,2
        XCTAssertEqual(l8[1].pattern.filter { $0 != "_" && $0 != " " }.count, 3)  // 5-letter: idx 1,2,3
        XCTAssertEqual(l8[2].pattern.filter { $0 != "_" && $0 != " " }.count, 2)  // 6-letter: idx 1,2
        XCTAssertEqual(l8[3].pattern.filter { $0 != "_" && $0 != " " }.count, 1)  // 7-letter: idx 1
    }

    func testFallbackToLongestUnfoundWord() {
        let engine = HintEngine(config: Fixture.config)
        let tiny = HandState(slotIndex: 0, cards: Fixture.cards("AR,TB"), validWords: ["A", "AT"])
        let fb = engine.hints(for: tiny, hintLevel: 1)
        XCTAssertEqual(fb.count, 1)
        XCTAssertTrue(fb[0].isFallback)
        XCTAssertEqual(fb[0].targetLength, 2)
        XCTAssertEqual(fb[0].pattern, "A _")

        // Found words are excluded from hints.
        var partial = tiny
        partial.foundWords = [FoundWordEntry(word: "AT", score: 4, tags: [], assignedColors: [], isAuto: false)]
        let fb2 = engine.hints(for: partial, hintLevel: 1)
        XCTAssertEqual(fb2.first?.pattern, "A")
        XCTAssertEqual(fb2.first?.isFallback, true)

        var all = tiny
        all.foundWords = ["A", "AT"].map { FoundWordEntry(word: $0, score: 1, tags: [], assignedColors: [], isAuto: false) }
        XCTAssertTrue(engine.hints(for: all, hintLevel: 8).isEmpty)
    }
}
