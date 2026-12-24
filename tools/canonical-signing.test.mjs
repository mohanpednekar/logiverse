import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { execFileSync } from 'node:child_process';
const repo = new URL('../', import.meta.url);
const read = name => fs.readFileSync(new URL(name, repo), 'utf8');
const project = read('ios/project.yml');
const phone = project.split('  PuzzleUniverse:\n')[1].split('  LogiverseWatch:\n')[0];
const watch = project.split('  LogiverseWatch:\n')[1].split('  LogiverseWatchUITests:\n')[0];
const cloud = read('ios/PuzzleUniverse/Store/CanonicalCloudStorage.swift');
const schema = JSON.parse(read('docs/canonical-internal-schema.json'));
const container = 'iCloud.com.mohanpednekar.logiverse.canonical-internal';
const setting = (text, key) => {
  const line = text.split('\n').find(line => line.trimStart().startsWith(key + ': '));
  assert.ok(line, 'missing ' + key);
  return line.trim().slice(key.length + 2).replace(/^"|"$/g, '');
};
test('canonical sign template only selected by both explicit internal flags; all archive defaults unchanged', () => {
  assert.equal(setting(project, 'LOGIVERSE_DEV_MODE'), 'NO');
  assert.equal(setting(project, 'LOGIVERSE_CANONICAL_SIGNING'), 'NO');
  assert.equal(setting(phone, 'CODE_SIGN_ENTITLEMENTS'), '$(LOGIVERSE_CANONICAL_ENTITLEMENTS_$(LOGIVERSE_DEV_MODE)_$(LOGIVERSE_CANONICAL_SIGNING))');
  assert.equal(setting(phone, 'LOGIVERSE_CANONICAL_CONTAINER_EFFECTIVE'), '$(LOGIVERSE_CANONICAL_CONTAINER_$(LOGIVERSE_DEV_MODE)_$(LOGIVERSE_CANONICAL_SIGNING))');
  for (const dev of ['NO', 'YES']) for (const sign of ['NO', 'YES']) {
    const enabled = dev === 'YES' && sign === 'YES';
    assert.equal(setting(phone, 'LOGIVERSE_CANONICAL_ENTITLEMENTS_' + dev + '_' + sign), enabled ? 'CanonicalInternal.entitlements' : '');
    assert.equal(setting(phone, 'LOGIVERSE_CANONICAL_CONTAINER_' + dev + '_' + sign), enabled ? container : '');
  }
  assert.equal(setting(phone, 'LogiverseCanonicalContainer'), '$(LOGIVERSE_CANONICAL_CONTAINER_EFFECTIVE)');
  assert.match(read('PuzzleCore/Sources/PuzzleCore/CanonicalOnlineRollout.swift'), /public static let isEnabled = false/);
  for (const name of fs.readdirSync(new URL('.github/workflows/', repo))) {
    assert.doesNotMatch(read('.github/workflows/' + name), /LOGIVERSE_CANONICAL_SIGNING/);
  }
  assert.match(read('.github/workflows/testflight.yml'), /internal-build-settings: LOGIVERSE_DEV_MODE=YES/);
});
test('phone template grants only proposed private CloudKit container and Game Center; Watch has no entitlement', () => {
  const plist = new URL('ios/CanonicalInternal.entitlements', repo).pathname;
  const entitlements = JSON.parse(execFileSync('python3', ['-c', 'import plistlib,json,sys; print(json.dumps(plistlib.load(open(sys.argv[1],"rb"))))', plist], {encoding:'utf8'}));
  assert.deepEqual(entitlements, {
    'com.apple.developer.game-center': true,
    'com.apple.developer.icloud-container-identifiers': [container],
    'com.apple.developer.icloud-services': ['CloudKit'],
    'com.apple.developer.icloud-container-environment': 'Production'
  });
  assert.doesNotMatch(watch, /CODE_SIGN_ENTITLEMENTS|LogiverseCanonicalContainer|LOGIVERSE_CANONICAL/);
  assert.equal(setting(watch, 'LOGIVERSE_DEV_MODE_CONDITION_NO'), '');
  assert.equal(setting(watch, 'LOGIVERSE_DEV_MODE_CONDITION_YES'), 'LOGIVERSE_DEV_MODE');
  assert.ok(cloud.includes('internalContainerIdentifier = "' + container + '"'));
  assert.match(read('ios/PuzzleUniverse/Views/Root/CanonicalOnlineHost.swift'), /identifier == CanonicalCloudRollout.internalContainerIdentifier/);
  assert.doesNotMatch(cloud, /CKContainer\.default\(\)|publicCloudDatabase|sharedCloudDatabase/);
  assert.match(cloud, /container.privateCloudDatabase/);
});
test('private zone schema specification matches all authority records and fields', () => {
  assert.equal(schema.containerIdentifier, container);
  assert.equal(schema.database, 'private');
  assert.equal(schema.environment, 'Production');
  assert.ok(cloud.includes('zoneName: "' + schema.customZone + '"'));
  assert.deepEqual(Object.keys(schema.recordTypes).sort(), [...cloud.matchAll(/CKRecord\(recordType: "([^"]+)"/g)].map(match=>match[1]).sort());
  for (const {fields} of Object.values(schema.recordTypes)) {
    for (const field of Object.keys(fields)) assert.ok(cloud.includes('record["' + field + '"]'));
  }
  assert.deepEqual(schema.recordTypes.LogiverseCanonicalStateV1.fields, {schema:'Int64',payload:'Asset'});
  assert.deepEqual(schema.recordTypes.LogiverseCanonicalClockV1.fields, {nonce:'String'});
  assert.deepEqual(schema.recordTypes.LogiverseLegacyClaimV1.fields, {ownerScope:'Bytes'});
});
