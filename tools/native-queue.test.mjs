import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
const root=new URL('../.github/workflows/',import.meta.url);
const workflow=name=>fs.readFileSync(new URL(name+'.yml',root),'utf8');
const direct=['testflight','native-validation','swift-review','screenshots'];
test('PR checks stay Linux-only and direct CodeQL never includes Swift',()=>{
  assert.doesNotMatch(workflow('ci'),/runs-on:.*(?:macos|xcode)/);
  const c=workflow('codeql');
  assert.match(c,/inputs\.swift-only && '\[\{"language":"swift"/);
  assert.doesNotMatch(c,/github\.event_name == 'schedule'|^  schedule:/m);
});
test('all native dispatch entrypoints have an exact Linux admission prerequisite',()=>{
  for(const name of direct){
    const w=workflow(name);
    assert.match(w,/^run-name: macq:\$\{\{ inputs\.queue_id \}\}/m);
    assert.match(w,/^  workflow_dispatch:/m);
    assert.doesNotMatch(w,/^  (pull_request|push|schedule|workflow_run):/m);
    assert.match(w,/admission:\n    runs-on: ubuntu-latest[\s\S]*actions\/mac-admission@main/);
    assert.match(w,/attempt: \$\{\{ steps\.admit\.outputs\.attempt \}\}/);
    assert.match(w,/needs\.admission\.outputs\.attempt == format\('\{0\}', github\.run_attempt\)/);
    assert.match(w,/expected-sha: \$\{\{ inputs\.expected_sha \}\}/);
  }
  for(const [file,job] of [['testflight','preflight'],['native-validation','pin'],['swift-review','swift'],['screenshots','ios-screenshots']]){
    assert.match(workflow(file),new RegExp(job+':\\n(?:[^\\n]+\\n)?    needs: admission'));
  }
  const retired=workflow('testflight-conductor');
  assert.doesNotMatch(retired,/^  (push|schedule|workflow_run):|gh api|rerun-failed-jobs|runs-on:.*macos/m);
  assert.match(retired,/intentionally a no-op/);
});
test('fast Dev waits exact Linux checks only; candidate retains full native and Swift gates',()=>{
  const tf=workflow('testflight');
  assert.match(tf,/for workflow in ci\.yml codeql\.yml/);
  assert.match(tf,/native-tests:\n    needs: \[admission, preflight\]\n    if: .*needs\.preflight\.outputs\.ship == 'true' && !inputs\.internal_only/);
  assert.match(tf,/swift-codeql:\n[\s\S]*needs: \[admission, native-tests\][\s\S]*!inputs\.internal_only/);
  assert.match(tf,/inputs\.internal_only \|\| \(needs\.native-tests\.result == 'success' && needs\.swift-codeql\.result == 'success'\)/);
  assert.match(tf,/pinned-sha: \$\{\{ inputs\.expected_sha \}\}/);
  assert.match(tf,/admitted-attempt: \$\{\{ needs\.admission\.outputs\.attempt \}\}/);
  assert.match(tf,/verify-watch-companion: true/);
  assert.doesNotMatch(tf,/nightly-group:|wait-for-workflows:|hand-back:/);
});
test('nightly tests the exact confirmed receipt and only promotes that version/build on success',()=>{
  const daily=workflow('native-validation');
  assert.match(daily,/pin-dev-receipt@main/);
  assert.match(daily,/source_sha: \$\{\{ needs\.pin\.outputs\.sha \}\}/);
  assert.match(daily,/needs\.native-tests\.result == 'success' && !inputs\.capture_watch/);
  assert.match(daily,/command: promote-exact[\s\S]*version: \$\{\{ needs\.pin\.outputs\.version \}\}\n          build: \$\{\{ needs\.pin\.outputs\.build \}\}/);
  assert.doesNotMatch(daily,/ios-testflight\.yml|promote-nightly/);
});
test('native suite is one reusable job, exact checkout, full iPhone and Watch tests; screenshots on demand',()=>{
  const n=workflow('native-tests');
  assert.match(n,/^  workflow_call:/m);
  assert.match(n,/if: inputs\.admitted_attempt == format\('\{0\}', github\.run_attempt\)/);
  assert.doesNotMatch(n,/^  (push|schedule|workflow_dispatch|pull_request):/m);
  assert.equal((n.match(/runs-on:.*macos/g)||[]).length,1);
  assert.match(n,/git merge-base --is-ancestor/); assert.match(n,/git checkout --detach/);
  assert.match(n,/Test iOS session persistence and visible gameplay/);
  assert.match(n,/Test tiny puzzles on Apple Watch/);
  assert.match(n,/Export native Watch screenshots on request\n        if: inputs\.capture_watch && always\(\)/);
  assert.match(n,/if: failure\(\)[\s\S]*name: native-failure-logs/);
});

test('on-demand screenshot tour bounds the runner, shuts down each simulator and saves failure logs',()=>{
  const s=workflow('screenshots');
  assert.match(s,/timeout-minutes: 180/);
  assert.match(s,/xcrun simctl shutdown "\$udid" < \/dev\/null/);
  assert.match(s,/python3 tools\/export_tour_screenshots.py[\s\S]*xcrun simctl shutdown/);
  assert.match(s,/if: failure\(\)[\s\S]*name: tour-failure-logs/);
  assert.match(s,/tail -n 80 "\$RUNNER_TEMP\/tour-\$label.log"/);
  assert.match(s,/exit \$status/);
});
