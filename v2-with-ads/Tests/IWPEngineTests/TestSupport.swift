import Foundation
import XCTest
@testable import IWPEngine

enum Fixture {
    /// The app bundles these exact files, so tests load them from the app's Resources folder.
    static let resources: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("IncrementalWordPoker/Resources")

    static let config: BalanceConfig = {
        try! BalanceConfig.load(url: resources.appendingPathComponent("balance.json"))
    }()

    static let dictionary: WordDictionary = {
        try! WordDictionary.load(url: resources.appendingPathComponent("wordlist.txt"),
                                 extraWords: config.dictionary.extraOneLetterWords)
    }()

    static let scoring = ScoringEngine(config: config)

    static func cards(_ spec: String) -> [Card] {
        spec.split(separator: ",").map { tok in
            let t = tok.trimmingCharacters(in: .whitespaces)
            return Card(letter: t.first!, color: CardColor(code: String(t.last!)))
        }
    }

    static func levels(_ pairs: [UpgradeKey: Int]) -> UpgradeLevels { UpgradeLevels(pairs) }
}
