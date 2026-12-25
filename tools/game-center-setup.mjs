// Creates the Game Center items in PuzzleCore's gamecenter.json in App Store Connect: leaderboards,
// achievements, activities and challenges. Safe to run again: it only adds what is missing and never
// changes or deletes what exists. Nothing is submitted for App Store review.
//
//   node tools/game-center-setup.mjs            # dry run: lists what would be created
//   node tools/game-center-setup.mjs --apply    # creates it
//
// Needs ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_P8 (the TestFlight upload key).
import { createPrivateKey, sign } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const api = 'https://api.appstoreconnect.apple.com';
const locale = 'en-US';

export function token({ keyId, issuerId, key }, now = Math.floor(Date.now() / 1000)) {
  const part = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const body = `${part({ alg: 'ES256', kid: keyId, typ: 'JWT' })}.${part({ iss: issuerId, iat: now, exp: now + 900, aud: 'appstoreconnect-v1' })}`;
  const signature = sign('sha256', Buffer.from(body), { key: createPrivateKey(key), dsaEncoding: 'ieee-p1363' });
  return `${body}.${signature.toString('base64url')}`;
}

/** When a recurring board starts: the next midnight UTC, or for weekly boards the next Monday. */
export function recurrenceStart(recurrence, now = new Date()) {
  const d = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
  d.setUTCDate(d.getUTCDate() + (recurrence === 'daily' ? 1 : (8 - d.getUTCDay()) % 7 || 7));
  return d.toISOString().replace('.000Z', '+00:00');
}

const one = (type, id) => ({ data: { type, id } });

