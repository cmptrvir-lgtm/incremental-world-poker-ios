import XCTest
@testable import IWPEngine

final class GameControllerTests: XCTestCase {
    func makeController(seed: UInt64 = 123) -> GameController {
        GameController(config: Fixture.config, dictionary: Fixture.dictionary, rng: SeededGenerator(seed: seed))
    }

    func testRoundLifecycleAndSaveRoundTrip() {
        let ctrl = makeController()
        ctrl.startRound()
        XCTAssertTrue(ctrl.isRoundActive)
        XCTAssertEqual(ctrl.hands.count, 1)
        XCTAssertEqual(ctrl.hands[0].cards.count, 7)
        XCTAssertEqual(ctrl.roundTotalMs, 30_000)

        let word = ctrl.activeHand()!.validWords.sorted().first!
        guard case .accepted(let entry, _, _, _, _) = ctrl.submitWord(word) else { return XCTFail("should accept") }
        XCTAssertEqual(ctrl.state.points, ctrl.roundPoints)
        XCTAssertGreaterThan(entry.score, 0)
        if case .accepted = ctrl.submitWord(word) { XCTFail("dup must be rejected") }
        if case .accepted = ctrl.submitWord("QQQQ") { XCTFail("junk must be rejected") }

        XCTAssertNil(ctrl.tickTimer(elapsedMs: 1_000))
        XCTAssertEqual(ctrl.roundRemainingMs, 29_000)
        let summary = ctrl.tickTimer(elapsedMs: ctrl.roundTotalMs + 1_000)
        XCTAssertNotNil(summary)
        XCTAssertFalse(ctrl.isRoundActive)
        XCTAssertEqual(ctrl.state.roundNumber, 2)
        XCTAssertEqual(ctrl.state.bestRoundPoints, summary?.roundPoints)

        let json = SaveCoding.serialize(ctrl.state)
        XCTAssertEqual(SaveCoding.deserialize(json), ctrl.state)
    }

    func testClearingAHandBanksPotAndDealsAFreshHand() {
        let ctrl = makeController(seed: 99)
        ctrl.startRound()
        let first = ctrl.activeHand()!
        let before = first.dealID
        // Find every valid word, submit them all.
        var cleared = false
        var potTotal: Int64 = 0
        var handPoints: Int64 = 0
        for w in first.validWords.sorted() {
            guard case .accepted(let entry, let c, let bonus, _, _) = ctrl.submitWord(w) else { return XCTFail("reject \(w)") }
            handPoints += entry.score
            if c { cleared = true; potTotal = bonus }
        }
        XCTAssertTrue(cleared)
        XCTAssertEqual(potTotal, Int64(floor(0.25 * Double(handPoints))))
        XCTAssertEqual(ctrl.roundHandsCleared, 1)
        XCTAssertNotEqual(ctrl.activeHand()!.dealID, before)
        XCTAssertTrue(ctrl.activeHand()!.lastClearBanner?.hasPrefix("★ CLEARED") ?? false)
        XCTAssertEqual(ctrl.state.totalHandsCleared, 1)
    }

    func testBuyUpgradeGatesCostsAndRerolls() {
        let ctrl = makeController()
        var s = SaveState(); s.points = 100
        ctrl.loadSave(s)
        XCTAssertTrue(ctrl.canBuyUpgrade(.addL))           // 28
        XCTAssertFalse(ctrl.canBuyUpgrade(.mulL))          // locked until ante 2
        XCTAssertFalse(ctrl.canBuyUpgrade(.hands))         // 440
        XCTAssertTrue(ctrl.buyUpgrade(.addL))
        XCTAssertEqual(ctrl.state.points, 72)
        XCTAssertEqual(ctrl.state.upgrades.get(.addL), 1)
        XCTAssertTrue(ctrl.buyUpgrade(.addL))              // 48
        XCTAssertEqual(ctrl.state.points, 24)
        XCTAssertFalse(ctrl.buyUpgrade(.addL))             // 82 needed
        XCTAssertFalse(ctrl.canBuyUpgrade(.auto1))         // 33 needed, only 24 left
    }

    func testRerollsConsumeAndExtraRerollHook() {
        let ctrl = makeController()
        var s = SaveState(); s.upgrades = Fixture.levels([.reroll: 2, .hands: 2])
        ctrl.loadSave(s)
        ctrl.startRound()
        XCTAssertEqual(ctrl.hands.count, 3)
        XCTAssertEqual(ctrl.rerollsRemaining, 2)
        let old = ctrl.hands[1].dealID
        XCTAssertNotNil(ctrl.rerollHand(1))
        XCTAssertEqual(ctrl.rerollsRemaining, 1)
        XCTAssertNotEqual(ctrl.hands[1].dealID, old)
        XCTAssertEqual(ctrl.activeHandIndex, 1)
        XCTAssertNotNil(ctrl.rerollHand(0))
        XCTAssertNil(ctrl.rerollHand(2))   // out of rerolls
        ctrl.grantExtraRerolls(1)
        XCTAssertEqual(ctrl.rerollsRemaining, 1)
        XCTAssertNotNil(ctrl.rerollHand(2))
        XCTAssertEqual(ctrl.rerollsRemaining, 0)
    }

    func testAutoWordsScoreBestWordsPerLengthAndCountInRound() {
        let ctrl = makeController(seed: 5)
        var s = SaveState(); s.upgrades = Fixture.levels([.auto1: 3, .auto2: 2, .auto3: 1, .auto4: 1])
        ctrl.loadSave(s)
        let autos = ctrl.startRound()
        XCTAssertGreaterThan(autos.count, 0)
        XCTAssertTrue(autos.allSatisfy { $0.isAuto && (1...4).contains($0.word.count) })
        XCTAssertEqual(ctrl.roundAutoWordsFound, autos.count)
        XCTAssertEqual(ctrl.state.points, autos.map { $0.score }.reduce(0, +) + ctrl.roundClearBonusTotal)
        // Hand never ends with auto words alone covering everything unless auto-cleared (new hand).
        if let h = ctrl.activeHand() { XCTAssertFalse(h.isCleared) }
    }

