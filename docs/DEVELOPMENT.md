# Logiverse development

## Engine and architecture

- `PuzzleCore` is platform-neutral Swift, built and tested on Linux. All generated puzzles pass `PuzzleValidator` before being returned to the player. `SeededRandom` uses SplitMix64; golden tests pin its output. Generator versions and saved puzzle IDs must stay stable.
- Grid puzzles use type-specific validators and solvers. Easier tiers use human-style deductions; puzzles such as mazes and shape fitting have structural validation. Move puzzles may have many winning paths; validation proves that at least one legal solution reaches the goal.
- `GameSession` is a pure value type that owns puzzle entries, notes, undo, hints and completion. The SwiftUI `GameModel` connects it to player input and `ProgressStore`, which persists the current native save. Canonical online sync is being developed separately and is not enabled yet.
- Native haptics and sound have shared semantic events. See [HAPTICS.md](../HAPTICS.md) and [SOUND.md](../SOUND.md) before changing interaction feedback.
- The browser preview uses the real engine compiled to WASM. Its capabilities and reproducible build are described in [web/README.md](../web/README.md). An Android port is planned, not implemented.

## Add or change puzzle content

Every new puzzle or pack needs a clearance entry in [puzzle-clearance.md](puzzle-clearance.md) before it ships. Names, rules, histories, art and seed-generated boards must follow the project clearance rules.

World collections are data in `PuzzleCore/Sources/PuzzleCore/Resources/packs.json`. Add an immutable pack ID, name, region, origin, history blurb and a curve of stages (puzzle kind, difficulty, count and optional supported size). Seeds derive from pack ID and level number or can be pinned explicitly. `PackTests` generates and validates every pack level.

A new puzzle type also needs a generator, solver/validator and board UI, plus the relevant tests and haptic decision. Never rename a shipped ID or change the generator version for an existing seed. See [CLAUDE.md](../CLAUDE.md) for project-specific rules.

## Test and build

```sh
swift test --package-path PuzzleCore
node --test tools/*.test.mjs
cd ios && xcodegen generate
```

Open `ios/PuzzleUniverse.xcodeproj` from the repository root. Run the native app and the bundled `PuzzleCore` tests in Xcode. iOS minimum 17.0; watchOS minimum 10.0. Do not commit the generated Xcode project.

## TestFlight and release

Logiverse follows the shared [GitHub workflows](https://github.com/mohanpednekar/.github), including the global serial macOS queue:

- PRs open as drafts. Linux engine/script, security and web checks plus exact-head adversarial review must pass before normal protected merging. PRs never allocate macOS runners.
- **Dev:** exact-commit checks pass, then the shared queue archives, verifies the embedded Watch app, uploads and confirms internal distribution.
- **Nightly:** daily native validation pins an already-distributed Dev receipt and promotes that exact build only if validation succeeds. It does not rebuild an identical candidate.
- **Release Candidate / Public:** candidates require native validation before archive; public distribution and App Store submission are separately controlled. Development work must not leak into external builds.
- Weekly Swift CodeQL and on-demand screenshots use the shared queue, not arbitrary reruns. No overlapping macOS jobs across projects.

The iOS bundle ID is `com.mohanpednekar.logiverse`; the Watch companion is `com.mohanpednekar.logiverse.watchkitapp` and the widget extension `com.mohanpednekar.logiverse.widgets`. All must be registered in the same Apple Developer team (automatic signing registers them). The app and its widgets share one keychain access group, not an App Group, which signing with an App Store Connect key cannot set up. Automated upload uses App Store Connect team API credentials and automatic cloud-managed signing. Only the Actions secret names `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` and `APPLE_TEAM_ID` belong in configuration; never commit their values. The workflow run number supplies the build number.

## Internal-only development

The internal TestFlight Dev Mode uses its own isolated save. Activate it in local Debug via `-dev-mode`. It is excluded from public/app-store builds. The TestStore purchase implementation and simulated ads are deliberately not live monetization. See [CLAUDE.md](../CLAUDE.md) for entitlement, Photon, progression and competitive fairness rules, and [ODYSSEY.md](ODYSSEY.md) for Voyage pacing and rewards.

Release notes remain draft until publication is explicitly approved. Renovate and stale-item housekeeping use the shared repository configuration.
