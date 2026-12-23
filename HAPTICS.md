# Haptics

Every vibration in Logiverse comes from one small vocabulary of **semantic events**. Code says what happened (`.place`, `.lineComplete`, `.solved`), never how to vibrate. The design lives in one place, so the game feels consistent, and new features pick from it rather than inventing their own buzz.

- **Vocabulary and design:** `PuzzleCore/Sources/PuzzleCore/Haptics.swift` (`HapticEvent`, `HapticSpec`, `HapticGate`). It is platform-neutral, so the Android port maps the same events.
- **iOS service:** `ios/PuzzleUniverse/Haptics/`. `Haptics.shared.play(.event)` is the only way app code asks for a vibration. `SystemHapticPlayer` is the only file that touches UIKit feedback generators or Core Haptics.
- **Guard:** `tools/haptics.test.mjs` (runs in CI) fails if any other file calls a platform haptic API, if an event is missing from this document, or if this document's *Status* column is out of date.

## Principles

1. **Feel follows meaning.** Frequent touches are faint; rare moments carry the weight. A player taps hundreds of times per puzzle and solves once.
2. **One action, one vibration.** When a move produces several events (a placement that completes a row), the model plays only the strongest: `Haptics.play(strongestOf:)`.
3. **Never buzz.** Each event has a repeat limit, and stronger events briefly shield themselves from weaker ones, so a fast drag or the tap that solves a puzzle never muddies what follows.
4. **System primitives first.** UIKit's selection, impact and notification feedback feel native and follow the System Haptics setting. Custom Core Haptics patterns are only for moments a primitive can't express, and each has a primitive fallback.
5. **Haptics confirm; they don't inform alone.** Everything a haptic tells the player is also visible on screen (and to VoiceOver). Rule feedback (`conflict`, `lineComplete`) only plays when *Highlight rule conflicts* is on, and never compares against the solution.

## Tiers

| Tier | Meaning | Events |
| --- | --- | --- |
| ambient | Constant, tiny confirmations of touch | `select`, `mark`, `paint`, `toggle`, `countdownTick`, `clockTick` |
| feedback | The result of a deliberate action | `place`, `clear`, `undo`, `hint`, `confirm`, `destructive`, `move` |
| signal | Puzzle state the player should notice | `conflict`, `lineComplete`, `checkClean`, `mistakesRemoved`, `reward`, `stuck`, `countdownGo`, `relegated`, `launch`, `arrive` |
| celebration | Rare moments worth feeling | `solved`, `streakExtended`, `personalBest`, `unlock`, `promoted` |

A higher tier wins when several fire together and shields lower tiers for its *hold* time.

## The vocabulary

