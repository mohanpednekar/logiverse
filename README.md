# Logiverse

Logiverse (formerly Puzzle Universe) is a collection of procedurally generated logic and number puzzles, with a variety of puzzle types, difficulty levels and daily challenges. Every puzzle should be automatically validated for solvability.

## What's in the first draft

| Planet | Puzzle | Easy | Medium | Hard |
| --- | --- | --- | --- | --- |
| Planet Nine | **Sudoku** | 9×9, ~40 clues, singles only | 9×9, ~31 clues, singles only | 9×9, minimal clues |
| The Inequal Moons | **Futoshiki** | 4×4, singles and inequality logic | 5×5, singles and inequality logic | 6×6, redundant signs stripped |
| Binary Star | **Binary Puzzle** (suns & moons; Takuzu in code) | 6×6, pure logic | 8×8, pure logic | 10×10, minimal clues |
| Pixel Nebula | **Nonogram** | 5×5, line logic | 8×8, line logic | 10×10 |
| The Officers' Ring | **Latin Square** | 5×5, singles | 6×6, singles | 7×7, stripped as far as singles allow |
| The Labyrinth Belt | **Maze** | 7×7, long corridors | 10×10, more forks | 13×13, many dead ends |
| Solitaire Station | **Peg Solitaire** | 21 holes, 6 jumps | English 33-hole board, 9 jumps | French 37-hole board, 13 jumps |
| Seven Board Nebula | **Shape Fit** | 5×5, 4 pieces | 6×6, 5 pieces | 7×7, 7 pieces |
| The Seed Ring | **Sowing** | 7 pits, 3 spare sowings | 11 pits, 2 spare | 11 pits, 1 spare |
| The Queens' Court | **Eight Queens** | 6×6, by logic | 7×7, by logic | 8×8, fewest queens given |
| The Four Colour Globe | **Map Colouring** | 6×6, 10 regions, by logic | 7×7, 14 regions, by logic | 9×9, 22 regions |
| The Knight's Orbit | **Knight's Tour** | 5×5, by logic | 6×6, by logic | 6×6, 8 numbers given |
| The Storehouse Isles | **Storehouse Sowing** | 2 rows of 3, 3 spare sowings | 2 rows of 4, 2 spare | 2 rows of 5, 1 spare |
| The Brahma Towers | **Tower of Hanoi** | 4 discs, 2 spare moves | 5 discs, 1 spare | 6 discs, none spare |
| The Water Moons | **Water Jugs** | 3 jugs, 2 spare pours | bigger jugs, 1 spare | deep targets, none spare |
| Skyline Station | **Skyscrapers** | 4×4, by logic | 5×5, by logic | 6×6, fewest clues |
| The Dotted Rings | **Dots** | 4×4, by logic | 5×5, by logic | 6×6, fewest numbers |
| The Jigsaw Nebula | **Jigsaw Sudoku** | 6×6, by logic | 7×7, by logic | 8×8, fewest numbers |
| The Cage Cluster | **Sum Cages** | 6×6, small cages | 6×6, bigger cages | 9×9, bigger cages |
| The Arithmetic Moons | **Cage Math** | 4×4, + and − | 5×5, all signs | 6×6, deeper logic |
| The Lantern Belt | **Light Up** | 7×7, by logic | 8×8, fewer numbers | 10×10, fewest numbers |
| The Lone Stars | **Lone Numbers** | 5×5, by logic | 6×6, by logic | 8×8, one answer |
| Turtle Shell Cluster | **Magic Square** | 3×3, line totals | 4×4, line totals | 4×4, minimal clues (packs also have 5×5, solved by forced deductions alone) |

