import Foundation

public final class ScoringEngine {
    public let config: BalanceConfig

    public init(config: BalanceConfig) { self.config = config }

    public func canFormWord(_ word: String, hand: [Card]) -> Bool {
        let upper = word.uppercased()
        if upper.isEmpty { return false }
        var counts = [Int](repeating: 0, count: 26)
        for card in hand { if let i = card.letterIndex { counts[i] += 1 } }
        for ch in upper {
            guard let a = ch.asciiValue, a >= 65, a <= 90 else { return false }
            let i = Int(a - 65)
            if counts[i] <= 0 { return false }
            counts[i] -= 1
        }
        return true
    }

    /// Tries every way of mapping the word's letters onto distinct hand cards and keeps the best
    /// colour multiplier (Flush 2× / Alternating 1.5× for words of 3+ letters, Pair 1.5× stacking).
    public func bestColorAssignment(word: String, hand: [Card], upgrades: UpgradeLevels) -> ColorBonusResult {
        let target = Array(word.uppercased())
        let n = target.count
        var used = [Bool](repeating: false, count: hand.count)
        var current = [Card]()
        var best: ColorBonusResult? = nil
        let cb = config.colorBonuses

        func evaluate(_ chosen: [Card]) {
            var mult = 1.0
            var isFlush = false, isAlt = false
            var tags = [String]()

            if n >= cb.minLengthForFlushOrAlternating {
                let first = chosen[0].color
                let allSame = chosen.allSatisfy { $0.color == first }
                let allAlt = (1..<n).allSatisfy { chosen[$0].color != chosen[$0 - 1].color }
                if allSame {
                    isFlush = true
                    mult *= cb.flush.base + cb.flush.perUpgradeLevel * Double(upgrades.get(.flushUp))
                    tags.append("Flush")
                } else if allAlt {
                    isAlt = true
                    mult *= cb.alternating.base + cb.alternating.perUpgradeLevel * Double(upgrades.get(.altUp))
                    tags.append("Alternating")
                }
            }

            var isPair = false
            outer: for i in 0..<n {
                for j in (i + 1)..<max(i + 1, n) {
                    if chosen[i].letter == chosen[j].letter && chosen[i].color != chosen[j].color {
                        isPair = true
                        break outer
                    }
                }
            }
            if isPair && (cb.pair.stacksWithFlushOrAlternating || (!isFlush && !isAlt)) {
                mult *= cb.pair.base
                tags.append("Pair")
            }

            if best == nil || mult > best!.multiplier {
                best = ColorBonusResult(multiplier: mult, isFlush: isFlush, isAlternating: isAlt,
                                        isPair: isPair, tags: tags, assignedCards: chosen)
            }
        }

        func dfs(_ pos: Int) {
            if pos == n { evaluate(current); return }
            let letter = target[pos]
            for i in hand.indices where !used[i] && hand[i].letter == letter {
                used[i] = true
                current.append(hand[i])
                dfs(pos + 1)
                current.removeLast()
                used[i] = false
            }
        }

        if n > 0 { dfs(0) }
        return best ?? ColorBonusResult(multiplier: 1.0, isFlush: false, isAlternating: false,
                                        isPair: false, tags: [], assignedCards: [])
    }

    /// Exact scoring formula:
    /// letterPart = (Σ letterValue + addL·1·n) · (1 + 0.25·mulL)   [^ (1 + 0.05·expL), cap 1.25]
    /// lengthPart = (lengthBonus(n) + addLen·1) · n · (1 + 0.25·mulLen)   [^ (1 + 0.05·expN), cap 1.25]
    /// score = floor((letterPart + lengthPart) · colour · ante · prestige · extra)
    /// `extraMultiplier` is an external hook (1.0 in the ad-free game; used by the v2 Score Boost).
    public func scoreWord(_ word: String, hand: [Card], upgrades: UpgradeLevels, ante: Int,
                          prestigeChips: Int64, extraMultiplier: Double = 1.0) -> WordScoreResult {
        let upper = word.uppercased()
        let n = upper.count
        let sc = config.scoring
        let letterSum = Double(upper.reduce(0) { $0 + config.letterValue($1) })

        var letterPart = (letterSum + Double(upgrades.get(.addL)) * sc.addPerLetterPerLevel * Double(n))
            * (1.0 + sc.multPerLetterPerLevel * Double(upgrades.get(.mulL)))

        let maxLenKey = config.lengthBonusPerLetter.keys.compactMap { Int($0) }.max() ?? 8
        let lenBonus = Double(config.lengthBonusPerLetter[String(min(n, maxLenKey))] ?? 1)
        var lengthPart = (lenBonus + Double(upgrades.get(.addLen)) * sc.addPerLengthPerLevel)
            * Double(n) * (1.0 + sc.multPerLengthPerLevel * Double(upgrades.get(.mulLen)))

        if sc.exponentialMode == "soft" {
            let expL = upgrades.get(.expL)
            if expL > 0 {
                letterPart = pow(letterPart, min(sc.softExponentCap, 1.0 + sc.softExponentStep * Double(expL)))
            }
            let expN = upgrades.get(.expN)
            if expN > 0 {
                lengthPart = pow(lengthPart, min(sc.softExponentCap, 1.0 + sc.softExponentStep * Double(expN)))
            }
        }

        let color = bestColorAssignment(word: upper, hand: hand, upgrades: upgrades)
        let anteMult = config.anteMultiplier(ante)
        let prestigeMult = prestigeMultiplier(prestigeChips)

        let raw = (letterPart + lengthPart) * color.multiplier * anteMult * prestigeMult * extraMultiplier
        let final: Int64 = sc.roundDownFinalWordScore ? Int64(floor(raw)) : Int64(raw.rounded())

        return WordScoreResult(word: upper, score: final, letterPart: letterPart, lengthPart: lengthPart,
                               colorBonus: color, anteMultiplier: anteMult, prestigeMultiplier: prestigeMult,
                               extraMultiplier: extraMultiplier)
    }

