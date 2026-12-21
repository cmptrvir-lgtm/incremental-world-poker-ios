import XCTest
@testable import IWPEngine

final class ScoringTests: XCTestCase {
    let scoring = Fixture.scoring
    let noUp = UpgradeLevels.zero()

    func testGoldenScoresFromSpec() {
        let hand = Fixture.cards("CR,AR,TB,SB,OR,NR,EB,PR,LB")
        XCTAssertEqual(scoring.scoreWord("A", hand: hand, upgrades: noUp, ante: 1, prestigeChips: 0).score, 2)
        XCTAssertEqual(scoring.scoreWord("AT", hand: hand, upgrades: noUp, ante: 1, prestigeChips: 0).score, 4)
        XCTAssertEqual(scoring.scoreWord("CAT", hand: Fixture.cards("CR,AR,TB"), upgrades: noUp, ante: 1, prestigeChips: 0).score, 11)
        XCTAssertEqual(scoring.scoreWord("STAR", hand: Fixture.cards("SR,TR,AB,RB"), upgrades: noUp, ante: 1, prestigeChips: 0).score, 20)
        XCTAssertEqual(scoring.scoreWord("STONE", hand: Fixture.cards("SR,TR,OB,NB,ER"), upgrades: noUp, ante: 1, prestigeChips: 0).score, 40)
        XCTAssertEqual(scoring.scoreWord("PLANET", hand: Fixture.cards("PR,LR,AB,NB,ER,TR"), upgrades: noUp, ante: 1, prestigeChips: 0).score, 74)
    }

    func testFlushAlternatingPairAndTwoLetterRule() {
        let flush = scoring.scoreWord("CAT", hand: Fixture.cards("CR,AR,TR"), upgrades: noUp, ante: 1, prestigeChips: 0)
        XCTAssertTrue(flush.colorBonus.isFlush)
        XCTAssertEqual(flush.colorBonus.multiplier, 2.0, accuracy: 1e-9)
        XCTAssertEqual(flush.score, 22)

        let two = scoring.scoreWord("AT", hand: Fixture.cards("AR,TR"), upgrades: noUp, ante: 1, prestigeChips: 0)
        XCTAssertFalse(two.colorBonus.isFlush)
        XCTAssertEqual(two.colorBonus.multiplier, 1.0, accuracy: 1e-9)
        XCTAssertEqual(two.score, 4)

        let alt = scoring.scoreWord("CAT", hand: Fixture.cards("CR,AB,TR"), upgrades: noUp, ante: 1, prestigeChips: 0)
        XCTAssertTrue(alt.colorBonus.isAlternating)
        XCTAssertEqual(alt.colorBonus.multiplier, 1.5, accuracy: 1e-9)
        XCTAssertEqual(alt.score, 16)

        // Auto-picks the best colour assignment (Flush beats the mixed pick).
        let best = scoring.bestColorAssignment(word: "CAT", hand: Fixture.cards("CB,CR,AR,TR"), upgrades: noUp)
        XCTAssertTrue(best.isFlush)
        XCTAssertEqual(best.multiplier, 2.0, accuracy: 1e-9)

        // NOON: Alternating 1.5 x Pair 1.5 stack = 2.25
        let noon = scoring.bestColorAssignment(word: "NOON", hand: Fixture.cards("NR,NB,OR,OB"), upgrades: noUp)
        XCTAssertTrue(noon.isAlternating)
        XCTAssertTrue(noon.isPair)
        XCTAssertEqual(noon.multiplier, 2.25, accuracy: 1e-9)

        // Pair alone on a 2-letter word still counts (AA with both colours).
        let aa = scoring.bestColorAssignment(word: "AA", hand: Fixture.cards("AR,AB"), upgrades: noUp)
        XCTAssertTrue(aa.isPair)
        XCTAssertEqual(aa.multiplier, 1.5, accuracy: 1e-9)

        // Flush + Pair stack: ADDED needs repeats; use "LEVEL"-style check with EE red/black not flush.
        let upgraded = scoring.bestColorAssignment(word: "CAT", hand: Fixture.cards("CR,AR,TR"),
                                                   upgrades: Fixture.levels([.flushUp: 4]))
        XCTAssertEqual(upgraded.multiplier, 3.0, accuracy: 1e-9) // 2 + 0.25*4
        let altUp = scoring.bestColorAssignment(word: "CAT", hand: Fixture.cards("CR,AB,TR"),
                                                upgrades: Fixture.levels([.altUp: 2]))
        XCTAssertEqual(altUp.multiplier, 1.8, accuracy: 1e-9) // 1.5 + 0.15*2
    }