export async function setUp({ catalog, bundleId, request, apply, log = console.log, now = new Date() }) {
  const failures = [];
  let created = 0;

  async function list(path) {
    const items = [];
    for (let next = path; next; ) {
      const page = await request('GET', next);
      items.push(...[page.data ?? []].flat());
      next = page.links?.next;
    }
    return items;
  }

  async function create(type, attributes, relationships, label) {
    created += 1;
    log(`${apply ? 'create' : 'would create'} ${label}`);
    if (!apply) return { id: `dry-run-${created}` };
    const body = { data: { type, attributes, relationships } };
    return (await request('POST', `/v1/${type}`, body)).data;
  }

  const [app] = await list(`/v1/apps?filter[bundleId]=${encodeURIComponent(bundleId)}`);
  if (!app) throw new Error(`No app with bundle id ${bundleId}`);
  let detail = (await request('GET', `/v1/apps/${app.id}/gameCenterDetail`, undefined, { allowMissing: true }))?.data;
  if (!detail) detail = await create('gameCenterDetails', {}, { app: one('apps', app.id) }, 'Game Center for the app');
  const existing = async (kind) => {
    if (detail.id.startsWith('dry-run-')) return new Map();
    const items = await list(`/v1/gameCenterDetails/${detail.id}/${kind}?limit=200`);
    return new Map(items.map((item) => [item.attributes.vendorIdentifier, item]));
  };
  const owner = { gameCenterDetail: one('gameCenterDetails', detail.id) };

  // Adds the item if it is missing, then its English text if that is missing.
  async function item(label, body) {
    try {
      await body();
    } catch (error) {
      failures.push(`${label}: ${error.message}`);
      log(`failed ${label}: ${error.message}`);
    }
  }
  async function localized(path, type, attributes, relationships, label) {
    const texts = path.includes('dry-run-') ? [] : await list(path);
    if (!texts.some((t) => t.attributes.locale === locale)) {
      await create(type, { locale, ...attributes }, relationships, `${label} (${locale} text)`);
    }
  }

  const boards = await existing('gameCenterLeaderboards');
  for (const board of catalog.leaderboards) {
    await item(board.id, async () => {
      let found = boards.get(board.id);
      if (!found) {
        const recurring = board.recurrence && {
          recurrenceStartDate: recurrenceStart(board.recurrence, now),
          // Apple only takes a duration written in time components.
          recurrenceDuration: board.recurrence === 'daily' ? 'PT24H' : 'PT168H',
          // Apple has no weekly rule: a week is seven days.
          recurrenceRule: `FREQ=DAILY;INTERVAL=${board.recurrence === 'daily' ? 1 : 7}`,
        };
        found = await create('gameCenterLeaderboards', {
          referenceName: board.name, vendorIdentifier: board.id, defaultFormatter: board.format,
          scoreSortType: board.sort, submissionType: 'BEST_SCORE', ...recurring,
        }, owner, `leaderboard ${board.id}`);
        boards.set(board.id, found);
      }
      await localized(`/v1/gameCenterLeaderboards/${found.id}/localizations`, 'gameCenterLeaderboardLocalizations',
        { name: board.name, description: board.description },
        { gameCenterLeaderboard: one('gameCenterLeaderboards', found.id) }, board.id);
    });
  }

  const achievements = await existing('gameCenterAchievements');
  for (const achievement of catalog.achievements) {
    await item(achievement.id, async () => {
      const found = achievements.get(achievement.id) ?? await create('gameCenterAchievements', {
        referenceName: achievement.title, vendorIdentifier: achievement.id, points: achievement.points,
        showBeforeEarned: true, repeatable: false,
      }, owner, `achievement ${achievement.id}`);
      await localized(`/v1/gameCenterAchievements/${found.id}/localizations`, 'gameCenterAchievementLocalizations',
        { name: achievement.title, beforeEarnedDescription: achievement.description, afterEarnedDescription: achievement.description },
        { gameCenterAchievement: one('gameCenterAchievements', found.id) }, achievement.id);
    });
  }

  // Activities and challenges hold their text on a version.
  async function versioned(entry, found, versions, versionType, parent, textType, label) {
    let version = found.id.startsWith('dry-run-') ? undefined : (await list(versions))[0];
    version ??= await create(versionType, {}, { [parent]: one(`${parent === 'activity' ? 'gameCenterActivities' : 'gameCenterChallenges'}`, found.id) }, `${label} version`);
    await localized(`/v1/${versionType}/${version.id}/localizations`, textType,
      { name: entry.name, description: entry.description }, { version: one(versionType, version.id) }, label);
  }

  await item('activities', async () => {
    const activities = await existing('gameCenterActivities');
    for (const activity of catalog.activities) {
      await item(activity.id, async () => {
        const found = activities.get(activity.id) ?? await create('gameCenterActivities', {
          referenceName: activity.name, vendorIdentifier: activity.id, playStyle: activity.playStyle,
          ...(activity.minPlayers && { minimumPlayersCount: activity.minPlayers, maximumPlayersCount: activity.maxPlayers }),
        }, owner, `activity ${activity.id}`);
        await versioned(activity, found, `/v1/gameCenterActivities/${found.id}/versions`, 'gameCenterActivityVersions',
          'activity', 'gameCenterActivityLocalizations', activity.id);
      });
    }
  });

  await item('challenges', async () => {
    const challenges = await existing('gameCenterChallenges');
    for (const challenge of catalog.challenges) {
      await item(challenge.id, async () => {
        const board = boards.get(challenge.leaderboard);
        if (!board) throw new Error(`leaderboard ${challenge.leaderboard} is missing`);
        const found = challenges.get(challenge.id) ?? await create('gameCenterChallenges', {
          referenceName: challenge.name, vendorIdentifier: challenge.id, challengeType: 'LEADERBOARD', repeatable: true,
        }, { ...owner, leaderboard: one('gameCenterLeaderboards', board.id) }, `challenge ${challenge.id}`);
        await versioned(challenge, found, `/v1/gameCenterChallenges/${found.id}/versions`, 'gameCenterChallengeVersions',
          'challenge', 'gameCenterChallengeLocalizations', challenge.id);
      });
    }
  });

  log(`${apply ? 'Created' : 'Would create'} ${created} item(s); ${failures.length} failed.`);
  return { created, failures };
}

export function client(credentials, fetcher = fetch) {
  return async (method, path, body, { allowMissing = false } = {}) => {
    const url = path.startsWith('http') ? path : api + path;
    if (!url.startsWith(`${api}/`)) throw new Error('Unexpected API address');
    const response = await fetcher(url, {
      method,
      headers: { Authorization: `Bearer ${token(credentials)}`, 'Content-Type': 'application/json' },
      body: body && JSON.stringify(body),
    });
    if (allowMissing && response.status === 404) return undefined;
    const json = await response.json().catch(() => ({}));
    if (!response.ok) {
      throw new Error(`${response.status} ${(json.errors ?? []).map((e) => e.detail ?? e.title).join('; ')}`);
    }
    return json;
  };
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  const { ASC_KEY_ID: keyId, ASC_ISSUER_ID: issuerId, ASC_KEY_P8: key } = process.env;
  if (!keyId || !issuerId || !key) throw new Error('Set ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_P8');
  const catalog = JSON.parse(readFileSync(new URL('../PuzzleCore/Sources/PuzzleCore/Resources/gamecenter.json', import.meta.url), 'utf8'));
  const { failures } = await setUp({
    catalog,
    bundleId: process.env.BUNDLE_ID || 'com.mohanpednekar.logiverse',
    request: client({ keyId, issuerId, key: key.includes('BEGIN') ? key : Buffer.from(key, 'base64').toString() }),
    apply: process.argv.includes('--apply'),
  });
  process.exitCode = failures.length ? 1 : 0;
}