    func testAutoWordPicksHighestScoringCandidate() {
        let ctrl = makeController(seed: 11)
        var s = SaveState(); s.upgrades = Fixture.levels([.auto2: 1])
        ctrl.loadSave(s)
        ctrl.startRound()
        let h = ctrl.hands[0]
        let autos = h.foundWords.filter { $0.isAuto && $0.word.count == 2 }
        XCTAssertEqual(autos.count, h.validWords.contains { $0.count == 2 } ? 1 : 0)
        if let a = autos.first {
            let best = h.validWords.filter { $0.count == 2 }.map {
                ctrl.scoring.scoreWord($0, hand: h.cards, upgrades: ctrl.state.upgrades, ante: 1, prestigeChips: 0).score
            }.max()!
            XCTAssertEqual(a.score, best)
        }
    }

    func testPrestigeResetsRunButKeepsChipsAndRecords() {
        let ctrl = makeController()
        var s = SaveState()
        s.points = 5; s.lifetimePointsThisRun = 3_600_000_000; s.totalLifetimePoints = 4_000_000_000
        s.ante = 9; s.roundNumber = 40; s.bestRoundPoints = 777; s.totalWordsFound = 1000
        s.totalHandsCleared = 50; s.upgrades = Fixture.levels([.addL: 10])
        ctrl.loadSave(s)
        XCTAssertTrue(ctrl.canPrestigeNow())
        XCTAssertEqual(ctrl.pendingPrestigeChips(), 6)
        XCTAssertEqual(ctrl.performPrestige(), 6)
        let n = ctrl.state
        XCTAssertEqual(n.points, 0); XCTAssertEqual(n.ante, 1); XCTAssertEqual(n.roundNumber, 1)
        XCTAssertEqual(n.lifetimePointsThisRun, 0)
        XCTAssertEqual(n.prestigeChips, 6); XCTAssertEqual(n.prestigeCount, 1)
        XCTAssertEqual(n.totalLifetimePoints, 4_000_000_000)
        XCTAssertEqual(n.bestRoundPoints, 777); XCTAssertEqual(n.totalWordsFound, 1000)
        XCTAssertEqual(n.upgrades, .zero())
        XCTAssertFalse(ctrl.canPrestigeNow())
        // expL/expN now unlocked
        XCTAssertTrue(ctrl.scoring.isUpgradeUnlocked(.expL, ante: 1, prestigeCount: n.prestigeCount))
        XCTAssertEqual(ctrl.performPrestige(), 0)
    }

    func testAnteAdvancesFromLifetimePointsAndTimerGrows() {
        let ctrl = makeController()
        ctrl.startRound()
        ctrl.grantBonusPoints(1_650)
        XCTAssertEqual(ctrl.state.ante, 2)
        XCTAssertEqual(ctrl.state.points, 1_650)
        XCTAssertEqual(ctrl.roundPoints, 1_650)
        let s = ctrl.finishRound()
        XCTAssertTrue(s.anteAdvanced)
        ctrl.startRound()
        XCTAssertEqual(ctrl.roundTotalMs, 35_000)  // 30 + 5*(2-1)
    }

    func testScoreMultiplierHookAffectsWordScoresOnly() {
        let a = makeController(seed: 321)
        let b = makeController(seed: 321)
        b.scoreMultiplier = 1.5
        a.startRound(); b.startRound()
        XCTAssertEqual(a.hands[0].cards, b.hands[0].cards)
        let cards = a.hands[0].cards
        let w = a.hands[0].validWords.sorted().last!
        guard case .accepted(let ea, _, _, _, _) = a.submitWord(w),
              case .accepted(let eb, _, _, _, _) = b.submitWord(w) else { return XCTFail() }
        let expected = Fixture.scoring.scoreWord(w, hand: cards, upgrades: .zero(), ante: 1,
                                                 prestigeChips: 0, extraMultiplier: 1.5).score
        XCTAssertEqual(eb.score, expected)
        XCTAssertGreaterThanOrEqual(eb.score, ea.score)
        XCTAssertEqual(b.state.points, eb.score)
    }

    func testUserDefaultsSaveStoreRoundTripAndTolerantDecode() {
        let suite = UserDefaults(suiteName: "iwp.tests.\(UUID().uuidString)")!
        let store = UserDefaultsSaveStore(defaults: suite, key: "k")
        XCTAssertNil(store.load())
        var s = SaveState(); s.points = 42; s.prestigeChips = 3; s.upgrades = Fixture.levels([.expN: 2, .timer: 4])
        store.save(s)
        XCTAssertEqual(store.load(), s)
        store.clear()
        XCTAssertNil(store.load())
        // Missing fields / unknown upgrade keys do not break loading.
        let partial = SaveCoding.deserialize("{\"points\": 9, \"upgrades\": {\"timer\": 3, \"bogus\": 1}}")
        XCTAssertEqual(partial?.points, 9)
        XCTAssertEqual(partial?.upgrades.get(.timer), 3)
        XCTAssertEqual(partial?.ante, 1)
    }

    func testResetSave() {
        let ctrl = makeController()
        var s = SaveState(); s.points = 10; s.prestigeChips = 4
        ctrl.loadSave(s)
        ctrl.resetSave()
        XCTAssertEqual(ctrl.state, SaveState())
    }
}
