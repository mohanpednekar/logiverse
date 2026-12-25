import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { setUp } from './store-setup.mjs';

const read = (path) => readFileSync(new URL(path, import.meta.url), 'utf8');
const catalog = JSON.parse(read('./store-products.json'));

/** A tiny App Store Connect: an app, two territories, and whatever gets posted. */
function store() {
  const posts = [];
  const rows = new Map();
  let next = 0;
  const add = (path, row) => rows.set(path, [...(rows.get(path) ?? []), row]);
  const request = async (method, path, body) => {
    const [route] = path.split('?');
    if (method === 'POST') {
      posts.push({ path, body });
      const data = { ...body.data, id: `id${(next += 1)}` };
      const owner = Object.values(data.relationships)[0]?.data?.id;
      if (path === '/v2/inAppPurchases') add('/v1/apps/app/inAppPurchasesV2', data);
      if (path === '/v1/inAppPurchaseLocalizations') add(`/v2/inAppPurchases/${owner}/inAppPurchaseLocalizations`, data);
      if (path === '/v1/inAppPurchaseAvailabilities') add(`/v2/inAppPurchases/${owner}/inAppPurchaseAvailability`, data);
      if (path === '/v1/inAppPurchasePriceSchedules') {
        add(`/v2/inAppPurchases/${owner}/iapPriceSchedule`, data);
        add(`/v1/inAppPurchasePriceSchedules/${data.id}/manualPrices`, data);
      }
      if (path === '/v1/subscriptionGroups') add('/v1/apps/app/subscriptionGroups', data);
      if (path === '/v1/subscriptionGroupLocalizations') add(`/v1/subscriptionGroups/${owner}/subscriptionGroupLocalizations`, data);
      if (path === '/v1/subscriptions') add(`/v1/subscriptionGroups/${data.relationships.group.data.id}/subscriptions`, data);
      if (path === '/v1/subscriptionLocalizations') add(`/v1/subscriptions/${owner}/subscriptionLocalizations`, data);
      if (path === '/v1/subscriptionAvailabilities') add(`/v1/subscriptions/${owner}/subscriptionAvailability`, data);
      if (path === '/v1/subscriptionPrices') {
        const territory = data.relationships.subscriptionPricePoint.data.id.split(':')[1];
        add(`/v1/subscriptions/${owner}/prices`, { relationships: { territory: { data: { id: territory } } } });
      }
      return { data };
    }
    if (route === '/v1/apps') return { data: [{ id: 'app' }] };
    if (route === '/v1/territories') return { data: [{ id: 'USA' }, { id: 'IND' }] };
    const prices = ['0.99', '2.99', '3.99', '9.99', '24.99'];
    if (route.endsWith('/pricePoints')) {
      return { data: prices.map((p) => ({ id: `${p}:USA`, attributes: { customerPrice: p } })) };
    }
    if (route.endsWith('/equalizations')) {
      return { data: [{ id: `${route.split('/')[3].split(':')[0]}:IND`, relationships: { territory: { data: { id: 'IND' } } } }] };
    }
    return { data: rows.get(route) ?? [] };
  };
  return { posts, request };
}

const run = (fake, apply) => setUp({ catalog, bundleId: 'b', request: fake.request, apply, log: () => {} });

test('a dry run posts nothing', async () => {
  const fake = store();
  const { created, failures } = await run(fake, false);
  assert.deepEqual(failures, []);
  assert.ok(created > 0);
  assert.equal(fake.posts.length, 0);
});

test('applying creates every product once', async () => {
  const fake = store();
  const first = await run(fake, true);
  assert.deepEqual(first.failures, []);
  const count = (path) => fake.posts.filter((p) => p.path === path).length;
  assert.equal(count('/v2/inAppPurchases'), 4);
  assert.equal(count('/v1/inAppPurchasePriceSchedules'), 4);
  assert.equal(count('/v1/subscriptions'), 2);
  assert.equal(count('/v1/subscriptionPrices'), 4);
  const again = await run(fake, true);
  assert.equal(again.created, 0);
});

test('the catalog is what the app sells', () => {
  const ids = [...catalog.subscriptions, ...catalog.purchases].map((p) => p.productId).sort();
  const { products } = JSON.parse(read('../PuzzleCore/Sources/PuzzleCore/Resources/store.json'));
  const photons = ['glimmer', 'beam', 'flare'].map((p) => `com.mohanpednekar.logiverse.photons.${p}`);
  assert.deepEqual(ids, [products.plusMonthly, products.plusYearly, products.odyssey, ...photons].sort());
  for (const product of [...catalog.subscriptions, ...catalog.purchases]) {
    assert.ok(product.name.length <= 30, product.name);
    assert.ok(product.description.length <= 45, product.description);
  }
});