    func testFullFormulaWithUpgradesSoftExpAnteAndPrestige() {
        let up = Fixture.levels([.addL: 2, .addLen: 1, .mulL: 4, .mulLen: 2, .flushUp: 2, .expL: 5, .expN: 2])
        let res = scoring.scoreWord("CAT", hand: Fixture.cards("CR,AR,TR"), upgrades: up, ante: 3, prestigeChips: 4)
        // letter: (3+1+1 + 2*1*3) = 11 ; * (1+0.25*4)=2 -> 22 ; ^1.25
        // length: (2 + 1) * 3 = 9 ; * (1+0.25*2)=1.5 -> 13.5 ; ^1.10
        let expected = Int64(floor((pow(22.0, 1.25) + pow(13.5, 1.10)) * 2.5 * 1.5 * 2.0))
        XCTAssertEqual(res.score, expected)
        XCTAssertEqual(res.anteMultiplier, 1.5, accuracy: 1e-9)
        XCTAssertEqual(res.prestigeMultiplier, 2.0, accuracy: 1e-9)
    }

    func testSoftExponentCapsAt125() {
        let up = Fixture.levels([.expL: 5, .expN: 5, .addL: 3])
        let r5 = scoring.scoreWord("A", hand: Fixture.cards("AR"), upgrades: up, ante: 1, prestigeChips: 0)
        // Only 5 levels exist, but force beyond the cap to verify min(cap, ...)
        let over = scoring.scoreWord("A", hand: Fixture.cards("AR"), upgrades: Fixture.levels([.expL: 9, .expN: 9, .addL: 3]),
                                     ante: 1, prestigeChips: 0)
        XCTAssertEqual(r5.score, over.score)
    }

    func testFinalScoreIsRoundedDown() {
        // CAT flush at ante 2 (x1.25): (3+1+1)=5 ... letter 5, length 6 => 11 * 2 * 1.25 = 27.5 -> 27
        let r = scoring.scoreWord("CAT", hand: Fixture.cards("CR,AR,TR"), upgrades: noUp, ante: 2, prestigeChips: 0)
        XCTAssertEqual(r.score, 27)
    }

    func testExtraMultiplierHook() {
        let base = scoring.scoreWord("CAT", hand: Fixture.cards("CR,AR,TR"), upgrades: noUp, ante: 1, prestigeChips: 0)
        let boosted = scoring.scoreWord("CAT", hand: Fixture.cards("CR,AR,TR"), upgrades: noUp, ante: 1,
                                        prestigeChips: 0, extraMultiplier: 1.5)
        XCTAssertEqual(base.score, 22)
        XCTAssertEqual(boosted.score, 33)
    }

