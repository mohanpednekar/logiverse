# Canonical native online state (#149) — transport foundation

**Not activated.** This change is a transport and revision/intent protocol, not a claim that
Logiverse now syncs or prohibits offline play. All existing iPhone, iPad, Watch and web paths
remain unchanged. No login prompt, signing setting, entitlement, app record or live IAP is
changed. `CanonicalCloudRollout.isEnabled` is false; no application path starts the adapter.

## Confirmed contract

- Native iPhone/iPad use automatic Game Center identity and private iCloud, not a game setting.
  The user is not asked to opt in. Apple's sign-in UI may be necessary.
- One CloudKit private custom-zone canonical record contains the state revision, fenced writer,
  opaque state snapshot and durable receipt/event ledger. The server change tag is compared
  through `.ifServerRecordUnchanged` with atomic save. No `allKeys` overwrite, last-write-wins,
  summed independent saves, or local fallback under canonical mode. A competing first create
  must fail by change tag too. Dev and release state are different scope identities.
- Actor-serialized intent is written atomically to a local journal before a cloud write.
  An unacknowledged operation may already exist remotely: reconnect reads the receipt before
  trying the same operation against the same parent. A stale competing intent is retained,
  not automatically rebased. Actual domain reducer must supply deterministic event IDs and
  verify that proposed state, event list and digest are one exact command.
- Graceful device handoff releases writer ownership in a version-checked transaction. A
  simultaneous unresolved writer requires the explicit Continue here action. Never use local
  wall time to expire a writer. GameKit Saved Games may replicate a recovery snapshot later;
  it is not a second authority and cannot undo a successful CloudKit commit.
- Loss of confirmed connectivity halts every authoritative mutation. Solo pause is visible;
  league timing is never shortened by a disconnected period. CloudKit reachability alone
  is not authority: require fresh scope, committed revision and acknowledgement. Existing
  app timers and game rules are not modified by this foundation.

## Wiring checklist — do not flip the rollout flag yet

The current local source of truth is `ProgressStore.SaveData`, mutated by a synchronous
`didSet` and persisted through debounced `flush` to UserDefaults. Merely putting a guard
on `flush` would still let players mutate locally, use unpaid advantages and receive
duplicate rewards. A safe implementation must make every authoritative entry an async
command, construct the candidate against an immutable acknowledged snapshot, validate it
with the engine, and publish the resulting state only after CloudKit acknowledges it.
A failed command cannot play completion haptics/animations, advance balances, route to a new
attempt or submit Game Center scores. Keep the UI selection local where it does not affect
state. Any pending indicator must be truthful and block further inputs until reconciliation.

| Existing seam | Canonical transaction |
| --- | --- |
| GameStack route, paid start/restart, `recordAttempt`, `preservePaidAttempt`, `recordStart`, `spendTokens`, `spendFreeAttempt` | Attempt admission and debit in one transaction, deterministic puzzle ID + attempt identity; resume no new debit |
| GameModel player move, erase, note, undo, hint, check, clock start/pause, `save`, `clearSession` | Validate board mutation/penalty, debit and hint receipt together; online moves only; solo elapsed freeze, league elapsed from continuous verified baseline |
| `recordSolve`, `markPackLevelSolved`, daily head start, tier clear/stardust, streak repair/key | Atomic solve/mastery/site/daily/achievement + earned events, unique source completion identities |
| `travel`, generated Odyssey creation, voyage completion and reward | Preserve versioned route/seed, monotonic cooldown, unique cosmos reward identity |
| `creditCompletedAd`, `earnAdTokens`, reserve refill, plan, mock receipt | Canonical credits and debit/transfer; mock/device receipts never cross into canonical player state |
| `settleLeague`, `startLeagueAttempt`, `recordLeagueSolve`, result/promotion acknowledgement | Commit attempt, time, result and settlement exactly once; Game Center reporting after authority only |
| `recordAchievement`, first journeys/rules, UI progression | Actual earned event; emit external report after commit; local display preferences may stay local |
| `switchSave`, `copySave`, `replaceSave`, `resetAll`, Dev/sample/time replay | Legacy local state read-only after migration; no reset rewinds irrevocable ledger; Dev/sample excluded entirely |
| App startup, background flush, purchase callbacks and Watch standalone board | Start identity once, reconcile scope, suspend mutations and old writers on disconnect/account/background, companion or signed separate client; never allow Watch to branch |

A pre-existing local save has no recorded Apple-account provenance: never attach it to an
arbitrary newly signed-in account. First read-only migration must preserve the exact old
blob separately, validate/sanitize its schema and paid/mock history, establish the correct
scope, import once using an explicit approved source fingerprint retained in canonical
state, and only switch UI to the confirmed canonical state. Existing saves are not deleted or
uploaded by this foundation. Automatic migration is blocked on establishing provenance
and a domain reducer that seeds the irrevocable reward/attempt/settlement identity ledger.
Purchase receipt/refund policy remains separate (no live IAP).

## Required native work and verification

`ios/project.yml` selects no Game Center or iCloud CloudKit entitlements by default.
The existing Game Center league/achievement helpers are disabled, and its authentication
handler would conflict with a single canonical identity handler if enabled independently.
The Watch uses the paired phone relay, not an offline copy of the phone's canonical save. Set up/verify the private iCloud container and
Game Center capability, record schema, signed internal profiles and an environment mapping
before a native test. Do not make any signing/portal change without the separately approved
capability change.

Foundation Linux tests cover writer fencing, stale parents, duplicate event identities,
lost acknowledgement after commit, journal recovery, scope/environment isolation and old
schema rejection. Test transport exists only in the test target. CloudKit is not a trusted
game-validation backend; a modified client can fabricate state, and an Apple account can
change independently of Game Center. Native activation requires identity-change
cancellation/quarantine (including account changes while a request is in flight), bounded
retry-after/backoff, read-only state UI, a practical snapshot/ledger size budget and a
durable ledger archival design (never drop event identities to make a commit fit).
Then exercise real signed iPhone and iPad with visible game controls: sequential handoff,
competing writers/Continue here, loss after submission and before response, app crashes at
each journal boundary, airplane mode, sign out/change account, poor latency, quotas and
two-device solve/spend races. Verify the Watch separately. No macOS PR runs; serialized
native tests only after merge. GameKit rankings/achievements and recovery replicas are
non-authoritative. A physical App Review/mandatory-account decision is separate from
the internal build.

