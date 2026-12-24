// Creates the in-app purchases and subscriptions in store-products.json in App Store Connect:
// products, English text, availability and US prices (other territories follow Apple's matching
// prices). Safe to run again: it only adds what is missing and never changes or deletes what
// exists. Nothing is submitted for App Store review.
//
//   node tools/store-setup.mjs            # dry run: lists what would be created
//   node tools/store-setup.mjs --apply    # creates it
//
// Needs ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_P8 (the TestFlight upload key).
import { createPrivateKey, sign } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const api = 'https://api.appstoreconnect.apple.com';
const locale = 'en-US';
const baseTerritory = 'USA';

export function token({ keyId, issuerId, key }, now = Math.floor(Date.now() / 1000)) {
  const part = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const body = `${part({ alg: 'ES256', kid: keyId, typ: 'JWT' })}.${part({ iss: issuerId, iat: now, exp: now + 900, aud: 'appstoreconnect-v1' })}`;
  const signature = sign('sha256', Buffer.from(body), { key: createPrivateKey(key), dsaEncoding: 'ieee-p1363' });
  return `${body}.${signature.toString('base64url')}`;
}

const one = (type, id) => ({ data: { type, id } });

export async function setUp({ catalog, bundleId, request, apply, log = console.log }) {
  const failures = [];
  let created = 0;

  async function list(path) {
    const items = [];
    for (let next = path; next; ) {
      const page = await request('GET', next, undefined, { allowMissing: true });
      if (!page) break;
      items.push(...[page.data ?? []].flat());
      next = page.links?.next;
    }
    return items;
  }

  async function post(path, body, label) {
    created += 1;
    log(`${apply ? 'create' : 'would create'} ${label}`);
    if (!apply) return { id: `dry-run-${created}` };
    return (await request('POST', path, body)).data;
  }

  async function step(label, body) {
    try {
      await body();
    } catch (error) {
      failures.push(`${label}: ${error.message}`);
      log(`failed ${label}: ${error.message}`);
    }
  }

  // A product that doesn't exist yet (dry run) has nothing to read under it.
  const under = (id, path) => (id.startsWith('dry-run-') ? [] : list(path));

  const [app] = await list(`/v1/apps?filter[bundleId]=${encodeURIComponent(bundleId)}`);
  if (!app) throw new Error(`No app with bundle id ${bundleId}`);
  const territories = (await list('/v1/territories?limit=200')).map((t) => ({ type: 'territories', id: t.id }));
  const availability = { availableInNewTerritories: true };

  const purchases = new Map((await list(`/v1/apps/${app.id}/inAppPurchasesV2?limit=200`))
    .map((item) => [item.attributes.productId, item]));
  for (const product of catalog.purchases) {
    await step(product.productId, async () => {
      const found = purchases.get(product.productId) ?? await post('/v2/inAppPurchases', { data: {
        type: 'inAppPurchases',
        attributes: { name: product.name, productId: product.productId, inAppPurchaseType: product.type },
        relationships: { app: one('apps', app.id) },
      } }, `purchase ${product.productId}`);
      const relation = { inAppPurchaseV2: one('inAppPurchases', found.id) };

      const texts = await under(found.id, `/v2/inAppPurchases/${found.id}/inAppPurchaseLocalizations`);
      if (!texts.some((t) => t.attributes.locale === locale)) {
        await post('/v1/inAppPurchaseLocalizations', { data: {
          type: 'inAppPurchaseLocalizations',
          attributes: { locale, name: product.name, description: product.description }, relationships: relation,
        } }, `${product.productId} ${locale} text`);
      }
      const available = await under(found.id, `/v2/inAppPurchases/${found.id}/inAppPurchaseAvailability`);
      if (!available.length) {
        await post('/v1/inAppPurchaseAvailabilities', { data: {
          type: 'inAppPurchaseAvailabilities', attributes: availability,
          relationships: { inAppPurchase: one('inAppPurchases', found.id), availableTerritories: { data: territories } },
        } }, `${product.productId} availability`);
      }
      const [schedule] = await under(found.id, `/v2/inAppPurchases/${found.id}/iapPriceSchedule`);
      const prices = schedule ? await list(`/v1/inAppPurchasePriceSchedules/${schedule.id}/manualPrices?limit=1`) : [];
      if (!prices.length) {
        const label = `${product.productId} price $${product.price}`;
        let point;
        if (!found.id.startsWith('dry-run-')) {
          point = (await list(`/v2/inAppPurchases/${found.id}/pricePoints?filter[territory]=${baseTerritory}&limit=8000`))
            .find((p) => Number(p.attributes.customerPrice) === Number(product.price));
          if (!point) throw new Error(`no ${baseTerritory} price point for ${product.price}`);
        }
        const price = { type: 'inAppPurchasePrices', id: '${price}' };
        await post('/v1/inAppPurchasePriceSchedules', {
          data: {
            type: 'inAppPurchasePriceSchedules',
            relationships: {
              inAppPurchase: one('inAppPurchases', found.id),
              baseTerritory: one('territories', baseTerritory),
              manualPrices: { data: [price] },
            },
          },
          included: [{ ...price, attributes: { startDate: null }, relationships: {
            ...relation, inAppPurchasePricePoint: one('inAppPurchasePricePoints', point?.id),
          } }],
        }, label);
      }
    });
  }

  let group = (await list(`/v1/apps/${app.id}/subscriptionGroups?limit=200`))
    .find((g) => g.attributes.referenceName === catalog.subscriptionGroup.referenceName);
  await step('subscription group', async () => {
    group ??= await post('/v1/subscriptionGroups', { data: {
      type: 'subscriptionGroups', attributes: { referenceName: catalog.subscriptionGroup.referenceName },
      relationships: { app: one('apps', app.id) },
    } }, `subscription group ${catalog.subscriptionGroup.referenceName}`);
    const texts = await under(group.id, `/v1/subscriptionGroups/${group.id}/subscriptionGroupLocalizations`);
    if (!texts.some((t) => t.attributes.locale === locale)) {
      await post('/v1/subscriptionGroupLocalizations', { data: {
        type: 'subscriptionGroupLocalizations', attributes: { locale, name: catalog.subscriptionGroup.name },
        relationships: { subscriptionGroup: one('subscriptionGroups', group.id) },
      } }, `subscription group ${locale} text`);
    }
  });
  if (!group) return { created, failures };

  const subscriptions = new Map((await under(group.id, `/v1/subscriptionGroups/${group.id}/subscriptions?limit=200`))
    .map((item) => [item.attributes.productId, item]));
  for (const product of catalog.subscriptions) {
    await step(product.productId, async () => {
      // One level: monthly and annual give the same thing.
      const found = subscriptions.get(product.productId) ?? await post('/v1/subscriptions', { data: {
        type: 'subscriptions',
        attributes: { name: product.name, productId: product.productId, subscriptionPeriod: product.period, groupLevel: 1 },
        relationships: { group: one('subscriptionGroups', group.id) },
      } }, `subscription ${product.productId}`);
      const relation = { subscription: one('subscriptions', found.id) };

      const texts = await under(found.id, `/v1/subscriptions/${found.id}/subscriptionLocalizations`);
      if (!texts.some((t) => t.attributes.locale === locale)) {
        await post('/v1/subscriptionLocalizations', { data: {
          type: 'subscriptionLocalizations',
          attributes: { locale, name: product.name, description: product.description }, relationships: relation,
        } }, `${product.productId} ${locale} text`);
      }
      const available = await under(found.id, `/v1/subscriptions/${found.id}/subscriptionAvailability`);
      if (!available.length) {
        await post('/v1/subscriptionAvailabilities', { data: {
          type: 'subscriptionAvailabilities', attributes: availability,
          relationships: { ...relation, availableTerritories: { data: territories } },
        } }, `${product.productId} availability`);
      }

      if (found.id.startsWith('dry-run-')) {
        log(`would set ${product.productId} price $${product.price} in every territory`);
        return;
      }
      const priced = new Set((await list(`/v1/subscriptions/${found.id}/prices?include=territory&limit=200`))
        .map((p) => p.relationships?.territory?.data?.id));
      if (priced.size >= territories.length) return;
      const base = (await list(`/v1/subscriptions/${found.id}/pricePoints?filter[territory]=${baseTerritory}&limit=8000`))
        .find((p) => Number(p.attributes.customerPrice) === Number(product.price));
      if (!base) throw new Error(`no ${baseTerritory} price point for ${product.price}`);
      const equal = await list(`/v1/subscriptionPricePoints/${base.id}/equalizations?include=territory&limit=200`);
      for (const [territory, point] of [[baseTerritory, base], ...equal.map((p) => [p.relationships?.territory?.data?.id, p])]) {
        if (priced.has(territory)) continue;
        priced.add(territory);
        await post('/v1/subscriptionPrices', { data: {
          type: 'subscriptionPrices',
          relationships: { ...relation, subscriptionPricePoint: one('subscriptionPricePoints', point.id) },
        } }, `${product.productId} price in ${territory}`);
      }
    });
  }

  return { created, failures };
}