- **Endless puzzles:** every game is generated on device from a seed.
- **Guaranteed solvable:** each puzzle passes `PuzzleValidator` before it reaches the player. The validator checks that the stored solution obeys the rules, that the givens agree with it, and that the clues allow **exactly one** solution. Five levels shape every type. Players see cosmic names, gentlest first: Lunar, Solar, Stellar, Galactic and Cosmic (internally `beginner`, `easy`, `medium`, `hard`, `expert`, the names seeds, saves and the JSON files use). Lunar number grids are the Solar puzzle with a third of its gaps filled in from the answer (more numbers never take away a deduction); other types get a smaller board or more spare moves. Lunar to Stellar puzzles also need no guessing: they are graded with human-style solvers (naked/hidden singles for Sudoku and Futoshiki (including inequality bounds), forced-move rules for Takuzu, line logic for Nonograms, last squares and blocked lines for Eight Queens, a region left with one colour for map colouring, a number with one square in reach for the knight's tour, singles plus line-by-line tower counting for Skyscrapers, dot checks for Dots, singles across rows, columns and regions for Jigsaw Sudoku, cage totals for Sum Cages, cage targets with their signs for Cage Math, lit cells and wall counts for Light Up, and kept twins, pairs, sandwiches, joined cells and one step of trial for Lone Numbers, whose uniqueness check allows any legal shading, not just repeats). Sum Cages is solved by deductions alone at every difficulty, which also proves its one answer. Mazes are perfect: the validator proves their passages form a tree, so exactly one route joins the entrance and the exit. Shape fit outlines are kept only when the pieces (no two alike) fit them in exactly one way. Peg solitaire, the sowing games, the Tower of Hanoi and water jugs are move puzzles with one finish but many ways to reach it: peg boards are built backwards from the finish, and the validator searches for a winning line from the start (within the sowing limit, which the generator sets from the fewest possible sowings). Nonogram generation attempts at most 400 random pictures; its deterministic fallback is still uniquely solvable by line logic.
- **Named puzzles:** a type best known by a brand name (so far Cage Math) keeps a generic name and sits in its own group in free play. Its rules end with a credit line naming the creator and the brand's owner and saying Logiverse isn't affiliated with them. Types with a known creator or first publisher (Sudoku, Nonogram, Futoshiki, Binary Puzzle, Light Up, Lone Numbers) credit them the same way.
- **Puzzles of the World:** packs of 12 levels grouped by where each puzzle comes from (the Lo Shu square of China, the magic square of Khajuraho in India, the 5×5 squares of medieval Baghdad, Dürer's square, the Labyrinth of Crete, peg solitaire from the court of Louis XIV, the tangram's seven boards, mancala sowing from across Africa, Bezzel's eight queens, Guthrie's four colour maps, Rudrata's knight's path, the storehouse sowing games of Southeast Asia, Bachet's jugs and Lucas's tower, Skyscrapers and Dots from European puzzle pages, Sum Cages and Jigsaw Sudoku from Japanese puzzle books, Tetsuya Miyamoto's arithmetic cages, Light Up and Lone Numbers from the Nikoli magazine, Choi Seok-jeong's and Euler's Latin squares, and the modern grids from Japan, Belgium and the United States), plus a mixed *Grand Tour*. Each pack opens with a short note on its history, and its levels unlock in order. Levels are not stored puzzles: each is a fixed seed, generated and validated on device like any other puzzle, so a pack is the same for everyone. See *Adding a pack* below.
- **Expedition:** the puzzle planets laid out as a cosmos to cross, in a tab of its own. Five star systems (Lumen, Vesper, Halcyon, Orrery and Far Reach) each hold the planets of one family of puzzles, every type exactly once. The map pans and pinches; tapping a planet in a charted system flies the ship there and shows its five landing sites (Easy, Easy, Medium, Medium, Hard), which open in order. Landing on 3 sites anywhere in a system charts the route to the next. Sites are seeded levels like pack levels (pack ids `expedition.<type>`, pinned in `DailyPinTests`), so they resume and stay the same for everyone. Lumen is free; the other four systems, and any added later, are in *Logiverse Odyssey*, a one-time purchase that Infinity includes. They stay on the map, and owning Odyssey doesn't skip the route. Inside a system, a site keeps its difficulty gate, as for any puzzle. Sites a player has already explored or started stay theirs in a locked system. Rules and layout live in `PuzzleCore/Sources/PuzzleCore/Expedition.swift`, in map units, so the Android port can draw the same cosmos.
- **Daily Challenge:** one puzzle of each type per Gregorian civil day, the same for every player on that date regardless of device calendar or locale. The day rolls over at local midnight. Difficulty rises through the week (Mon–Tue easy, Wed–Fri medium, weekends hard). The app tracks your streak.
- **Achievements:** 22 cosmic badges on *Profile*, all earnable for free (levels that need Infinity never count). Skill ones skip Lunar, and timed ones are measured against how long that puzzle type and size usually takes. One engine (`Achievements.swift`) takes events from every mode; Game Center mirroring is ready but off until the achievements exist in App Store Connect.
- **Weekly leagues:** ten leagues, Asteroid, Comet, Moon, Planet, Protostar, Hypergiant, Pulsar, Magnetar, Quasar and Singularity, ported from the Tens Hackathon ladder (`League.swift`). League has a tab of its own. Every new player starts in Asteroid, and in the week they join only the days from then on count, for them and their rivals alike. Each day has its own league puzzle, apart from the dailies: a free grid puzzle with league-specific seeds, identical within a league and try; adjacent pairs climb from Lunar, Solar, Stellar, Galactic to Cosmic, played with no Hint and no Check. A try's board stays hidden behind Start, and opening it spends nothing. A try's time is the longer of the real time since Start and the time played, so pausing or leaving the game never shortens it, and setting the clock back during play doesn't either. A try counts only if it's finished on its own day. Scores live on the device, so someone who leaves the game, solves elsewhere and then sets the clock back can still shorten a try; closing that needs a server, which matters once scores go to Game Center. Time is the score: a week adds up each day's best solve time, and a day without a solve (or a slower one) counts as 30 minutes. A league allows 11 minus its rank tries a day (10 in Asteroid, 1 in Singularity), each a new board, and restarting isn't allowed. A week that ends in promotion flies the player through space from the old league's body to the new one, once, the first time its result shows (a tap skips it). Groups are 100: in league n the fastest (10 − n) tenths move up, the slowest (n − 1) tenths drop, and 10% stay, so Singularity settles at the top 1 in 512 under random rankings. For now every group is the player and 99 seeded rivals drawn from the ladder's long-run spread; grouping real players needs a server. Weeks run Monday to Sunday on the player's own calendar, and setting the date back never reopens a day the league has already moved past. League rules are versioned: the expanded ladder starts on Monday 28 December 2026 for new weeks after upgrading. A week already started (including on an older app after that date) settles under its saved classic eight-league rules, with the same tries, Medium boards, rival seeds and historical result direction. The following week adopts the expanded ladder. Older versions keep their classic offline simulation until updated. All old enum IDs, attempts and saved results remain readable. A Game Center weekly board (`LeagueGameCenter`) is ready but off until its leaderboard exists in App Store Connect.
- **Five tabs:** *Worlds*, *Expedition*, *Today*, *League* and *Profile*, in a bar of our own (`CosmicTabBar`) with Today in the middle as a large body, the same one its current level shows (`LevelBody`). *Today* (your last game to continue, once its clock has started, in a bar that stays just above the tabs until you swipe it away or close it; the game stays saved, and its planet in free play lists every unfinished game of that type; and the daily ladder: five puzzles per level, picked at random for each player from that day's puzzles (every player who gets a type gets the same puzzle). Clearing a level's five opens the next, from Lunar through Stellar, then Galactic and Cosmic with Infinity; clearing a level three days in a row lets the player start one level higher. Infinity players can also play the rest of a cleared level's types, for fun and no reward. Clearing five earns the day's streak star, seven stars in a row make a constellation, and 15 and 25 in a day earn a Nebula and a Supernova (names in `DailyRewards`). Everything earned shows in the player's sky (Profile, Day streak, Your sky), a full-screen 3D sky to look around in: drag to turn, pinch to travel, tap a reward for its day. Each week of stars shares one patch and takes its constellation's shape star by star, a Nebula glows behind its day's star, a Supernova burns in its place, seven Nebulae in a row also form a Galaxy and seven Supernovae a Starburst (each its own object farther out), and a finished constellation brings a meteor shower that fades over a week. The layout, camera and motion are in `SkyScene.swift` in the engine (the same for every viewer and for the Android port); `SkyPainter` draws it and rests when nothing moves. `SkyPublishing` is the seam for sharing it with other players once a shared store exists. Today shows one level at a time: a row of the five levels, each a word and a five-bar meter, and the chosen level's five puzzles in orbit around the level's own body (a moon, a sun, a blue-white star, a spiral galaxy, the wider cosmos: `LevelBody`), which counts them. `DailyOrbit` in the engine places them, so names of any length and larger text never collide; accessibility text sizes get a plain list. Clearing a level and going back flies through space to the next one: past the moon, on to the sun (`SpaceFlight`, over the whole screen, moved by `FlightPath` in the engine; a tap skips it, Reduce Motion gets a cross-fade). Clearing Cosmic brings all five bodies together instead. An Archive day shows the same ladder), *Worlds* (free play on any puzzle type, as a row of planets to swipe along with a page of them all behind it, then every pack in one list, grouped by region) and *Profile* (totals, the streak and sky, the Archive with every daily since launch, browsed by date with a jump to any month, or by puzzle with every day of one type, achievements, per-planet records, settings). The sheets fit one iPhone screen at the default text size; Today's five dailies fit one too; the archive, the pack list on Worlds and the puzzle lists in free play and on Profile grow with every new day, pack or type, so they scroll. Games open full screen with the tab bar hidden.
- **Play features:** pencil notes with automatic cleanup, unlimited undo (a nonogram drag stroke undoes in one step), hints that point at the easiest next step without solving it (tap once for where to look, again for the rule; off in competitive rounds and league games), a clock that never starts by itself (it starts with your first move; a reopened or interrupted game stays paused until *Resume*; a league try starts it with *Start*), "check for mistakes", conflict highlighting, pause, resume of unfinished games, best times and statistics, designed haptics (see [HAPTICS.md](HAPTICS.md)), VoiceOver labels and Reduce Motion support. The layout adapts to iPhone and iPad.

## Repository layout

```
PuzzleCore/          Pure-Swift engine (no UI): generators, solvers, validator, daily seeds, game session, haptic vocabulary
  Sources/PuzzleCore
  Tests/PuzzleCoreTests
ios/
  project.yml        XcodeGen spec (the .xcodeproj is generated, not committed)
  PuzzleUniverse/    SwiftUI app: App, Model, Haptics, Theme, Views (Root tabs, Today, Archive, Worlds with free play, Expedition, League, Profile, Game, Boards), Resources
tools/make_icon.py   Renders the app icon
tools/haptics.test.mjs  Guards the haptics design (see HAPTICS.md)
.github/workflows/   CI (pull requests run only the Linux checks: engine tests with coverage and script tests; main also runs the iPhone and Apple Watch UI tests, which must pass before TestFlight publishes that commit), TestFlight upload, Screenshots (on request: the tour on the smallest and largest iPhone), plus auto-merge, release notes, stale cleanup and cross review (Claude and Codex review each other's PRs and set the `cross-review` status); most call shared workflows in mohanpednekar/.github. CodeQL scans Actions, JavaScript and Python on PRs; Swift runs within the serial TestFlight workflow after merge, weekly or manually. Each scan fails on high/critical security findings or errors.
```

### Architecture

- **`PuzzleCore`** is platform-neutral Swift with no UIKit or SwiftUI. It builds and tests on Linux, which is how CI runs it. All randomness goes through `SeededRandom` (SplitMix64), so a seed always produces the same puzzle.
- **The iOS app** is native SwiftUI for iOS 17+, using `@Observable` models. `GameModel` is the bridge between the UI and `GameSession` (a pure value type: entries, notes, undo history, hints, completion). It also runs the clock: solo games start it on the first move, and multiplayer rounds (`ClockStart.multiplayer`) count down ten seconds with haptic ticks first, then tick faintly each second of play. `ProgressStore` persists stats, streaks, settings and in-progress games as one JSON blob.
- **Haptics** are semantic events (`HapticEvent` in `PuzzleCore`) played through one service, `Haptics`, in `ios/PuzzleUniverse/Haptics/`. [HAPTICS.md](HAPTICS.md) documents the vocabulary, the rules for adding to it, and the Android mapping.
- **Android (next):** the plan is a native Kotlin + Jetpack Compose app. To keep daily challenges identical across platforms, the engine will be ported 1:1. The algorithms are deterministic and use only `SeededRandom` draws in a fixed order, and `testSeededRandomGoldenValues` pins the RNG output. The Kotlin port should use golden-file tests that compare the generated puzzles for fixed seeds. An alternative is to move the engine to Kotlin Multiplatform and call it from Swift. We can decide this after the first TestFlight round.

## Free and paid

The split lives in `PuzzleCore/Sources/PuzzleCore/Resources/store.json` and can be served remotely (set `LogiverseStoreRulesURL` in Info.plist; a downloaded copy applies from the next launch). Paying never buys an edge.

- **Free for everyone:** today's dailies and the last 7 days of the archive, the first 3 levels of every pack, Lunar, Solar and Stellar quick play and daily tiers, and unlimited hints (each new one after a short ad).
- **Packs:** sold one by one (non-consumable, product id `com.mohanpednekar.logiverse.pack.<pack_id>`).
- **Logiverse Odyssey:** one-time purchase (non-consumable, `com.mohanpednekar.logiverse.odyssey`) that opens every Expedition star system. `freeSystems` lists the free ones (Lumen today); any system not listed is in Odyssey. The test store's price is in `TestStoreBackend`.
- **Logiverse Infinity:** monthly or yearly subscription (product ids `…plus.monthly` and `…plus.yearly` keep the older name, as does `plus` in code): every pack including new ones, Logiverse Odyssey, the whole archive since launch, no ads before hints, Galactic and Cosmic puzzles with no ads (quick play and the top two daily tiers), deeper stats and cosmetics. Free players hold up to 10 tokens that refill one an hour with no daily reset (`TokenBank`): 2 open a Galactic attempt, 3 a Cosmic one and 1 buys a hint or a Check, with no ad. A player who is short watches an ad for 5 more, still capped at 10, which then pays. A streak also brings ad-free Galactic or Cosmic attempts each day: 1 at 7 days, 2 at 30, 3 at 100, 5 at 365, with a Nebula streak adding the same again (10 a day for a year of both; nothing grows past 365 days, though the streak keeps counting) (`DailyRewards.freeAttempts`). Unused streak attempts are gone at local midnight.
- **Streaks:** any daily keeps the day; missed days can be mended within 7 days; freezes and level keys are earned every 7 days, never sold.

No products exist in App Store Connect yet. Running from Xcode uses `ios/Logiverse.storekit`; TestFlight builds use an in-app test store (free, on the device only, resettable in Settings); `-test-store` forces it in UI tests. The ad before a hint is a placeholder until an ad network is chosen.

## Adding a pack

Every new pack or puzzle type needs a row in [docs/puzzle-clearance.md](docs/puzzle-clearance.md) before merge (see CLAUDE.md).

Packs are data. Add an entry to `PuzzleCore/Sources/PuzzleCore/Resources/packs.json`: an id (never rename a shipped one; it's in save data), name, region, origin, a short history blurb, and a `curve` of stages, each a puzzle `kind`, `difficulty` and `count`, plus an optional grid `size` where the type allows one (`PuzzleGenerator.supportedSizes`; today 5×5 magic squares). Level seeds derive from the pack id and level number, or can be pinned with `seeds`. `PackTests` generates and validates every level of every pack, so `swift test --package-path PuzzleCore` proves a new pack is solvable. A new puzzle type needs its own engine (generator, solver, validator rules) and board, then packs can use it; an app that doesn't know a pack's type skips that pack.

## Building locally

Requirements: Xcode 16+, [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
cd ios && xcodegen generate && open PuzzleUniverse.xcodeproj
```

Choose your team under *Signing & Capabilities*, then run. To test the engine on its own:

```sh
swift test --package-path PuzzleCore
```

## TestFlight

The `TestFlight` workflow (which calls the shared `ios-testflight.yml` in [mohanpednekar/.github](https://github.com/mohanpednekar/.github)) creates an ad-hoc archive, checks the embedded Apple Watch app, and uses Xcode's automatic cloud signing when exporting to App Store Connect. CI does not need a local development certificate or a provisioning profile in the repository.

One-time setup:

1. **Create the app record.** In [App Store Connect](https://appstoreconnect.apple.com) → *Apps* → *+ New App*: platform iOS, name *Logiverse: Logic Puzzles* (subtitle *A universe of logic puzzles*; the home-screen name stays *Logiverse*), bundle ID `com.mohanpednekar.logiverse` (register it under *Certificates, IDs & Profiles → Identifiers* if it isn't listed), and any SKU. Register the companion Watch identifier `com.mohanpednekar.logiverse.watchkitapp` in the same Apple Developer team. To use another app identifier, update `LOGIVERSE_BUNDLE_ID` in `ios/project.yml`, register both identifiers, and set the repository variable `BUNDLE_ID` to match. The workflow does not override target IDs and rejects mismatched archives.
2. **Create an API key.** Go to *Users and Access* → *Integrations* → *App Store Connect API* → *Team Keys*, and generate a key with the **Admin** role. Cloud-managed signing needs it. Download the `.p8` file.
3. **Add repository secrets** (*Settings → Secrets and variables → Actions*):
   - `ASC_KEY_ID`: the key ID
   - `ASC_ISSUER_ID`: the issuer ID shown above the keys table
   - `ASC_KEY_P8`: the full contents of the `.p8` file, including the `BEGIN`/`END` lines
   - `APPLE_TEAM_ID`: your 10-character team ID (*Membership details* on developer.apple.com)
4. **Create two internal testing groups** under *TestFlight* in the app: `Logiverse Dev` and `Logiverse Nightly`. Add yourself as a tester to both, and turn **off** automatic distribution for the nightly group. To use other names, set the repository variables `TESTFLIGHT_DEV_GROUP` and `TESTFLIGHT_NIGHTLY_GROUP`.

How builds ship (the same flow as Tens, TestFlight only, never the App Store):

- **Every merge to main:** Linux CI/CodeQL runs independently. Only the newest pending TestFlight workflow is retained behind one native pipeline; it waits for exact-commit Linux checks, runs iPhone and Watch simulator tests on one runner, then Swift CodeQL on a separate runner, then archive/upload. All three stages are sequential; stale or failing commits never upload. Nightly remains Linux-only. Re-run failed jobs to recover from a transient runner failure.
- **Nightly at 05:37 IST:** the newest valid build in `Logiverse Dev` is added to `Logiverse Nightly`. Nothing is rebuilt.
- **By hand:** *Actions* → *TestFlight* → *Run workflow* on `main`. Untick *internal_only* for a build that can later go to external testers, which you add in App Store Connect.

Until the secrets above exist, the automatic runs are skipped, not failed. The build number is the workflow run number.

### Dev mode

Internal TestFlight builds (both internal groups get the same build) have a 🧪 Dev button, like Tens. It plays on a separate dev save, so your own progress is never touched, and offers time skips, streak and daily shortcuts, pretend Infinity, Odyssey and packs, league controls (move up or down the ladder, set this week's best, skip to next week's result, show the last result, leave the league), Solve for the open puzzle, and the raw save as a last resort. Builds uploaded with *internal_only* unticked, and anything that reaches the App Store, are compiled without it. In Xcode, launch a Debug build with `-dev-mode` to show it. See `ios/PuzzleUniverse/DevMode/` and CLAUDE.md.

## Repository automation

- **Auto-merge:** once CI passes on the latest commit of one of the owner's PRs, it gets auto-merge (squash), so it merges and ships to internal TestFlight as soon as the branch rules allow. A new push or a CI failure turns it off until CI passes again; add the `hold` label to keep a PR open. It needs a repository secret `AUTO_MERGE_TOKEN`: a fine-grained personal access token for this repository with *Contents* and *Pull requests* read and write, and *Actions* read (to see whether CI passed). GitHub's own token can't be used, because its merges don't start CI and nothing would ship.
- **Dependencies:** `renovate.json` uses the shared Renovate preset (one weekly PR for minor and patch updates, one per major). It needs the [Renovate GitHub app](https://github.com/apps/renovate) installed on the repository.
- **Release notes:** each merge updates a draft release from the merged PR titles and labels. Publishing stays manual.
- **Stale cleanup:** every Monday, issues untouched for 120 days and PRs for 60 days are marked stale and closed 30 days later. Community, pinned and security items, drafts, assigned and milestoned ones are skipped.

The app declares `ITSAppUsesNonExemptEncryption = NO`, so builds don't wait for an export-compliance answer.
