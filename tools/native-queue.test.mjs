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
  assert.equal((tf.match(/runs-on: xcode-27/g) ?? []).length, 1);
  assert.match(tf, /native-tests:\n[^\n]+\n    needs: preflight/);
  assert.match(tf, /still-current:\n[^\n]+\n    needs: native-tests/);
  assert.match(tf, /swift-codeql:\n[^\n]+\n    needs: still-current/);
  assert.match(tf, /testflight:\n    needs: \[preflight, native-tests, swift-codeql\]/);
  assert.match(tf, /needs\.native-tests\.result == 'success' && needs\.swift-codeql\.result == 'success'/);
});