| Event | Tier | Pattern (iOS) | When | Status |
| --- | --- | --- | --- | --- |
| `select` | ambient | selection tick | Focus moves to a cell (Sudoku and its jigsaw and cage forms, Futoshiki, Latin and magic squares), or a peg, a disc or a jug is picked up; a reward is chosen in the sky, by tapping it or by a counter that flies to it (a counter with nothing to show plays nothing) | Used: `GameModel.tap`, `SkyView` |
| `place` | feedback | rigid impact, 0.6 | A value is written into a cell, a cell is added to a maze path, a map region is painted, a bulb is placed (Light Up) or a cell is shaded (Lone Numbers) | Used: `GameModel.apply` |
| `clear` | feedback | soft impact, 0.5 | A value is removed (erase, tap off, cycle to empty, a cell taken off a maze path) | Used: `GameModel.apply` |
| `mark` | ambient | soft impact, 0.35 | A pencil note toggles, a nonogram cell, an Eight Queens square or a Light Up cell is crossed out, or a Lone Numbers cell is circled as kept | Used: `GameModel.enter`, `GameModel.apply` |
| `paint` | ambient | light impact, 0.4, at most every 30 ms | Each cell of a nonogram or maze drag stroke | Used: `GameModel.paint` |
| `undo` | feedback | soft impact, 0.6 | A move is taken back | Used: `GameModel.undo` |
| `hint` | feedback | two soft-to-bright taps (fallback: medium impact) | A hint points at the next step: the first tap shows where to look, the second names the rule. Hints never fill a cell or make a move. Competitive rounds and league games have no hints. A free player's ad before a new hint plays nothing; the hint plays when it shows | Used: `GameModel.hint` |
| `conflict` | signal | warning notification | The move broke a rule (a maze path now branches; a shape-fit piece has too many squares or the wrong shape; a queen can take another; a map region matches a neighbour; a full cage has the wrong total; a bulb shines on another or a wall has too many bulbs; shaded cells touch or a kept number repeats) | Used: `GameModel.apply` |
| `lineComplete` | signal | two rising taps (fallback: medium impact) | A row, column or box (or a jigsaw region, a sum cage, or a magic square's long diagonal) is full and valid; a nonogram line matches its clue; a shape-fit piece has all its squares placed in its shape; an Eight Queens row or column holds one queen that no other queen attacks. Mazes have no lines, so the solve itself is their only completion | Used: `GameModel.apply` |
| `checkClean` | signal | success notification | *Check* found no mistakes (move puzzles: the position can still be finished). League games have no Check | Used: `GameModel.clearMistakes` |
| `mistakesRemoved` | signal | error notification | *Check* removed wrong entries (move puzzles: stepped back to a position that can still be finished) | Used: `GameModel.clearMistakes` |
| `solved` | celebration | crescendo: three rising taps and a warm swell (Reduce Motion: success) | The puzzle is solved | Used: `GameModel.commit` |
| `streakExtended` | celebration | crescendo plus a double heartbeat (Reduce Motion: success) | A daily solve grows the streak to 2+ days | Used: `GameModel.commit` |
| `personalBest` | celebration | crescendo plus two bright sparkles (Reduce Motion: success) | A solve sets a new best time | Used: `GameModel.commit` |
| `toggle` | ambient | selection tick | Notes, paint mode, choosing a shape-fit piece or a map colour, pause, turning haptics on, choosing a sky | Used: `GameModel`, `SettingsView`, `SkyPicker` |
| `confirm` | feedback | medium impact, 0.7 | Opening a puzzle or a pack level from any tab (a daily planet, an Archive day, *Continue*, an unfinished game on a planet's sheet, a difficulty, *Play level*, a league try and its *Start*, landing on an Expedition site); *Next puzzle*, *Next level* or *Next site*. Switching tabs, tapping the current tab to go back to its first page, scrolling the Worlds list, swiping along its free play row or opening the free play page, opening the Archive from Profile, switching the Archive between by date and by puzzle or jumping to a month, looking at another level of the dailies (by the level row or *On to …*), putting *Continue* away (by a swipe or its close button: the game stays saved), opening the Odyssey page from the Expedition map, panning or zooming it, opening or closing the sky, looking around it or travelling through it, choosing a planet and travelling the ship there, opening or closing a sheet, a planet's records or Settings, unfolding a story or the rules, and opening or closing *How to play* (by its top-bar button, or by itself the first time a puzzle type is met) are navigation and play nothing; locked levels can't be pressed, and a route behind a lock opens what unlocks it instead, with no haptic | Used: `GameStack` (`playGame`), `GameView` |
| `destructive` | feedback | heavy impact, 0.8 | Restart puzzle; reset all progress | Used: `GameModel.restart`, `SettingsView` |
| `unlock` | celebration | two bright taps and a short swell (Reduce Motion: success) | Something new becomes available or is earned: a planet, a theme, an achievement. Today: solving the last unsolved level of a puzzle pack, a streak milestone (7, 30, 100, 365 days) that earns a badge and a sky, clearing a daily tier, which opens the next tier, the daily rewards that come with a clear (the third tier of a day, all five, the meteor shower when a week of streak stars joins into a constellation, and the Galaxy or Starburst that seven Nebulae or Supernovae in a row form), an Expedition solve that charts the route to a star system the player can enter (without Odyssey a paid system stays closed, so charting it is an ordinary solve), a solve that earns an achievement (each replaces `solved` for that one solve), and using a streak key to open a pack level. An achievement earned without a touch (coming back after 30 days) shows a banner and plays nothing | Used: `GameModel.commit`, `PackUnlockPanel` |
| `move` | feedback | firm tap then a softer one, 80 ms apart (fallback: rigid impact) | A peg jumps and takes another, a pit's seeds are sown, a disc is moved or a jug is poured | Used: `GameModel.makeMove` |
| `stuck` | signal | two soft taps falling away (fallback: soft impact) | A jump, sowing, disc move or pour leaves no move to make and the puzzle isn't solved. Plays whatever the conflict setting, because the board says so in words too | Used: `GameModel.makeMove` |
| `countdownTick` | ambient | soft impact, 0.25: softer than any gameplay touch | Each second of the 10-second countdown before a multiplayer round. Solo games have no countdown: their clock waits for the first move and plays nothing | Used: `GameModel.startCountdown` |
| `countdownGo` | signal | one sharp full tap with a short tail (fallback and Reduce Motion: rigid impact, 1.0) | The countdown ends: the board opens and the clock runs | Used: `GameModel.startCountdown` |
| `clockTick` | ambient | soft impact, 0.2: the faintest event | Each second of a multiplayer round's running clock (not while paused). Solo play has no clock tick | Used: `GameModel.secondPassed` |
| `promoted` | celebration | four taps rising in strength and brightness, then a warm swell (Reduce Motion: success) | A settled league week moved the player up a league. Plays as the promotion flight lands on the new league's body (or is skipped with a tap), the first time the result shows on League; *Onward* then plays nothing, unless it was tapped before the flight took off, when it plays `promoted` itself. At most once a week | Used: `LeagueView.fly`, `LeagueView.acknowledge` |
| `relegated` | signal | two soft taps sinking away (fallback: soft impact) | A settled league week dropped the player a league, on the same *Onward* tap. Gentler than a warning: it's news, not a mistake. Staying in a league plays nothing | Used: `LeagueView.acknowledge` |
| `launch` | signal | one low rumble that swells for just under a second (fallback and Reduce Motion: soft impact) | The view takes off through space from one body to the next: back on Today or an Archive day after clearing a daily level (the clear itself already played `unlock` on the board), or on League when a week ends in promotion. The caller of a `SpaceFlight` chooses its haptics, or none | Used: `DailyLadder`, `LeagueView.fly` |
| `arrive` | signal | a deep thud that settles (fallback: heavy impact; Reduce Motion: medium impact) | That flight lands on the next level's body, by itself or because the player tapped to skip | Used: `DailyLadder` |
| `reward` | signal | three quick sparkles (fallback and Reduce Motion: light impact) | The player earns something: stars, coins, a badge, a purchase. Today: a pack, Logiverse Odyssey or Logiverse Infinity is bought (a cancelled, pending or failed purchase plays nothing; opening the Infinity or Odyssey page, the archive or an unlock sheet is navigation) | Used: `Purchases.buy` |

Exact intensities, timings, repeat limits and holds are in `HapticSpec.of(_:)`.

## Settings and accessibility

- **Haptic feedback** (Settings) turns every event off. Turning it on plays a `toggle` so the player feels what they enabled.
- **System Haptics** (iOS Settings › Sounds & Haptics) silences UIKit feedback system-wide.
- **Reduce Motion** swaps each celebration for a single success notification.
- **Hardware without a haptic engine** (most iPads) plays nothing and never errors.
- **Highlight rule conflicts** off means no `conflict` or `lineComplete`: rule feedback follows the player's choice to see it.

## Adding or changing haptics

Every new or changed interaction needs a haptic decision, even if the decision is "none".

1. **Name what happened, in game terms.** Find the event in the table that means the same thing. Most new features reuse one: a new puzzle type places, clears and completes lines like the others; a shop purchase is a `reward`; a new planet is an `unlock`.
2. **Only if nothing fits, add an event.** Add a case to `HapticEvent` with a doc comment, give it a tier and a `HapticSpec`, add a row here, and add it to `testRawValuesAreStable`. Reuse existing patterns before designing new ones. Keep custom patterns under about a second and give them a primitive fallback and a Reduce Motion version if they are long.
3. **Play it from the model or the view action**, never inside a view body: `haptics.play(.event)` in `GameModel` (so tests can record it) or `Haptics.shared.play(.event)` in a button action. If the action can produce several events, collect them and call `play(strongestOf:)`.
4. **Choose "none" on purpose** for navigation (tabs, pushed pages), scrolling, opening sheets and anything that happens without the player's touch (timers, autosave). Haptics there feel like noise.
5. **Revisit the vocabulary when gameplay changes.** If a change makes a moment rarer or more frequent, its tier may need to move. Update this table's *Status* column when an event starts or stops being used.
6. **Test it.** Add the expected events to `GameHapticsTests` (it records events instead of vibrating), and try it on a real iPhone: the simulator has no haptics.

## Android mapping

The port should keep the same events and tiers and use the same `HapticGate` rules. Suggested mapping:

| iOS pattern | Android |
| --- | --- |
| selection | `HapticFeedbackConstants.CLOCK_TICK` (or `SEGMENT_TICK` on API 34+) |
| impact light / soft | `VibrationEffect.Composition.PRIMITIVE_LOW_TICK` or `PRIMITIVE_TICK`, scaled by intensity |
| impact medium / rigid | `PRIMITIVE_CLICK`, scaled by intensity |
| impact heavy | `PRIMITIVE_THUD` |
| notification success | `HapticFeedbackConstants.CONFIRM` |
| notification warning / error | `HapticFeedbackConstants.REJECT` |
| custom | A `VibrationEffect.Composition` of clicks and ticks at the same delays; a continuous pulse becomes `PRIMITIVE_SPIN` or a short amplitude waveform |

Fall back to the primitive pattern when `Vibrator.areAllPrimitivesSupported` is false.

## Checking on a real device

The simulator plays no haptics, so after a haptics change, try on an iPhone 8 or newer:

- Tapping cells, placing digits and toggling notes feel light and distinct from each other.
- A fast nonogram or maze drag ticks evenly without a continuous buzz.
- Completing a row, column or box gives a rising double tap; a mistake gives a warning.
- A peg jump or a sowing feels like a lift and a landing; a move that leaves nothing to do falls away softly.
- A multiplayer countdown ticks gently once a second, fainter than a cell tap, then *go* lands as one sharp tap. During the round the clock keeps ticking, fainter still; a solo game's clock is silent.
- Solving plays the crescendo once, with no stray tap after it. A first clean solve adds the sparkle.
- Clearing a daily level and going back rumbles as the view takes off and lands with one deep thud, also when skipped.
- With Reduce Motion on, a solve is a single success tap. With *Haptic feedback* off, nothing plays.

## Apple Watch

Tiny Latin Square, Binary Puzzle, Magic Square and Five Queens use the shared events for tap/clear, undo, visible conflict or line completion, start/replace and solved. A cross on the Five Queens board plays `mark`, as on the phone. The watchOS adapter in `ios/LogiverseWatch/Haptics/` maps them to wrist-native system feedback through `HapticGate`; its on-watch toggle silences feedback. Menu navigation, saving and resuming do not vibrate. The Watch boards keep their own local save and highlight rule conflicts visually; no phone achievements are awarded.
