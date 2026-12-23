import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
const workflow = name => fs.readFileSync(new URL('../.github/workflows/' + name + '.yml', import.meta.url), 'utf8');
test('PR CI never uses a macOS runner', () => {
  assert.doesNotMatch(workflow('ci'), /runs-on:.*(?:macos|xcode)/);
  assert.match(workflow('codeql'), /inputs\.swift-only &&/);
  assert.match(workflow('codeql'), /github\.event_name == 'schedule' \|\| github\.event_name == 'workflow_dispatch'/);
});
test('TestFlight runs one chain at a time, started only by the conductor or by hand', () => {
  const tf = workflow('testflight');
  assert.doesNotMatch(tf, /^  pull_request:/m);
  assert.doesNotMatch(tf, /^  push:/m); // a merge must not start, queue behind or replace a chain
  assert.doesNotMatch(tf, /moved on|Main moved/i); // a started chain finishes its own commit
  assert.match(tf, /branch: \$\{\{ github\.event_name == 'workflow_dispatch' && github\.ref_name \|\| 'main' \}\}/);
  assert.match(tf, /^concurrency:\n  group: .*logiverse-macos.*\n  queue: single\n  cancel-in-progress: false/m);
  assert.equal((tf.match(/runs-on: \$\{\{ vars\.MAC_RUNNER \|\| 'macos-26' \}\}/g) ?? []).length, 1);
  assert.match(tf, /runner: \$\{\{ vars\.MAC_RUNNER \|\| 'macos-26' \}\}/);
  assert.doesNotMatch(tf, /xcode-27'?\s*$/m);
  assert.match(tf, /native-tests:\n[^\n]+\n    needs: preflight/);
  assert.doesNotMatch(tf, /still-current/);
  assert.match(tf, /swift-codeql:\n[^\n]+\n    needs: native-tests/);
  assert.match(tf, /testflight:\n    needs: \[preflight, native-tests, swift-codeql\]/);
  assert.match(tf, /needs\.native-tests\.result == 'success' && needs\.swift-codeql\.result == 'success'/);
});
test('No other Mac work can evict the pending TestFlight build', () => {
  assert.match(workflow('screenshots'), /group: logiverse-macos-screenshots\n/);
  assert.match(workflow('codeql'), /'logiverse-macos-codeql'/);
  for (const name of ['screenshots', 'codeql']) {
    assert.doesNotMatch(workflow(name), /group:.*logiverse-macos(?!-)/);
  }
});
test('A Swift scan called by TestFlight cannot wait on a standalone CodeQL run', () => {
  assert.match(workflow('codeql'), /group: codeql-.*inputs\.swift-only && format\('call-\{0\}', github\.run_id\)/);
});
test('The conductor starts the next chain only after the last one ends, and re-runs dropped jobs', () => {
  assert.ok(!fs.existsSync(new URL('../.github/workflows/mac-retry.yml', import.meta.url)));
  const c = workflow('testflight-conductor');
  assert.match(c, /workflow_run:\n    workflows: \[TestFlight\]\n    types: \[completed\]/);
  assert.match(c, /^  push:\n    branches: \[main\]/m);
  assert.match(c, /^  schedule:/m);
  assert.doesNotMatch(c, /runs-on:.*(?:macos|xcode)/);
  assert.doesNotMatch(c, /cancel-in-progress: true/);
  // The only run the conductor may cancel is one it just dispatched that picked up the wrong commit.
  assert.equal(c.split('/cancel"').length - 1, 1);
  assert.ok(c.includes('runs/$wrong/cancel"'));
  assert.match(c, /hasn't stopped; the next conductor looks again/);
  assert.match(c, /^  checks: read/m);
  assert.match(c, /annotations[\s\S]*not acquired by Runner/); // only GitHub's own drops are re-run
  assert.doesNotMatch(c, /since=/); // new runs are told apart by id, not by time
  assert.match(c, /commits\/testflight" --jq \.sha\)" == "\$head"/);
  assert.match(c, /\.head_sha == \$sha and \.conclusion == "success"/); // an uploaded commit is never re-run
  assert.match(c, /status != "completed"/); // nothing starts while a chain is in flight
  assert.match(c, /rerun-failed-jobs/);
  assert.doesNotMatch(c, /runs\/\$\w+\/rerun"/);
  assert.match(c, /MAX_ATTEMPTS: \d+/);
  assert.match(c, /git\/refs\/heads\/testflight/);
  assert.match(c, /workflows\/testflight\.yml\/dispatches/);
  // GitHub sends no workflow_run for token-dispatched runs, so each chain wakes the conductor itself.
  assert.match(workflow('testflight'), /hand-back:\n[\s\S]*if: \$\{\{ always\(\)[\s\S]*testflight-conductor\.yml\/dispatches[\s\S]*inputs\[after\]=\$GITHUB_RUN_ID/);
  assert.match(c, /inputs\.after/);
});
test('Screenshots wait on Linux while a TestFlight chain is in flight', () => {
  const s = workflow('screenshots');
  assert.match(s, /yield-to-testflight:\n[^\n]+\n    runs-on: ubuntu-latest/);
  assert.match(s, /ios-screenshots:\n[^\n]+\n    needs: yield-to-testflight/);
});
