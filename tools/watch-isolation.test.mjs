import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
const repo = new URL('../', import.meta.url);
const read = name => fs.readFileSync(new URL(name, repo), 'utf8');
const watch = read('ios/LogiverseWatch/LogiverseWatchApp.swift');
const phone = read('ios/PuzzleUniverse/Store/CanonicalCloudStorage.swift');

test('one rollout gate protects both native targets; Watch has no writable local fallback', () => {
  assert.match(phone, /static let isEnabled = CanonicalOnlineRollout\.isEnabled/);
  assert.match(watch, /if WatchPracticeAccess\.isAllowed \{\s*TinyPuzzleView\(\)\s*\} else \{\s*WatchOnlineUnavailableView\(\)/);
  assert.match(watch, /onlineEnabled: CanonicalOnlineRollout\.isEnabled, forceLock: forceLock/);
  assert.match(watch, /private func recordSolve\([^)]*\) \{\s*guard WatchPracticeAccess\.isAllowed/);
  assert.match(watch, /private func persist\(\) \{\s*guard WatchPracticeAccess\.isAllowed/);
  assert.match(watch, /private func commitCell\([^)]*\) \{\s*guard WatchPracticeAccess\.isAllowed/);
  assert.match(watch, /#if DEBUG\s*\/\/ Test may only tighten[\s\S]*?forceLock = ProcessInfo[\s\S]*?#else\s*let forceLock = false/);
});
test('standalone Watch save never enters the phone canonical migration or shared ledger', () => {
  const swiftFiles = dir => fs.readdirSync(dir, {withFileTypes:true}).flatMap(e =>
    e.isDirectory() ? swiftFiles(path.join(dir, e.name)) : e.name.endsWith('.swift') ? [path.join(dir,e.name)] : []);
  const watchFiles = swiftFiles(new URL('ios/LogiverseWatch/',repo).pathname);
  for (const file of watchFiles) {
    const sw = fs.readFileSync(file,'utf8');
    assert.doesNotMatch(sw, /import (CloudKit|GameKit|WatchConnectivity)|WCSession|UserDefaults\(suiteName:|CanonicalStorage|CanonicalSoloAuthority|creditMockPhotons|submitScore/);
  }
  for (const file of swiftFiles(new URL('ios/PuzzleUniverse/',repo).pathname)) {
    assert.doesNotMatch(fs.readFileSync(file,'utf8'), /"tiny-puzzle-v1"|"tiny-solved-v1"/);
  }
  assert.match(read('ios/project.yml'), /INFOPLIST_KEY_WKRunsIndependentlyOfCompanionApp: YES/);
});