    public func prestigeMultiplier(_ chips: Int64) -> Double {
        1.0 + Double(chips) * config.prestige.bonusPerChip
    }

    public func clearBonus(handPoints: Int64, upgrades: UpgradeLevels) -> Int64 {
        let raw = config.clearBonus.fractionOfHandPoints
            * (1.0 + config.clearBonus.potUpgradeBonusPerLevel * Double(upgrades.get(.pot)))
            * Double(handPoints)
        return Int64(floor(raw))
    }

    public func clearBonusPercent(upgrades: UpgradeLevels) -> Double {
        config.clearBonus.fractionOfHandPoints
            * (1.0 + config.clearBonus.potUpgradeBonusPerLevel * Double(upgrades.get(.pot))) * 100.0
    }

    /// 30s + (level k adds k seconds => k(k+1)/2 total) + 5s per ante beyond the first.
    public func timerSeconds(upgrades: UpgradeLevels, ante: Int) -> Int {
        let k = upgrades.get(.timer)
        return config.round.baseTimerSec + (k * (k + 1)) / 2 + config.round.anteBonusSecPerAnte * (ante - 1)
    }

    public func handsCount(upgrades: UpgradeLevels) -> Int {
        min(config.round.startHands + upgrades.get(.hands), config.round.maxHands)
    }

    /// cost(level) = round(costBase · costGrowth^level), or the explicit per-level list. nil when maxed.
    public func upgradeCost(_ key: UpgradeKey, level: Int) -> Int64? {
        guard let spec = config.spec(key), level < spec.maxLevel else { return nil }
        if let list = spec.costs, !list.isEmpty {
            return list[min(level, list.count - 1)]
        }
        guard let base = spec.costBase else { return nil }
        return Int64((base * pow(spec.costGrowth ?? 1.0, Double(level))).rounded())
    }

    public func isUpgradeUnlocked(_ key: UpgradeKey, ante: Int, prestigeCount: Int) -> Bool {
        guard let spec = config.spec(key) else { return false }
        return ante >= spec.unlockAnte && prestigeCount >= spec.unlockAfterPrestige
    }

    public func unlockRequirementText(_ key: UpgradeKey, ante: Int, prestigeCount: Int) -> String? {
        guard let spec = config.spec(key) else { return nil }
        if prestigeCount < spec.unlockAfterPrestige { return "Prestige \(spec.unlockAfterPrestige)" }
        if ante < spec.unlockAnte { return "Ante \(spec.unlockAnte)" }
        return nil
    }

    public func anteForLifetimePoints(_ lifetime: Int64) -> Int {
        var ante = 1
        for target in config.antes.cumulativeTargets {
            if lifetime >= target { ante += 1 } else { break }
        }
        return ante
    }

    /// floor(sqrt(lifetimePointsThisRun / 1e8))
    public func prestigeChipsForRun(_ lifetime: Int64) -> Int64 {
        if lifetime <= 0 { return 0 }
        return Int64(floor((Double(lifetime) / 1e8).squareRoot()))
    }

    public func canPrestige(ante: Int, lifetimePointsThisRun: Int64) -> Bool {
        ante > config.prestige.unlockAfterAnte && prestigeChipsForRun(lifetimePointsThisRun) > 0
    }
}
