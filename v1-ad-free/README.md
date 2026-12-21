# Incremental Word Poker — iOS (v1, ad-free)

Native SwiftUI port of **Incremental Word Poker (IWP)** using the **v2 `0.2-proposed` balance**
(`balance.json` is byte-identical to the one the Android and Windows builds ship).
Dark emerald felt + gold theme, 52-card Red/Black letter deck, 1-8 hands, auto-words, hints, antes and prestige.

* iOS 16+ (iPhone and iPad), Swift 5 language mode, **Xcode 16 or newer** (CI uses `macos-15`)
* No third-party dependencies, no network, no ads (the ad-enabled update lives in `../v2-with-ads`)

## Open and run (macOS + Xcode required)

1. Unzip and open `IncrementalWordPoker.xcodeproj` in Xcode.
2. Xcode resolves the local Swift package `IWPEngine` (this folder's `Package.swift`) automatically.
3. Select the **IncrementalWordPoker** scheme and an iPhone simulator, press **Run** (⌘R).
4. For a real device / TestFlight: select the target → *Signing & Capabilities* → pick your Team
   (bundle id `com.brandon.incrementalwordpoker`; change it if it is taken), then *Product → Archive*.

Regenerating the project (optional): `project.yml` is an [XcodeGen](https://github.com/yonaskolb/XcodeGen) spec —
`brew install xcodegen && xcodegen generate` recreates `IncrementalWordPoker.xcodeproj`.

## Layout

| Path | What |
| --- | --- |
| `Sources/IWPEngine` | Pure-Foundation game core: deck/dealer, dictionary + anagram solver, scoring, hints, 17 upgrade tracks, antes, prestige, save/load |
| `Tests/IWPEngineTests` | 29 XCTests (golden scores, colour bonuses, costs, antes, prestige, hints, dealer distribution, controller flow, save round-trip) |
| `IncrementalWordPoker` | SwiftUI app: store, views, assets, `Info.plist` |
| `IncrementalWordPoker/Resources` | `balance.json` (0.2-proposed) and `wordlist.txt` (ENABLE + A, I, O — 172,826 words) bundled into the app |
| `../.github/workflows/ios-build.yml` | Repo-root CI on `macos-15`: `swift test`, unsigned device build, sideloadable IPA |

## Run the engine tests (macOS or Linux with Swift 5.9+)

```
swift test
```

## Rules implemented (100% parity with `balance.json`)

* **Deck / deal** — 52 cards (A–Z × Red/Black). Weighted sampling without replacement: weight 4 for most letters, 3 for V/W, 2 for J/K, 1 for Q/X/Z.
  7-card hands need ≥ 2 vowels (A/E/I/O/U; **Y does not count**), whole-hand redeal up to 20 times.
* **Words** — ENABLE list plus A, I, O. A prefix/anagram solver finds every valid word per hand; clearing a hand banks the Pot bonus and deals a new hand; Auto 1–4 letter upgrades score the best words of each length on every deal.
* **Scoring** — `letterPart = (Σ letter values + addL·n)·(1 + 0.25·mulL)`, `lengthPart = (lengthBonus(n) + addLen)·n·(1 + 0.25·mulLen)`,
  soft exponents (^1 + 0.05·level, cap ^1.25) after the first Prestige, then × colour bonus × ante multiplier × prestige multiplier, rounded **down**.
  Colour bonuses auto-pick the best card assignment: **Flush 2×** and **Alternating 1.5×** (3+ letters, upgradable), **Pair 1.5×** (same letter in both colours; stacks).
* **Round** — timer `30 s + k(k+1)/2 s (Timer level k) + 5 s per ante above 1`, hands 1→8, rerolls, 8-step progressive hints with longest-word fallback.
* **Economy** — 17 upgrade tracks with `round(costBase · costGrowth^level)` / explicit cost lists, ante unlocks (Antes 2/3/5), Antes 1–9, Prestige Chips = ⌊√(run points / 1e8)⌋ at Ante 9, which unlock `expL`/`expN`.
* **Save** — JSON in `UserDefaults` (key `iwp.save.v1`), Reset in Settings, Prestige keeps chips/records.

## Notes

* The sandbox this was authored on is Linux, so the engine was compiled and unit-tested there with Swift 6.0.3, but the SwiftUI layer
  (and the `.xcodeproj`) could only be syntax-checked, not built. The first Xcode build is the real test — if the compiler complains
  about anything, send the error text back and it is a quick fix.
* Game logic is mirrored from the Android build (`GameController`, `ScoringEngine`, `HintEngine`, `DeckAndDealer`, `WordDictionary`) and
  re-verified against the same golden values.
