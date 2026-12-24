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

`ios/project.yml` currently contains neither Game Center nor iCloud CloudKit entitlements.
The existing Game Center league/achievement helpers are disabled, and its authentication
handler would conflict with a single canonical identity handler if enabled independently.
The independently running Watch target also requires a safe online lifecycle, not an
offline copy of the phone's canonical save. Set up/verify the private iCloud container and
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