## Solo transaction slice (still dormant)

A shared `GameAdmission` now supplies the same route, prerequisite and fixed-attempt policy
to GameStack and the canonical reducer. `CanonicalBoardAction` replays typed moves, notes,
Undo, batch paint, move-puzzle moves, newly opened Hint and Check against the actual
GameSession engine; it cannot accept a pre-solved board. A detached ProgressStore candidate
uses the real Photon bank, start/restart, puzzle identity, solve/mastery/daily/site/achievement
and voyage reward code without UserDefaults writes or Game Center reports. Its attempt UUID,
receipt, spend and first-completion event identities accompany the whole candidate.
`CanonicalSoloAuthority` prepares the digest-bound command, journals through the real
committer, and only publishes its session/confirmed snapshot on cloud acknowledgement.
A reconnect recovers the same intent before acquiring a writer; uncertain results lock the
controller and never expose a provisional solve, debit, or board. No restart/board command
is accepted for a competitive attempt. The controller uses monotonic active elapsed time,
stops at each transaction and rejects missed checkpoint budgets over 15s. Trustworthy
online date evidence must come from a transport caller; there is deliberately no Date()
fallback.

The existing Root's local navigation still operates unchanged when rollout is false. If
the rollout flag is accidentally true before all routes are wired, Root is deliberately
unavailable and ProgressStore does not read/write the old save. This is a safety guard, not
the finished online UX. Do not flip the flag yet. The controller is not attached to actual
GameView/GameStack inputs and completion haptics/animations; resume/pause and periodic
checkpoint orchestration, reconnect UI, verified online date, graceful release and
account-change cancellation still require native integration. Never enable one mode while
another mode retains a writable local save.

Remaining constraints: free/token-only canonical solo slice specifically rejects mock
consumable receipts, purchased reserves, Infinity plans and entitlement preclears pending
account-scoped policy. Earned voucher/key admission, deeper already-paid hint state, ads,
reserve refill/plan changes, league join/settlement/tries/clock, Odyssey travel/advance,
Dev/sample, Watch companion and exact migration provenance remain outstanding. The
existing solve reducer handles Odyssey's reward when a valid canonical site is solved;
travel and generating a new route are not wired yet. Existing SaveData is not imported
automatically.

New Linux engine tests exercise actual board set, invalid cell/symbol, Undo, move-based
rules, checks and completed-state rejection. Native ProgressStore tests cover the real
start debit, retry debit, full puzzle solve, no duplicate attempt solve, and insufficient
funds/clock rollback without modifying the original acknowledged snapshot.

### Dormant native Free play bridge