function client(credentials) {
  return async function request(method, path, body, { allowMissing = false } = {}) {
    for (let attempt = 1; ; attempt += 1) {
      const response = await fetch(path.startsWith('http') ? path : api + path, {
        method,
        headers: { Authorization: `Bearer ${token(credentials)}`, ...(body && { 'Content-Type': 'application/json' }) },
        body: body && JSON.stringify(body),
      });
      if (response.status === 429 && attempt < 5) {
        await new Promise((resolve) => setTimeout(resolve, attempt * 20_000));
        continue;
      }
      if (response.status === 404 && allowMissing) return null;
      const text = await response.text();
      if (!response.ok) {
        let detail = text;
        try { detail = JSON.parse(text).errors.map((e) => e.detail ?? e.title).join('; '); } catch { /* not JSON */ }
        throw new Error(`${method} ${path.split('?')[0]}: ${response.status} ${detail}`);
      }
      return text ? JSON.parse(text) : {};
    }
  };
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const { ASC_KEY_ID: keyId, ASC_ISSUER_ID: issuerId, ASC_KEY_P8: key, BUNDLE_ID } = process.env;
  if (!keyId || !issuerId || !key) throw new Error('Set ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_P8');
  const catalog = JSON.parse(readFileSync(new URL('./store-products.json', import.meta.url)));
  const apply = process.argv.includes('--apply');
  const { created, failures } = await setUp({
    catalog, apply, bundleId: BUNDLE_ID || 'com.mohanpednekar.logiverse', request: client({ keyId, issuerId, key }),
  });
  console.log(`${apply ? 'Created' : 'Would create'} ${created} item(s); ${failures.length} failed.`);
  if (failures.length) process.exit(1);
}