    func testTimerCostsUnlocksAntesAndPrestige() {
        for (lvl, expected) in [30, 31, 33, 36, 40].enumerated() {
            let u = Fixture.levels([.timer: lvl])
            XCTAssertEqual(scoring.timerSeconds(upgrades: u, ante: 1), expected)
            XCTAssertEqual(scoring.timerSeconds(upgrades: u, ante: 3), expected + 10)
        }
        XCTAssertEqual(scoring.upgradeCost(.hands, level: 0), 440)
        XCTAssertEqual(scoring.upgradeCost(.hands, level: 1), 2200)
        XCTAssertEqual(scoring.upgradeCost(.hands, level: 6), 6_600_000)
        XCTAssertNil(scoring.upgradeCost(.hands, level: 7))
        XCTAssertEqual(scoring.upgradeCost(.auto1, level: 0), 33)
        XCTAssertEqual(scoring.upgradeCost(.auto1, level: 2), 660)
        XCTAssertEqual(scoring.upgradeCost(.addL, level: 0), 28)
        XCTAssertEqual(scoring.upgradeCost(.addL, level: 1), 48)  // round(28*1.7)=47.6
        XCTAssertEqual(scoring.upgradeCost(.timer, level: 0), 44)

        XCTAssertFalse(scoring.isUpgradeUnlocked(.mulL, ante: 1, prestigeCount: 0))
        XCTAssertTrue(scoring.isUpgradeUnlocked(.mulL, ante: 2, prestigeCount: 0))
        XCTAssertFalse(scoring.isUpgradeUnlocked(.mulLen, ante: 2, prestigeCount: 0))
        XCTAssertTrue(scoring.isUpgradeUnlocked(.auto3, ante: 3, prestigeCount: 0))
        XCTAssertFalse(scoring.isUpgradeUnlocked(.auto4, ante: 4, prestigeCount: 0))
        XCTAssertTrue(scoring.isUpgradeUnlocked(.auto4, ante: 5, prestigeCount: 0))
        XCTAssertFalse(scoring.isUpgradeUnlocked(.expL, ante: 9, prestigeCount: 0))
        XCTAssertTrue(scoring.isUpgradeUnlocked(.expL, ante: 1, prestigeCount: 1))
        XCTAssertTrue(scoring.isUpgradeUnlocked(.expN, ante: 1, prestigeCount: 1))
        XCTAssertEqual(scoring.unlockRequirementText(.expL, ante: 1, prestigeCount: 0), "Prestige 1")
        XCTAssertEqual(scoring.unlockRequirementText(.auto3, ante: 1, prestigeCount: 0), "Ante 3")

        XCTAssertEqual(scoring.anteForLifetimePoints(0), 1)
        XCTAssertEqual(scoring.anteForLifetimePoints(1_649), 1)
        XCTAssertEqual(scoring.anteForLifetimePoints(1_650), 2)
        XCTAssertEqual(scoring.anteForLifetimePoints(440_000_000), 8)
        XCTAssertEqual(scoring.anteForLifetimePoints(3_299_999_999), 8)
        XCTAssertEqual(scoring.anteForLifetimePoints(3_300_000_000), 9)

        XCTAssertFalse(scoring.canPrestige(ante: 8, lifetimePointsThisRun: 3_299_999_999))
        XCTAssertTrue(scoring.canPrestige(ante: 9, lifetimePointsThisRun: 3_600_000_000))
        XCTAssertEqual(scoring.prestigeChipsForRun(3_600_000_000), 6)
        XCTAssertEqual(scoring.prestigeMultiplier(6), 2.5, accuracy: 1e-9)

        XCTAssertEqual(scoring.clearBonus(handPoints: 100, upgrades: noUp), 25)
        XCTAssertEqual(scoring.clearBonus(handPoints: 100, upgrades: Fixture.levels([.pot: 2])), 50)
        XCTAssertEqual(scoring.handsCount(upgrades: noUp), 1)
        XCTAssertEqual(scoring.handsCount(upgrades: Fixture.levels([.hands: 7])), 8)
        XCTAssertEqual(scoring.handsCount(upgrades: Fixture.levels([.hands: 99])), 8)
    }

    func testAllSeventeenUpgradeTracksMatchCostFormulaAndMaxLevels() {
        let cfg = Fixture.config
        XCTAssertEqual(UpgradeKey.allCases.count, 17)
        for key in UpgradeKey.allCases {
            let spec = cfg.spec(key)
            XCTAssertNotNil(spec, "missing spec for \(key)")
            guard let spec else { continue }
            for lvl in 0..<spec.maxLevel {
                let got = scoring.upgradeCost(key, level: lvl)
                if let list = spec.costs, !list.isEmpty {
                    XCTAssertEqual(got, list[min(lvl, list.count - 1)], "\(key) L\(lvl)")
                } else {
                    let want = Int64((spec.costBase! * pow(spec.costGrowth!, Double(lvl))).rounded())
                    XCTAssertEqual(got, want, "\(key) L\(lvl)")
                }
            }
            XCTAssertNil(scoring.upgradeCost(key, level: spec.maxLevel), "\(key) maxed")
        }
        XCTAssertEqual(cfg.spec(.timer)?.maxLevel, 15)
        XCTAssertEqual(cfg.spec(.addL)?.maxLevel, 60)
        XCTAssertEqual(cfg.spec(.mulL)?.maxLevel, 40)
        XCTAssertEqual(cfg.spec(.reroll)?.maxLevel, 8)
        XCTAssertEqual(cfg.spec(.auto1)?.maxLevel, 3)
        XCTAssertEqual(cfg.spec(.hint)?.maxLevel, 8)
        XCTAssertEqual(cfg.spec(.pot)?.maxLevel, 20)
        XCTAssertEqual(cfg.spec(.expL)?.maxLevel, 5)
    }
}
