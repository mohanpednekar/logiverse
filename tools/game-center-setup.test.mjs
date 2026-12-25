import assert from 'node:assert/strict';
import { generateKeyPairSync, verify } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { recurrenceStart, setUp, token } from './game-center-setup.mjs';

const catalog = JSON.parse(readFileSync(new URL('../PuzzleCore/Sources/PuzzleCore/Resources/gamecenter.json', import.meta.url), 'utf8'));

/** A tiny in-memory App Store Connect: remembers what was created and lists it back. */
function fakeConnect() {
  const made = [];
  let next = 0;
  const request = async (method, path, body) => {
    if (method === 'POST') {
      const item = { id: `id${++next}`, type: body.data.type, ...body.data };
      made.push(item);
      return { data: item };
    }
    if (path.startsWith('/v1/apps?')) return { data: [{ id: 'app1' }] };
    if (path === '/v1/apps/app1/gameCenterDetail') return { data: made.find((m) => m.type === 'gameCenterDetails') };
    const [, , , id, kind] = path.split('?')[0].split('/');
    const linked = (m) => Object.values(m.relationships ?? {}).some((r) => r.data.id === id);
    const type = { versions: /Versions$/, localizations: /Localizations$/ }[kind] ?? new RegExp(`^${kind}$`);
    return { data: made.filter((m) => type.test(m.type) && linked(m)) };
  };
  return { made, request };
}

const run = (server, apply) => setUp({ catalog, bundleId: 'com.example.app', request: server.request, apply, log: () => {} });

test('a dry run writes nothing', async () => {
  const server = fakeConnect();
  const result = await run(server, false);
  assert.ok(result.created > 0);
  assert.deepEqual(result.failures, []);
  assert.equal(server.made.length, 0);
});

test('applying creates every catalog item once, and running again adds nothing', async () => {
  const server = fakeConnect();
  const first = await run(server, true);
  assert.deepEqual(first.failures, []);
  const ids = (type) => server.made.filter((m) => m.type === type).map((m) => m.attributes.vendorIdentifier);
  assert.deepEqual(ids('gameCenterLeaderboards'), catalog.leaderboards.map((b) => b.id));
  assert.deepEqual(ids('gameCenterAchievements'), catalog.achievements.map((a) => a.id));
  assert.deepEqual(ids('gameCenterActivities'), catalog.activities.map((a) => a.id));
  assert.deepEqual(ids('gameCenterChallenges'), catalog.challenges.map((c) => c.id));
  const again = await run(server, true);
  assert.equal(again.created, 0);
});

test('recurring boards start at the next midnight or Monday', () => {
  const now = new Date('2026-12-24T18:00:00Z');
  assert.equal(recurrenceStart('daily', now), '2026-12-25T00:00:00+00:00');
  assert.equal(recurrenceStart('weekly', now), '2026-12-28T00:00:00+00:00');
  assert.equal(recurrenceStart('weekly', new Date('2026-12-28T00:00:00Z')), '2027-01-04T00:00:00+00:00');
});

test('the API token is a valid ES256 signature', () => {
  const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
  const jwt = token({ keyId: 'K', issuerId: 'I', key: privateKey.export({ type: 'pkcs8', format: 'pem' }) }, 1000);
  const [head, body, signature] = jwt.split('.');
  assert.ok(verify('sha256', Buffer.from(`${head}.${body}`), { key: publicKey, dsaEncoding: 'ieee-p1363' }, Buffer.from(signature, 'base64url')));
  assert.equal(JSON.parse(Buffer.from(body, 'base64url')).exp, 1900);
});
