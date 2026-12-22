# Logiverse: notes for Codex and other coding agents

This file is for agents that don't load Claude Code's settings. Everything that applies to this repo is in
[CLAUDE.md](CLAUDE.md): read it first and follow it. The owner's rules for every repo live in
[mohanpednekar/.github](https://github.com/mohanpednekar/.github) (`plugins/basics/BASICS.md`). Claude Code loads
them automatically, so the ones that matter most for you are repeated below.

## Adversarial review on every PR

This section is for PRs you write. When you are the reviewer inside the `cross-review` workflow, follow that
workflow's brief (adversarial or normal) instead.

- Open every PR as a draft.
- After the final commit (nothing further planned, tests green), review that head commit adversarially before
  marking the PR ready. Presume the diff holds at least one defect and look for it. Check the PR's claims
  against the code, try the inputs and sequences that would break each changed behaviour, and run the tests.
  The method is in `plugins/basics/agents/code-reviewer.md` in mohanpednekar/.github.
- Post the verdict as a PR comment, ending with this marker for the full head commit:
  `<!-- adversarial-review sha=<full-head-oid> verdict=APPROVE|NEEDS_CHANGES|BLOCK -->`
- `APPROVE`: mark the PR ready. `NEEDS_CHANGES` or `BLOCK`: fix what you confirmed, then review the new head
  again. A new commit needs a new review, so the marker always matches the current head.
- This is on top of any automated review CI runs, such as the `cross-review` check where Claude reviews Codex's
  PRs and Codex reviews Claude's. The marker is a record, not a GitHub approval.

## Shipping

Merge once every required check passes and the current head has an `APPROVE` marker; a draft is never merged.
Merging to `main` ships to internal TestFlight only. Releasing to the App Store or any public channel always
needs the owner's explicit word.
