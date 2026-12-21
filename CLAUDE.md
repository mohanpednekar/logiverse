# Puzzle Universe: notes for contributors and coding agents

Procedurally generated logic puzzles for iOS (SwiftUI app in `ios/`, platform-neutral engine in `PuzzleCore/`). The README covers architecture, building and the TestFlight flow.

## Standing rules

### Haptics grow with the game

Haptics are designed once, in a shared vocabulary, and must keep up as gameplay changes. Read [HAPTICS.md](HAPTICS.md) before touching any interaction.

- **Every new or changed interaction gets a haptic decision.** Pick an event from `HapticEvent` (`PuzzleCore/Sources/PuzzleCore/Haptics.swift`), or extend the vocabulary when nothing fits. "No haptic" is a valid decision for navigation, scrolling and anything the player didn't touch, but it should be deliberate.
- **Never call a platform haptic API directly.** No `UIFeedbackGenerator`, Core Haptics or `.sensoryFeedback` outside `ios/PuzzleUniverse/Haptics/`. Call `haptics.play(.event)` from `GameModel` or `Haptics.shared.play(.event)` from a view action. When one action produces several events, use `play(strongestOf:)`.
- **Revisit the vocabulary when gameplay changes.** New puzzle types, modes, rewards, unlocks, shops or streak mechanics: check that each moment's tier still fits how often it happens, wire up the reserved events (`unlock`, `reward`) rather than inventing near-duplicates, and keep the *Status* column in HAPTICS.md accurate.
- **Keep it tested.** Add expected events to `ios/PuzzleUniverseTests/GameHapticsTests.swift`. `tools/haptics.test.mjs` runs in CI and fails on direct API calls or an out-of-date HAPTICS.md.
- **The Android port maps the same events**, using the table in HAPTICS.md.

### Shipping

Merging to `main` ships to internal TestFlight only. Nothing in this repository submits to the App Store; production releases are a manual decision by the owner.
