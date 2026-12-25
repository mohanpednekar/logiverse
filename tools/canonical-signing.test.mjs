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
test('canonical signing and map are selected by both explicit internal flags; public and default archives unchanged', () => {
  assert.equal(setting(project, 'LOGIVERSE_DEV_MODE'), 'NO');
  assert.equal(setting(project, 'LOGIVERSE_CANONICAL_SIGNING'), 'NO');
  assert.equal(setting(phone, 'CODE_SIGN_ENTITLEMENTS'), '$(LOGIVERSE_CANONICAL_ENTITLEMENTS_$(LOGIVERSE_DEV_MODE)_$(LOGIVERSE_CANONICAL_SIGNING))');
  assert.equal(setting(phone, 'LOGIVERSE_CANONICAL_CONTAINER_EFFECTIVE'), '$(LOGIVERSE_CANONICAL_CONTAINER_$(LOGIVERSE_DEV_MODE)_$(LOGIVERSE_CANONICAL_SIGNING))');
  for (const dev of ['NO', 'YES']) for (const sign of ['NO', 'YES']) {
    const enabled = dev === 'YES' && sign === 'YES';
    assert.equal(setting(phone, 'LOGIVERSE_CANONICAL_ENTITLEMENTS_' + dev + '_' + sign), enabled ? 'CanonicalInternal.entitlements' : 'Logiverse.entitlements');
    assert.equal(setting(phone, 'LOGIVERSE_CANONICAL_CONTAINER_' + dev + '_' + sign), enabled ? container : '');
    assert.equal(setting(phone, 'LOGIVERSE_CANONICAL_INTERNAL_CONDITION_' + dev + '_' + sign), enabled ? 'LOGIVERSE_CANONICAL_INTERNAL' : '');
  }
  assert.equal(setting(phone, 'LogiverseCanonicalContainer'), '$(LOGIVERSE_CANONICAL_CONTAINER_EFFECTIVE)');
  assert.match(setting(phone, 'SWIFT_ACTIVE_COMPILATION_CONDITIONS'), /\$\(LOGIVERSE_CANONICAL_INTERNAL_CONDITION_\$\(LOGIVERSE_DEV_MODE\)_\$\(LOGIVERSE_CANONICAL_SIGNING\)\)/);
  assert.doesNotMatch(project, /LogiverseCanonicalLeagueLeaderboards|LogiverseCanonicalLeagueAscendingBestVerified/);
  assert.match(read('PuzzleCore/Sources/PuzzleCore/CanonicalOnlineRollout.swift'), /public static let isEnabled = false/);
  for (const name of fs.readdirSync(new URL('.github/workflows/', repo))) {
    if (name === 'testflight.yml') continue;
    assert.doesNotMatch(read('.github/workflows/' + name), /LOGIVERSE_CANONICAL_SIGNING|verify-internal-cloudkit-container/);
  }
  const workflow = read('.github/workflows/testflight.yml');
  assert.match(workflow, /internal-only: \$\{\{ inputs\.internal_only \}\}/);
  assert.match(workflow, /internal-build-settings: \|-\n        LOGIVERSE_DEV_MODE=YES\n        LOGIVERSE_CANONICAL_SIGNING=YES\n/);
  assert.equal(setting(workflow, 'verify-internal-cloudkit-container'), container);
});
test('phone template grants only approved private CloudKit container and Game Center; Watch has no entitlement', () => {
  const plist = new URL('ios/CanonicalInternal.entitlements', repo).pathname;
  const entitlements = JSON.parse(execFileSync('python3', ['-c', 'import plistlib,json,sys; print(json.dumps(plistlib.load(open(sys.argv[1],"rb"))))', plist], {encoding:'utf8'}));
  assert.deepEqual(entitlements, {
    'com.apple.developer.game-center': true,
    'com.apple.developer.icloud-container-identifiers': [container],
    'com.apple.developer.icloud-services': ['CloudKit'],
    'com.apple.developer.icloud-container-environment': 'Production',
    'com.apple.developer.group-session': true,
    'keychain-access-groups': ['$(DEVELOPMENT_TEAM).com.mohanpednekar.logiverse.shared']
  });
  // Without the internal flags the phone carries only SharePlay and the group it shares with its
  // widgets; the widgets carry the group alone.
  for (const [name, extra] of [['ios/Logiverse.entitlements', {'com.apple.developer.group-session': true}],
    ['ios/LogiverseWidgets/LogiverseWidgets.entitlements', {}]]) {
    const file = new URL(name, repo).pathname;
    assert.deepEqual(JSON.parse(execFileSync('python3', ['-c', 'import plistlib,json,sys; print(json.dumps(plistlib.load(open(sys.argv[1],"rb"))))', file], {encoding:'utf8'})),
      {...extra, 'keychain-access-groups': ['$(DEVELOPMENT_TEAM).com.mohanpednekar.logiverse.shared']});
  }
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

test('provider has exactly the approved saved-identity board mapping, only compiled for signed internal phone', () => {
  const publisher = read('ios/PuzzleUniverse/Store/CanonicalGameCenterPublisher.swift');
  const configured = publisher.split('static func configured()')[1].split('func publish(')[0];
  const internal = configured.split('#if LOGIVERSE_DEV_MODE && LOGIVERSE_CANONICAL_INTERNAL')[1];
  assert.ok(internal);
  const [arm, fallback] = internal.split('#else');
  assert.match(fallback, /return nil\s+#endif/);
  const approved = {
    '1:1': 'logiverse.internal.league.v1.asteroid',
    '1:2': 'logiverse.internal.league.v1.comet',
    '1:3': 'logiverse.internal.league.v1.moon',
    '1:4': 'logiverse.internal.league.v1.planet',
    '1:5': 'logiverse.internal.league.v1.magnetar',
    '1:6': 'logiverse.internal.league.v1.pulsar',
    '1:7': 'logiverse.internal.league.v1.quasar',
    '1:8': 'logiverse.internal.league.v1.singularity',
    '2:1': 'logiverse.internal.league.v2.asteroid',
    '2:2': 'logiverse.internal.league.v2.comet',
    '2:3': 'logiverse.internal.league.v2.moon',
    '2:4': 'logiverse.internal.league.v2.planet',
    '2:5': 'logiverse.internal.league.v2.magnetar',
    '2:6': 'logiverse.internal.league.v2.pulsar',
    '2:7': 'logiverse.internal.league.v2.quasar',
    '2:8': 'logiverse.internal.league.v2.singularity',
    '2:9': 'logiverse.internal.league.v2.protostar',
    '2:10': 'logiverse.internal.league.v2.hypergiant',
  };
  const mapped = Object.fromEntries([...arm.matchAll(/"(\d+:\d+)": "(logiverse\.internal\.league\.v\d+\.[a-z]+)"/g)].map(match => [match[1], match[2]]));
  assert.deepEqual(mapped, approved);
  assert.equal(new Set(Object.values(mapped)).size, 18);
  assert.equal([...publisher.matchAll(/"logiverse\.internal\.league\./g)].length, 18);
  assert.match(arm, /CanonicalCloudRollout\.isEnabled, DevMode\.isCompiledIn/);
  assert.match(arm, /lastPathComponent == "sandboxReceipt"/);
  assert.match(arm, /LogiverseCanonicalContainer/);
  assert.match(arm, /CanonicalCloudRollout\.internalContainerIdentifier/);
  assert.match(arm, /boards\.count == 18, Set\(boards\.keys\) == expected/);
  assert.match(arm, /!boards\.values\.contains\(LeagueGameCenter\.weeklyLeaderboardID\)/);
  assert.doesNotMatch(publisher, /LogiverseCanonicalLeagueLeaderboards|LogiverseCanonicalLeagueAscendingBestVerified/);
});
