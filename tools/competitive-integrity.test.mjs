import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const root = new URL('../ios/PuzzleUniverse/', import.meta.url);
const read = file => fs.readFileSync(new URL(file, root), 'utf8');
const swiftFiles = dir => fs.readdirSync(dir, { withFileTypes: true }).flatMap(entry =>
  entry.isDirectory() ? swiftFiles(path.join(dir, entry.name)) :
    entry.name.endsWith('.swift') ? [path.join(dir, entry.name)] : []);

test('only the verified canonical publisher can submit leaderboard scores', () => {
  const publishers = swiftFiles(root.pathname).filter(file =>
    /\bsubmitScore\s*\(/.test(fs.readFileSync(file, 'utf8')));
  assert.deepEqual(publishers.map(file => path.relative(root.pathname, file)), ['Store/CanonicalGameCenterPublisher.swift']);
  assert.doesNotMatch(read('Social/FriendScoreReporter.swift'), /import GameKit|submitScore|loadLeaderboards/);
  assert.doesNotMatch(read('Store/LeagueGameCenter.swift'), /import GameKit|submitScore|loadLeaderboards/);
});

test('normal local practice settles without synthetic wallet credit or Account testing writes', () => {
  const store = read('Model/ProgressStore.swift');
  assert.match(store, /allowSimulatedRewards: tenLeaguesNow/);
  assert.match(store, /private var permitsLeagueBenefits: Bool \{ isCanonicalCandidate \|\| saveKey == Self\.devSaveKey \}/);
  assert.match(store, /if !permitsLeagueBenefits \{\s*var updated = data\s*updated\.league = after\s*updated\.tokens = bank\(at: now\(\)\)/);
  assert.match(store, /private func reportLeagueResults[^\{]*\{\s*guard permitsLeagueBenefits/);
  assert.doesNotMatch(read('DevMode/DevPanelView.swift'), /AchievementGameCenter\.report|GKAchievement\.resetAchievements/);
  assert.match(read('Store/AchievementGameCenter.swift'), /category != \.leagues/);
});
