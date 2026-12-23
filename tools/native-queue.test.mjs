import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
const workflow = name => fs.readFileSync(new URL('../.github/workflows/' + name + '.yml', import.meta.url), 'utf8');
test('PR CI never uses a macOS runner', () => {
  assert.doesNotMatch(workflow('ci'), /runs-on:.*(?:macos|xcode)/);
  assert.match(workflow('codeql'), /inputs\.swift-only &&/);
  assert.match(workflow('codeql'), /github\.event_name == 'schedule' \|\| github\.event_name == 'workflow_dispatch'/);
});
test('TestFlight owns one latest-pending native build and does not run on PRs', () => {
  const tf = workflow('testflight');
  assert.doesNotMatch(tf, /^  pull_request:/m);
  assert.match(tf, /^concurrency:\n  group: .*logiverse-macos.*\n  queue: single\n  cancel-in-progress: false/m);
  assert.equal((tf.match(/runs-on: \$\{\{ vars\.MAC_RUNNER \|\| 'macos-26' \}\}/g) ?? []).length, 1);
  assert.match(tf, /runner: \$\{\{ vars\.MAC_RUNNER \|\| 'macos-26' \}\}/);
  assert.doesNotMatch(tf, /xcode-27'?\s*$/m);
  assert.match(tf, /native-tests:\n[^\n]+\n    needs: preflight/);
  assert.match(tf, /still-current:\n[^\n]+\n    needs: native-tests/);
  assert.match(tf, /swift-codeql:\n[^\n]+\n    needs: still-current/);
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
test('Dropped Mac jobs are retried from Linux, only for the newest main commit', () => {
  const retry = workflow('mac-retry');
  assert.match(retry, /workflow_run:\n    workflows: \[TestFlight\]/);
  assert.doesNotMatch(retry, /runs-on:.*(?:macos|xcode)/);
  assert.match(retry, /run_attempt == 1/);
  assert.match(retry, /rerun-failed-jobs/);
  assert.doesNotMatch(retry, /runs\/\$RUN_ID\/rerun"/);
  assert.match(retry, /not acquired by Runner/);
  assert.match(retry, /commits\/main/);
  assert.match(retry, /conclusion == "failure"/);
  assert.match(retry, /MAX_RETRIES: \d+/);
});