The actual GameView/GameModel now have a canonical authority path for paid admission, cell
selection/input, typed moves, paint, notes, Undo, Hint/Check, destructive restart and solve
publication. The pending lock is set synchronously before starting a task; only a confirmed
receipt and snapshot changes the board, Photon projection or completion. A connection
failure shows Reconnect, never "no spend" unless confirmed, with no resubmitting a lost start.
No legacy flush, optimistic solve haptic, mock ad, or Dev interaction is used in this path.
The existing Free play view and board are reused by the dormant CanonicalOnlineHost.
The host only exposes Free play (not the writable legacy tabs), uses a non-purchasing
backend, initializes automatic Game Center and checks the iCloud scope. A configured
internal container is required; no container, schema or signed profile has been created.
The private-zone per-device clock probe performs an acknowledged version-checked write
and returns the server's modification date. It never changes gameplay state or credits
anything; measure latency/quota before activation. There is no local time fallback.
The actual native model test enters moves through GameModel.tap/enter (GameView's handlers)
and checks the immediate pending lock with an unchanged board, then acknowledged debit,
restart and solve. Additional actor tests recover a lost ACK without a second debit,
and fence a competing writer. This is not signed-device UI evidence. Daily/World/Odyssey,
league, Watch, premium, entitlement migration and graceful background handoff remain
blocked; this cannot replace the current release. The rollout flag **remains false**.

## Dormant canonical Daily and League slice

The canonical host now exposes the real DailyLadder and a compact League admission surface
alongside Free play. It refreshes a confirmed private-cloud date before offering a daily
or trial and periodically while at the root. The account calendar is pinned on first
canonical refresh; changing device time zone or rolling back the wall clock cannot reopen
a passed competitive day. This retains the initially chosen civil timezone, not a new
fixed worldwide reset. Migration must explicitly review that pin. Daily admission uses
the shared GameAdmission and frozen day/tier/seed; the reducer records genuine daily
solves and streak/reward identities as before.

League board preview does not spend a try. The explicit Start action commits the actual
LeagueState next attempt, its server-observed opening date, unique attempt identity and
saved board in one canonical revision. Reopening checks that the persisted board still
belongs to the open current-day attempt. Restart, Hint and Check are forbidden in both
the visible UI and command reducer. Scoring is the actual LeagueState rule, using at
least continuous server-observed wall elapsed since Start plus the existing Undo
penalty; reconnect never resets or pauses the competitive clock. Rollover removes
expired league boards and IDs. Ordinary solo progress is never discarded. The same
settlement/wallet/achievement code is used on an isolated candidate: each completed
week has a unique event, the reward/cap/first-promotion ledger and new league state are
committed together. Only actual valid solves join; a preview or trial does not.

Every new transaction is bound to a short server-observed expiry; daily/league intents
are also bounded by pinned midnight. Recovery looks for the durable receipt before
checking expiry. If no receipt exists at the verified expiry, the old proposed state
is not replayed. A last fresh CloudKit server-date probe fences the actual save attempt;
the change tag prevents a delayed old request overwriting a newer revision. CloudKit
does not supply an atomic server-time predicate, so a write already in flight around
midnight is still a live-network timing edge to verify. No local Date() fallback or
claim of trusted-computation anti-cheat. Measure probe latency/quota before activation
(the conservative implementation deliberately rechecks date before commit).

Weekly ranking stays the existing game's deterministic seeded-field rule while dormant.
Canonical state now persists a deterministic absolute best-week-total statement with
stable week/rules/rank/score identity; the exact solve and statement are committed in
the same revision. It does not submit local or speculative Game Center scores. Real
leaderboard configuration, occurrence-aware submission/recovery and actual cross-player
ranking-based promotion remain a separate **activation blocker**. Game Center's global
reset can differ from the pinned account day; never send a historical score to whichever
recurring board happens to be current. The new league surface deliberately does not
present synthetic rivals as online players.

Linux tests cover pinned calendar and expiry recovery, including receipt-before-expiry
lookup, competitive command restrictions and stable attempt identity. Native reducer tests
exercise real daily seeds, free league admission, an hour of disconnected wall time,
expired boards and one-time weekly settlement. Signed simulator/iPhone/Watch verification
has not run. No portal/signing changes and rollout stays false; no claim of complete
online sync or live Game Center rankings. Graceful release, verified purchase/ads, World/
Odyssey route UI, full account migration and Watch integration still require work.

## Dormant full native navigation and route progression

The canonical host now mounts the original RootView/AppTabs/CosmicTabBar and its actual
five native pages (Worlds, Expedition, Today, League, Profile), including the existing
Archive and puzzle details. It no longer substitutes a segmented placeholder. GameStack
checks the same free AccessPolicy and original GameAdmission rules, then enters the real
GameView whose authority admits/charges the attempt once. No legacy payment ticket,
mock purchase, local debit or premature entry haptic is used in canonical mode.
World collection progression, seeded pack/Expedition site identity and Archive day/tier
admission use the existing engine gates and canonical solve path. The actual completion
projection reflects completed packs, charted systems, voyage achievement and earned
daily star after acknowledgement.

Non-board actions have explicit digest-bound canonical commands, not writes to a copied
legacy SaveData. Expedition travel validates the actual map, star system, entitlement,
and route before committing position and first journey together; a Voyage advances only
when the real engine says the current map is complete and the start-anchored cooldown
has elapsed. Both flight animations follow the acknowledged action; historical maps and
earned rewards remain intact. The same command path handles hiding Continue without
losing the session, manually refilling earned Vault, recording a visit, and acknowledging
a settled league result. Competitive standings still intentionally omit simulated
rivals in canonical mode; Game Center remains disconnected until the real ranking mirror
and occurrence policy are verified. Canonical league promotion acknowledgement is
durable before haptic feedback. No claim of native live ranking.

A separate acknowledged projection rejects accidental legacy data mutations. Scratch
reducers remain mutable in isolation. Device-local presentation/audio settings use a
distinct preference blob only; they do not rewrite canonical progression. The old
reset/purchase restore and Dev entry are hidden in canonical mode. Mock purchases,
paid-only worlds, unverified entitlements/ads, earned voucher/key payment, and live
IAP remain unsupported rather than secretly changing the economy. The canonical host
still requires the separately approved internal container/schema/profile and the rollout
flag remains false. Existing public/legacy UI is unchanged.

Native tests cover actual World route mastery/seed/solve, Archive identity, blocked
travel and early/stale Voyage advance, completed history preservation, cooldown and
projection write rejection (with independent local presentation preferences).
No Swift compiler or native device test was available for these added iOS tests.
Actual native screen navigation, flight/gesture lifecycle, signed account and
two-device verification, graceful ownership release, purchase/entitlement/Vault
receipt provenance, migration and Watch remain activation prerequisites.

## Dormant first account initialization and graceful device handoff

The configured native host first verifies the actual signed private iCloud zone. Only an
explicit Apple zone-not-found result can create that zone; unavailable/denied/corrupt
records never become a blank save. It checks the canonical account record before inspecting
any local state. If a valid canonical record exists, it wins, even if another device
created it while an approved local candidate was pending. No legacy upload replaces it.
A truly empty regular player key (absent, or a decoded new-player seed/settings-only state)
automatically receives the standard initial state. There is no game sync opt-in.

Existing regular player history has no recorded Apple-account provenance. The host shows
one explicit migration choice with a clear summary of what transfers and what stays local.
It reads only the exact regular player save key, never the active Dev key, sample save or
Watch container. Known Test Store product/pending/credited receipts, subscription-derived
bank/preclear state, unsupported canonical provenance or malformed data are ineligible.
An ineligible or ambiguous save never automatically starts fresh. The user can explicitly
choose fresh online instead, preserving the original. For an eligible regular save, the
owner must confirm that the source belongs to their account before upload.

The transferred subset is conservative: verified-shape ordinary mastery (one completion per
actually recorded mastered difficulty, not unverified exact timing/counts), contiguous
levels of shipped/free World collections, and the free introductory curated Expedition
system. The old stats, exact times, unfinished boards, Daily/streak/league history,
achievements, keys, wallet and reward balances, purchases, generated Odyssey history and
other paid progression stay in the original local archive. The initial Core is the ordinary
new-account grant; no historical Photons or reward ledger are credited. The exact original
blob is preserved separately on disk before either explicit choice, never supplied as
canonical state. This normalizes only structurally valid ordinary records, not server-verified
historical skill. Proof from a modified client or another install is not available; a separate
review is still required if broader history transfer is desired.

Before create, a local scope-independent claim file binds the exact legacy SHA-256
fingerprint to the confirmed Apple scope (opaque Game Center + iCloud IDs + internal
environment). It cannot be claimed into a second scope on this install. This file
and the original archive are not uploaded. The scope-specific bootstrap journal persists
the exact initial canonical candidate including imported fingerprint/new seed before CAS
creation. Lost response/relaunch reads existing canonical state first, or retries the exact
candidate, never mints another seed or overwrites an existing record. The operation journal
for existing revisions remains separate. A changed account locks old UI and scope files;
only explicit provenance confirmation can initialize a different scope from ambiguous
older local state. Before canonical initialization with an imported fingerprint, the native transport also
requires an immutable Apple-private ownership claim. The custom schema needs a
`LogiverseLegacyClaimV1` record type in `LogiverseCanonicalV1` with Bytes field
`ownerScope` (32-byte SHA-256 of the sorted canonical scope encoding). The record ID
`legacy-<hex source SHA-256>` is independent of Game Center player identity. A confirmed
eligible import journals the candidate, then CAS-creates the claim only if absent;
it never updates/deletes an existing claim. Every imported initial-state CAS separately
reads and verifies ownership, including relaunch recovery. A lost claim acknowledgement
can be recovered by reading the same record. Partial reservations may only be reused by
the same scope/player; a competing Game Center account cannot overwrite one. The old
local claim and archive remain extra guards. This prevents duplicate claims of identical
bytes in the same private iCloud database across installations, but not on different
iCloud accounts, nor modified bytes/clients. No schema or signing changes are made here.

On background, the host attempts a bounded iOS background task to checkpoint known active
time (competitive elapsed remains wall time), then performs a version-checked release of
the currently acknowledged writer. It locks new input before release. A failed, pending or
unknown transaction is never force-released: stop UI mutation and retain the journal.
A released account can be acquired by another device without a takeover prompt. On
foreground the original device fresh-reads/reconciles and attempts ordinary acquisition;
only a genuinely occupied writer shows Continue here. Late CAS responses are generation-
fenced; a lost release acknowledgement is resolved by the next canonical read. No
offline branch or old save is written. GameView's background suspension no longer races
to invalidate before the host can attempt release. Abrupt process termination, account
switch while CloudKit is unavailable, and background-task expiry remain conservative
locked/uncertain cases, not an unsafe forced transfer.

Linux first-create tests cover absent vs unavailable, first-create ACK loss and relaunch,
existing-record precedence, foreign-scope journal, lost claim ACK/relaunch before create, and immutable competing-owner refusal. Native tests cover regular-only
source, known mock exclusion, sanitized reward stripping, persistent account claim and
sequential writer release/acquire. The native compiler and signed account were unavailable
here. Signed iPhone/iPad/Watch validation, approved configured container/schema/profiles,
full live ranking, ads/entitlements/StoreKit, and Watch online integration remain explicit
activation blockers. Rollout remains false; no portal changes, signing, live IAP, or Mac
run is made by this patch.

### Internal mock commerce (no real money or live ads)

The dormant canonical host requires both the existing compiled internal-only archive
flag and Apple's sandbox receipt. It exposes the existing Eternity, monthly/annual
Infinity and Glimmer/Beam/Flare catalog through a read-only mock catalog provider, not
the local Test Store defaults. No StoreKit payment, receipt restore, ad SDK or live
product setup is called. The UI explicitly labels these account-scoped mock purchases
as free simulations; local legacy mock purchase evidence remains ineligible for import.
Product IDs and mock display prices are unchanged. The mock subscription uses 30/365
days of verified cloud time (no simulated auto-renewal); annual earns permanent
Eternity until mock annual refund, separately purchased Eternity survives that refund.
Reconcile the same confirmed state into AccessPolicy and Core plan before solo admission;
Daily head starts remain governed by genuine-solve reward qualification. Competitive
admission, tries, timer and assistance rules remain entitlement-independent. An expired
plan preserves excess Core Photons and converts the bank to standard at its known expiry.

Each explicit mock purchase has a unique account-scoped receipt, persisted in the
canonical snapshot and the immutable CAS event ledger; an interrupted acknowledgement
uses the existing pending operation journal, not a second receipt. The existing shop
and shortfall routes perform manual Vault transfers only up to Core capacity; no
automatic purchased/reserve spending. A mock ad is an acknowledged offer for a
1–3 Photon shortfall, with insufficient combined Core/Vault, never Infinity, and no
competitive board. Completion requires matching active offer, verified elapsed 5–300s,
continued eligibility, and a distinct once-only event. The placeholder is visibly not a
live ad. A gameplay shortfall pauses the board, adds Photons after acknowledgement, then
leaves the player to Resume/retry; no hidden local help debit. Reward haptics occur only
once for a confirmed visible credit (not reconnect), refill confirmation follows CAS,
refund and navigation play nothing. Restore means refresh the confirmed account, not
the platform payment service. Full native UI, signed latency, live purchases and real
ad proof, exact financial reconciliation (including refunded consumable/expired plans),
and production segregation are still blockers. No production account is authorized to
interpret these records as payment evidence.

### Standalone Watch isolation and remaining competitive mirror

The shipped watchOS target declares `WKRunsIndependentlyOfCompanionApp=YES`. Its Tiny
Latin Square, Binary, Magic Square and Five Queens use the Watch sandbox's
`tiny-puzzle-v1`, `tiny-solved-v1` and local haptic preference. It has no
WatchConnectivity session, app-group save, Game Center identity, CloudKit access,
phone wallet, League score or entitlement. Those tiny puzzles and their local
completion counts are intentionally independent practice, not regular player
progress and not an import source.

The source-level rollout switch is now shared through PuzzleCore by the phone and
Watch targets. With rollout **off**, the existing small-board Watch UI, gestures,
resume, timer and saves remain unchanged. With rollout **on**, the Watch instead
shows a compact "Continue on iPhone" unavailable status; the legacy practice view
does not mount, its timer cannot run and its move/undo/new puzzle/save/reward
mutations are guarded. There is no connection or enrollment prompt, no pretend
online save, no purchased entitlement, no copy-back, and no haptic for this status.
The old Watch save stays untouched; switching back to a build with rollout disabled
resumes that same isolated board. A prior Watch version that has not updated can still
play isolated legacy practice, but has no API to import into or alter the canonical
account. The Debug launch argument can only tighten this constraint; cannot unlock
a Watch in an online build. A native visible-route test edits a tile, launches the
locked screen, verifies no board/start/resume/undo surfaces, interacts with gestures
and Crown, then restores the original local board. Core policy and Linux static
boundary tests complement, but do not substitute for, native testing.

A real canonical Watch path is still an **activation prerequisite**, not delivered
by this lock. It needs a verified account-bound, online request/reply transport
(e.g. active paired phone authority with a bounded reachable-session lease), tiny
puzzle admission and move/undo/checkpoint receipts using the same fenced revision
protocol, explicit handoff and signed-device interruption tests. Never acknowledge
queued WatchConnectivity background messages as live play or merge the standalone
legacy bytes into account progress. The raw Watch practice save remains separate.
No capability, provisioning or signing changes are made here.

Competitive mirror gap confirmed from source: `ProgressStore.reduceCanonicalSolo`
stores a best absolute `CanonicalLeagueScore` per week and a ledger identity,
but `LeagueGameCenter.submit` is still gated off, has only one recurring leaderboard
ID (`logiverse.league.weekly`), context 0, no occurrence/rank/version validation,
and its legacy completion ignores the response. `LeagueView` suppresses the legacy
standings and explicitly says rankings are not connected. The legacy `LeagueState.settle` generates deterministic synthetic rivals when no
field is provided. The canonical route now explicitly holds any prior played
week with missing verified rankings (no synthetic promotion, reward, or wallet
cap transition); unplayed/trial weeks keep their existing inactivity rules.
Stored canonical scores are **not verified rankings or production-valid
competitive settlement**. Before activating,
bind the exact Apple leaderboard/occurrence to the pinned calendar, rank and rules
version, mirror only committed absolute scores, recover ambiguous submissions,
validate the final occurrence result before movement/reward, and handle absent
results without minting simulated promotion rewards or silently changing league
membership. A separate approved configured Game Center leaderboard and signed-device
verification are required. No ranking thresholds or reward amounts have changed. The missing-ranking hold
is deliberately a readiness blocker, not a live League implementation.

### Occurrence-bound Game Center mirror (still disabled)

The source now implements an internal-only, configuration-driven GameKit publisher,
rather than treating the old generic leaderboard as a real rank. It consumes only
acknowledged current-writer records whose exact score identity exists in the canonical
ledger. Before/after the provider requests, scope and writer revision are revalidated
against CloudKit and the authenticated persistent Game Center player, with a fresh
cloud time observation. The asynchronous mirror runs outside the gameplay transaction;
failures show confirmation pending, retry the same absolute number, and never pause
a solo clock or unlock an unverified reward. An identical observed entry recovers a
lost submission ACK. A better/differently scoped/contexted remote entry is quarantined,
not overwritten. One in-flight request and a minimum 30-second retry interval per
unchanged statement avoid flooding the provider. An account change or disconnect
cancels publication and prevents stale UI acknowledgement.

The native configuration keys are **not added** to Info.plist or project settings:
`LogiverseCanonicalLeagueLeaderboards` must map distinct saved
`<rulesVersion.rawValue>:<league.rawValue>` identities to actual approved recurring
leaderboard IDs (never the proposed old generic ID `logiverse.league.weekly`), and
`LogiverseCanonicalLeagueAscendingBestVerified` must attest the ASC settings
after real review. This is in addition to the compiled internal-only flag, sandbox
receipt, and false canonical rollout gate. The mapping cannot share a board across
different ranks or versions. Configuration must use ascending, keep-best absolute
seconds; the runtime API does not expose these settings for independent assertion.
No production configuration, entitlements, leaderboard, app record or signed build
has been changed.

The canonical full-week score basis v2 always sums Monday–Sunday, including caps
for every missed day, even for a late join. The previous dormant draft used join-day
suffixes, ideal for simulated comparable rivals but unfair on a global board. Old
unqualified score rows cannot be published; only a still-retained played week can
be recomputed from actual day records and recorded in a distinct ledger event.
Legacy device scoring remains unchanged.

GameKit's loaded recurring board instance must match the configured ID and the exact
pinned calendar week start/end (not just a date label). Global schedules may not
match all local timezones and DST transitions; refuse rather than put a score in an
adjacent occurrence. The context encodes the saved week/version/raw league identity;
read-back checks the Game Center local player, exact confirmed score, context,
entry date within occurrence, and plausible rank/count. A closed occurrence is
never written: its exact local entry can be verified via the current occurrence or
the provider's most recent previous occurrence. Read-only verified standing is not
a rank reward. Apple exposes only the latest submitted previous occurrence and
retains occurrences for a limited time (up to 30 days), so weeks missed by the
player or no longer accessible remain pending, never silently reconstructed.

The still-held competitive settlement requires an explicit mapping from a real
board's population/rank to the approved movement policy. The old group-size rules
assume 100 entries; a global provider board may have 1, 17, thousands or ties.
Do not invent fabricated rivals or compare global rank directly to fixed group
thresholds. The current code intentionally applies no verified-standing movement
or Vault reward until a real cohort/population policy and historical result storage
are approved and signed verification passes. This is an activation blocker, not a claim
that league progression works live. It also leaves exact boundary race and modified
client anti-cheat limits requiring verification; GameKit read-back is not a
server-side proof of legitimate gameplay.

Official API references used: [Recurring leaderboards](https://developer.apple.com/documentation/gamekit/creating-recurring-leaderboards),
[GKLeaderboard](https://developer.apple.com/documentation/gamekit/gkleaderboard),
[loadEntries](https://developer.apple.com/documentation/gamekit/gkleaderboard/loadentries(for:timescope:range:completionhandler:)),
and [GKLeaderboard.Entry](https://developer.apple.com/documentation/gamekit/gkleaderboard/entry).
The new pure tests cover occurrence mismatch/timezone, stale/foreign/contexted
scores, lost-ACK read-back, receipt basis and closed-entry validation. The native
reducer test uses a real Sunday League admission/solve and proves the prior six
capped days count. No haptic for silent external score publication; the existing
board completion haptics stay tied to the canonical gameplay acknowledgement.


### Global competition clock

A recurring Game Center leaderboard has a single real occurrence worldwide.
Canonical League admission, try expiry, weekly score, settlement and the
Photon capacity boundary therefore share UTC Monday–Sunday. Daily puzzles
and streaks still use the player's pinned civil calendar. The two modes can
intentionally have different days around local midnight. The League screen
labels the UTC cutoff, and provider proof rejects any non-UTC calendar or
different occurrence. No previously retained unversioned League week is
silently reinterpreted: equivalent old UTC boundaries can be upgraded in
place; a different historical calendar requires explicit recovery. Legacy
noncanonical gameplay is unchanged; there are no live canonical League users.
The provider remains disabled until actual configured IDs and signed
verification. No rating/reward thresholds are changed here.

### Verified closed occurrence settlement

This slice supersedes the temporary "verified standing only" hold: once the
configured internal GameKit adapter reads an **actual previous** recurring occurrence,
the exact canonical writer may settle that held played week. Configuration, signing,
and rollout remain unchanged and disabled. If the provider still exposes the old
occurrence as current at rollover, settlement waits for the previous occurrence to
become available; no writes or rank decisions from an open occurrence.

The adapter verifies the canonical ledger's exact full-week score, global UTC start
and end, configured rank/version board, account and persistent Game Center identity,
entry context/date/absolute seconds and population. A second read of the local row
plus immediate previous/next ranks must report the same row, rank and population:
every expected neighbor must be present once, have the correct week context and date,
and have a strictly faster/slower score as appropriate. A tied local placing,
skipped/missing/duplicate neighbor or inconsistent provider response is unverified.
No other player's identity is retained in the private canonical evidence. A single
participant may verify rank 1 without neighbors; no automatic promotion occurs.

Movement uses the existing rules-version fractions (top `(N-r)/N`, bottom
`(r-1)/N`, where N is the number of leagues and r is this league's ordinal). The
number of real promotion and demotion seats is floored separately using the actual
observed cohort population. Every remaining seat stays. This keeps the exact legacy
100-person distribution as a special case but adds no fake players, minimum cohort,
or invented extra threshold. For example, in expanded Comet with 17 participants,
13 rise, 3 stay, and 1 drops. For population 1, both floors are zero. Existing
inactivity behavior remains: a verified played week awards its next-league base
Vault Photons, doubles on first promotion to that destination only, and subsequent
fully missed weeks demote/drop membership with no reward. The final Core bonus
follows the updated membership. No pay-status input is consulted.

The proof (scope, board occurrence, exact ledger score, local entry, anonymous
adjacent ranks, cloud-observation date) and one `league-settlement:<week>` event
are attached to the same CAS revision as league movement, reward, achievement
events, and wallet. The reducer independently checks confirmed score ledger presence,
configured board mapping, current held week/rank/rules, exact full-week total and
proof age. Reusing an already-settled week, moving a different scope, mutable
provider row, or missing exact ledger event fails. The original pending operation
journal recovers a lost commit ACK without a second grant. Native host publishes
the confirmed projection only after CAS acknowledgement; the result screen uses
real ranked population or a no-play message, relative percentage bands and no
fixed 100-player claim in canonical mode. As before, silent background settlement
has no haptic; the player's Onward tap after acknowledged settlement retains the
existing outcome haptic.

Apple only exposes the player's most recent previous submitted occurrence for a
limited period. A skipped/unavailable occurrence, tie or missing proof remains
pending; after retention plus grace only the explicit later-occurrence no-contest
proof described below can close it without ranking. There is no guessed position,
expiry-based promotion or relegation of the held played week, synthetic settlement,
or credit on a failed proof. Solo wallet operation is independent of held ranking.
Evidence already committed before expiration remains canonical. Recovery of a
pending acknowledged transaction relies on the original immutable ledger receipt.
Provider read-back remains device-side and cannot prove remote players' clean
gameplay; signed GameKit occurrence/tie/retention and two-device CAS verification
are required before rollout.

New pure regression coverage exercises floor seats for small/huge populations,
first promotion and later repromotion rewards, inactivity demotion/drop, exact
closed proof, local ties, missing neighbors, wrong scope, stale evidence and explicit retention/no-contest handling.
Native reducer/committer regression covers actual confirmed score event, one
lost settlement acknowledgement, immutable proof recovery and 40 Vault Photons
credited just once for first Asteroid→Comet promotion.

### Canonical tiny Watch practice: live paired iPhone relay

This source slice supersedes the temporary unavailable-only Watch fence but does
**not** enable the shared rollout. The existing standalone watchOS practice app
and its local storage remain unchanged when rollout is false, including the
Debug lock-only test. Canonical mode mounts a different board-first screen and
never mounts or imports the legacy practice. The phone is the sole cloud writer.
It must be a signed internal TestFlight app with verified automatic Game Center/
private CloudKit authority and an activated, paired, installed and currently
reachable WatchConnectivity session. A previously authenticated phone may now
service an immediate Watch request after its normal foreground writer handoff
has completed. Apple documents that an active Watch's immediate sendMessageData
can wake a reachable iOS companion; each request gets a bounded UIKit execution
assertion, not a persistent daemon, and expires without a speculative reply.
A cold background launch must not create or migrate an account and may require
opening the phone app once. Independent/unreachable Watch, account switch, other
live device writer, active phone board, denied assertion or unavailable protected
storage/network fail closed. No independent Watch credentials, deferred write queue,
transferUserInfo, file transfer, application context or local fallback.
This is not standalone cellular Watch support; locked-phone reachability and
storage access must be verified on signed paired devices.
See Apple's [WatchConnectivity](https://developer.apple.com/documentation/watchconnectivity/transferring-data-with-watch-connectivity)
and [background execution time](https://developer.apple.com/documentation/uikit/extending-your-app-s-background-execution-time) documentation.

The Watch sends a random ephemeral client handshake; the phone binds a random
connection token to that client, the current canonical scope and writer epoch.
The phone checks live runtime/reachability on both ends of cloud awaits and
revokes the lease on account/connection/lifecycle transitions, assertion expiry
or phone board admission. No unrelated League publish is started by a Watch
reconnect. Any already submitted ambiguous operation uses the existing journal.
A single in-flight request contains only operation UUID, expected tiny revision
and attempt, and visible begin/tap/Crown-set/Undo/resume/pause/checkpoint action.
No Watch-supplied account, board, seed, score or elapsed duration is accepted.
Each admitted command's UUID and sorted encoded action digest are durable in
the existing scoped CAS ledger/journal; exact callbacks can read the same
confirmed state, conflicting IDs or stale attempts cannot replay. If connectivity
drops after a command has already been submitted, its original receipt may
commit; the next live handshake recovers that exact journal before returning
the acknowledged board. It never resends as a new command or force-takes a
different device's writer. On disconnection the Watch clears its in-memory
projection and waits for reconnect, rather than allowing actions or a local clock.

The account snapshot now has a distinct tiny-practice board/attempt/revision and
per-type completion counts. The phone generates tiny boards with the existing
TinyPuzzle engine, replays legal cell edits and Undo, and increments one count
only at an actual solve; the solve event keys the attempt. No regular mastery,
achievement, Photon, Daily, League or mock entitlement/reward is awarded.
Watch replies are compact validated display fields only (type, visible entries,
given/conflict indices, elapsed/Undo state, completion counts); no solution,
history, other account data or restorable canonical save. The existing maximal
board layout, Crown cell editing, menu/Undo gestures and rules remain visible
with confirmed feedback. An unfinished board needs explicit replacement.
Solo time uses acknowledged phone monotonic active intervals only; no timer until
first move or explicit Resume, bounded periodic live checkpoints, gaps over
15 seconds require reconnect, and the Watch displays confirmed elapsed time.
No haptic for a checkpoint, reconnect or silent background status. Confirmed
moves/Undo/solve use the existing Watch semantic haptics, never optimistic buzz.
Only local haptic preference can remain on the Watch.

Pure engine/lease/projection tests exercise all four tiny generators, stale
revision/attempt and invalid cells, solve once, explicit replacement, bounded
clock and no serialized solution/history. Native authority fake-CAS regression
tests successful handshake, stale lease refusal, exact repeated operation,
lost commit acknowledgement and recovered board without wallet/League/mastery
change. Linux static guard tests enforce immediate bounded paired
request/reply and no local data crossover. Signed physical iPhone/Watch
verification still required (the existing native simulator UI suite covers the
legacy branch while rollout is false); the real canonical pairing/latency,
background/lock, repeated Crown moves, account/device handoff, receive-after-loss,
and Watch UI geometry cannot be verified in this Linux workspace. No signing or
provider configuration has changed.


### Dormant internal signing and schema preparation (not authorization)

The phone-only template `ios/CanonicalInternal.entitlements` is selected by
XcodeGen only when both `LOGIVERSE_DEV_MODE=YES` and
`LOGIVERSE_CANONICAL_SIGNING=YES` are passed. Both settings default to NO;
the existing shared upload workflow still passes only the Dev setting for the
internal-only archive. Public, legacy, simulator, Watch and ordinary internal
archives retain their prior signing configuration (no canonical entitlements).
The phone's Info.plist container value is empty in those builds. The shared
source rollout remains false, independently of signing. No capability or
provisioning changes, provider setup, or runtime activation has been performed.

**Proposed exact internal-only container:**
`iCloud.com.mohanpednekar.logiverse.canonical-internal`. This is a proposed
identifier, not a claim it exists in the Apple account. The runtime requires
that exact Info.plist identifier, never the default or an arbitrary container.
Obtain approval and verify/register it for App ID
`com.mohanpednekar.logiverse` (same team as the existing iOS app) before
selecting the dormant template. The companion Watch App ID remains
`com.mohanpednekar.logiverse.watchkitapp`: it does not access CloudKit or
GameKit and needs no separate capability for the paired transport.

Apple setup still needed, subject to separate authorization:
1. Verify the existing iOS App ID and Game Center capability, including the
   App Store Connect Game Center app record. Enable Game Center if absent.
2. Register/verify exactly the isolated container above and associate it with
   the iOS App ID's iCloud **CloudKit** service. Do not select an existing
   production player container or add iCloud Documents/KVS.
3. Define the record types and fields in
   [canonical-internal-schema.json](canonical-internal-schema.json) using the
   CloudKit development schema; validate by exact record ID in the private
   custom zone, then deploy only this isolated container's schema to its
   Production environment (TestFlight uses distribution credentials).
   No public database records or public access grants are needed. The manifest
   is a reviewable specification, not a CloudKit Dashboard export/import
   format and has not been deployed. Existing code uses exact record IDs and
   server change tags, so no custom query indexes are required.
4. Regenerate/verify the iOS distribution provisioning profile for Game Center,
   CloudKit and that exact container. Keep the Watch profile and its bundle
   ID unchanged. A separate approved internal-only workflow update may add
   `LOGIVERSE_CANONICAL_SIGNING=YES` alongside the existing Dev setting.
   Do not set it account-wide or for release candidate/public builds.
5. Before any upload, inspect Xcode build settings for all four flag
   combinations and the exported phone and embedded Watch signing:
   `codesign -d --entitlements :- <app>` against the signed distribution
   archive and `security cms -D -i <app>/embedded.mobileprovision`.
   Confirm matching phone application ID/team, Game Center true, exactly the
   isolated container, CloudKit and Production environment; verify no canonical
   entitlements on the embedded Watch and ordinary public/default archives.
   The shared automatic export may refuse incomplete provisioning; do not
   bypass that rejection, alter certificates, or fall back to another container.

Official Apple references:
[Configuring iCloud services](https://developer.apple.com/documentation/xcode/configuring-icloud-services),
[Game Center entitlement and profile changes](https://developer.apple.com/help/account/reference/capability-entitlement-updates/),
[CKContainer identifier matching](https://developer.apple.com/documentation/cloudkit/ckcontainer/init(identifier:)),
[Schema deployment](https://developer.apple.com/documentation/cloudkit/deploying-an-icloud-container-s-schema),
[Entitlements diagnostics](https://developer.apple.com/documentation/bundleresources/diagnosing-issues-with-entitlements).

**Signed physical test checklist after separate runtime approval**, only on
a dedicated internal TestFlight build and test accounts:
- Fresh account startup on iPhone with Game Center and iCloud signed in,
  existing account reopens the same revision on iPad; absent service,
  wrong container or account change shows paused/unavailable rather than
  falling back to a local writable save.
- Legacy import prompts only when necessary; original file remains read-only.
  Same source cannot migrate to two Game Center identities under the same
  iCloud account; confirm wrong-account refusal and lost-create recovery.
- Two physical devices: solo attempt/move/solve/restart, paid mock receipt,
  refill/ad repeat and Daily/Voyage reward exactly once; simultaneous writer
  admission, device handoff, take-over fencing, disconnected actions denied,
  crash/lost acknowledgement at every write boundary; manual clock changes
  cannot shorten League duration. Inspect actual server record and ledger.
- Game Center competitive ranking remains unavailable unless the separate
  approved recurring board map, UTC schedule, ascending/keep-best policy and
  proof validation are configured. Do not invent rankings or rewards.
- Physical Apple Watch paired to authenticated iPhone: first foreground
  launch then lock/pocket phone, begin board, Crown/taps, Undo, solve and
  checkpoint; disconnect, timeout, alternate Watch pairing, phone force
  quit/relaunch, account swap, another device writer. Confirm no stale token,
  duplicate completion, local fallback or unrelated Photon/League mutation.
  Background wake and protected storage availability are not guaranteed.
- Run native visible UI suites plus explicit default-off distribution archive
  checks through the shared serialized Mac queue after approval. Simulator
  and Linux tests do not certify a signed Apple service or a physical pairing.

CloudKit (even with perfect client CAS) does not provide server-authoritative
puzzle validation against a modified client. Ledger growth/archival,
service quotas, data-protection behavior and tested recovery remain activation
criteria; this template is intentionally insufficient to enable rollout by itself.


### Fixed-route resume and independent solo wallet during held rank

The canonical GameModel now recognizes the original Daily, World and Voyage
tile route as an admitted resume if exactly one unfinished acknowledged session
matches its identity. It must have the existing operation UUID; invalid,
ambiguous or completed route data is rejected, not charged again. Native model
regressions open the same real fixed tile twice without a new receipt or debit.
The legacy branch is unchanged.

A closed played League week awaiting verified provider evidence remains held;
no next League round, promotion, demotion, invented rank, payout or auto-skip
is allowed. The solo wallet can continue independently in that interim even
after Apple expires old ranking evidence: accrue the last verified League
bonus only to its actual closing boundary, then use the ordinary plan's base
capacity while preserving all already accumulated Core excess and Vault
funds. The pending League page explains the hold. A subsequently verified
settlement applies real reward exactly once and changes capacity prospectively;
it must not recompute historical regeneration over intervening solo activity.
Unrecoverable ranking evidence uses the bounded no-contest policy below; solo
progress is not held hostage by it.


Canonical solo payment also restores the existing earned streak attempt and
World key choices. The real payment sheet passes the explicit selected option,
and the acknowledged reducer spends it atomically with the admitted attempt;
League rejects these options. Hints again show the paid location before the
free rule explanation. A persisted attempt-scoped capability for the first
stage permits exactly one deepening while the board remains unchanged,
including reconnect; it is revoked by board edits/restart/solve. The shared
rollout remains false and native phone/Watch additionally require the internal
Dev build condition; future flag changes alone cannot activate public archives.


### Bounded no-contest recovery for an inaccessible closed League occurrence

Apple's [recurring leaderboard documentation](https://developer.apple.com/documentation/gamekit/creating-recurring-leaderboards)
describes expired occurrence retention up to 30 days; its
[previous-occurrence API](https://developer.apple.com/documentation/gamekit/gkleaderboard/loadpreviousoccurrence(completionhandler:))
returns the player's last submitted expired occurrence or a most recent
fallback. An unrelated fallback before retention ends is not evidence of
expiry. A return after three weeks uses the original real rank proof or stays
held (solo play is independent).

After the exact UTC closing boundary plus **31 days** (30-day retention and
one day of propagation grace), the phone may close the held played week as
**No contest** only when authenticated GameKit successfully returns a later,
exact same-board weekly UTC occurrence twice as its previous occurrence, and
also a valid active current occurrence. The later closed predecessor must
end no later than the start of that current occurrence. A fresh trusted
CloudKit observation and current writer/scope/ledger validation bind the
proof to that held score; the reducer revalidates it within 30 seconds.
A network/authentication error, nil result, malformed identifier/date,
wrong recurrence, tie, missing entry or failure to validate the source
never creates a no-contest result. If Apple actually returns the matching
closed occurrence, validate its genuine rank, current evidence and neighbors
first, regardless of ordinary expected retention.

No contest has its own immutable evidence field and the same exactly-once
weekly settlement event as verified ranking, plus a no-contest event.
The original acknowledged score remains in the ledger. The played week
has no LeagueResult ranked row, population, promotion/demotion, advancement
achievement or reward; the last verified league carries forward unchanged
for that played week. Existing deterministic inactivity rules apply only
to later empty weeks (including dropping after a missed Asteroid week).
The solo wallet does not re-credit old Core regeneration or Vault Photons.
Current-week competition reopens after those inactivity transitions, and
a later actual promotion still observes the existing first-promotion record.
The League UI explains the historical no-contest explicitly without a
fabricated rank. Transient errors and ineligible evidence keep the old
played week held; a matching later genuine proof cannot overwrite an
already-confirmed no-contest receipt, or vice versa.

The normal Rollout flag remains false and provider configuration is unchanged.
Pure tests cover 3-week hold, grace-boundary, wrong/malformed occurrence, stale
proof, genuine rank preference, no rank/reward for the held week, subsequent
inactivity and first-promotion accounting. Native fake-CAS coverage includes
network/outage refresh staying held, lost settlement acknowledgement,
exactly-once proof/reward behavior and resuming the current week's real
free League attempt. Signed-device tests must exercise Game Center's actual
previous-occurrence fallback using a configured internal recurring board
and the same authenticated player; artificial SDK errors alone do not
certify successful real provider fallback.
