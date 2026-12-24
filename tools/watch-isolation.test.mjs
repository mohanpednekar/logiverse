import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
const repo = new URL('../', import.meta.url);
const read = name => fs.readFileSync(new URL(name, repo), 'utf8');
const watch = read('ios/LogiverseWatch/LogiverseWatchApp.swift');
const phone = read('ios/PuzzleUniverse/Store/CanonicalCloudStorage.swift');
const relay = read('ios/PuzzleUniverse/Store/CanonicalWatchPhoneRelay.swift');
const client = read('ios/LogiverseWatch/CanonicalWatchClient.swift');

test('shared rollout gate protects both Watch routes; no canonical local fallback', () => {
  assert.match(phone, /static let isEnabled = CanonicalOnlineRollout\.isEnabled && DevMode\.isCompiledIn/);
  assert.match(watch, /if WatchPracticeAccess\.isAllowed \{\s*TinyPuzzleView\(\)\s*\} else if WatchPracticeAccess\.onlineEnabled && !WatchPracticeAccess\.isForcedLocked \{\s*CanonicalTinyPuzzleView\(\)\s*\} else \{\s*WatchOnlineUnavailableView\(\)/);
  assert.match(watch, /onlineEnabled: onlineEnabled, forceLock: isForcedLocked/);
  assert.match(watch, /#if LOGIVERSE_DEV_MODE\s*CanonicalOnlineRollout\.isEnabled\s*#else\s*false/);
  assert.match(watch, /private func recordSolve\([^)]*\) \{\s*guard WatchPracticeAccess\.isAllowed/);
  assert.match(watch, /private func persist\(\) \{\s*guard WatchPracticeAccess\.isAllowed/);
  assert.match(watch, /private func commitCell\([^)]*\) \{\s*guard WatchPracticeAccess\.isAllowed/);
  assert.match(watch, /#if DEBUG\s*\/\/ Test may only tighten[\s\S]*?ProcessInfo[\s\S]*?#else\s*false/);
});
test('standalone Watch save never enters the phone canonical migration or shared ledger', () => {
  const swiftFiles = dir => fs.readdirSync(dir, {withFileTypes:true}).flatMap(e =>
    e.isDirectory() ? swiftFiles(path.join(dir, e.name)) : e.name.endsWith('.swift') ? [path.join(dir,e.name)] : []);
  const watchFiles = swiftFiles(new URL('ios/LogiverseWatch/',repo).pathname);
  for (const file of watchFiles) {
    const sw = fs.readFileSync(file,'utf8');
    assert.doesNotMatch(sw, /import (CloudKit|GameKit)|UserDefaults\(suiteName:|CanonicalStorage|CanonicalSoloAuthority|creditMockPhotons|submitScore/);
  }
  assert.doesNotMatch(client, /@AppStorage|UserDefaults|GameSession\(|\.transferUserInfo\(|\.updateApplicationContext\(|\.transferFile\(/);
  for (const file of swiftFiles(new URL('ios/PuzzleUniverse/',repo).pathname)) {
    assert.doesNotMatch(fs.readFileSync(file,'utf8'), /"tiny-puzzle-v1"|"tiny-solved-v1"/);
  }
  assert.match(read('ios/project.yml'), /INFOPLIST_KEY_WKRunsIndependentlyOfCompanionApp: YES/);
});
test('only immediate reachable request/reply reaches the authenticated live phone authority', () => {
  assert.match(client, /sendMessageData\(bytes\)/);
  assert.match(client, /replyClient == expectedClient, replyOperation == operation/);
  assert.match(relay, /state == \.active \|\| \(backgroundAllowed && state == \.background\)/);
  assert.match(relay, /beginBackgroundTask\(withName: "Canonical Watch request"\)/);
  assert.match(relay, /if self.epoch == expected \{ self.invalidateLink\(\) \}/);
  assert.match(relay, /return !replied && self.live\(session\)/);
  assert.match(relay, /guard background != \.invalid else \{ finish\(unavailable\); return \}/);
  const host = read('ios/PuzzleUniverse/Views/Root/CanonicalOnlineHost.swift');
  assert.match(host, /scenePhase == \.background, !expired, authority.phase == \.disconnected/);
  assert.match(host, /bindWatch\(authority, backgroundAllowed: true\)/);
  assert.match(host, /guard scenePhase == \.active else \{ return \}/);
  const authority = read('ios/PuzzleUniverse/Model/CanonicalSoloAuthority.swift');
  assert.match(authority, /await connect\(watchLink: link\)/);
  assert.match(authority, /if watchLink == nil \{ scheduleLeagueMirror\(\) \}/);
  assert.match(relay, /session.isPaired && session.isWatchAppInstalled && session.isReachable/);
  assert.match(relay, /authority.watchHello\(client: client, link: link\)/);
  assert.match(relay, /authority.watchOperation\(client: client, token: token, command: command, link: link\)/);
  assert.doesNotMatch(relay, /\.transferUserInfo\(|\.updateApplicationContext\(|\.transferFile\(/);
  assert.match(read('ios/PuzzleUniverse/Model/CanonicalSoloAuthority.swift'), /watchLease == lease/);
});
