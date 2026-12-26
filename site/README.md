# Logiverse public landing

`site/` is the standalone information/status landing. Its Web & PWA link intentionally says Coming soon unless the game is included in the same verified deployment. Native statuses remain independent: the Logiverse Public TestFlight invitation is `https://testflight.apple.com/join/m3GSMwXt`; do not mark it available until an eligible build actually passes external review. App Store ID 6850096178 is not released.

## Stage the complete web beta

Use the exact static `logiverse-web-preview` artifact from a **fully green** web-preview run (including the nested Chromium/WebKit deployment gate). Verify the downloaded Actions ZIP digest against that run's artifact digest and extract it into a separate directory (for example `web/dist`). Record the SHA-256 of its generated `service-worker.js` and `_headers` as trusted inputs from that verified artifact. Do not use a stale preview or regenerate the worker after testing.

From the repository root, run:

```sh
node tools/assemble-site.mjs --ready --site site --web web/dist \
  --out /tmp/logiverse-public-beta \
  --worker-sha256 VERIFIED_WORKER_SHA256 \
  --headers-sha256 VERIFIED_HEADERS_SHA256
```

Choose a fresh output directory with an existing parent, outside both input trees. This command does **not** upload, deploy or change the source landing. It verifies the trusted worker/headers, every runtime SHA-256, the compressed WASM round-trip digest, and the 25 MiB per-asset limit; rejects missing, stale or unsafe files; and atomically stages the landing and exact runtime under `/web/`. Only the staged landing copy changes to Play web beta. It keeps the global landing CSP, detaches overlapping rules for `/web/*` before applying the exact generated narrower policy, inherits global nosniff, and excludes unused package metadata and the nested generated `_headers`. No new service, backend, account, live ads or purchases.

For the verified 25 Dec artifact 17829981910 (run 51737487266, head 8eabdd68f3e76400ecd711ede421dd69096365c2), the trusted values are:

- Worker: `36740a5021e773f7a068e11fcfc3528527c2181ae003f29ec8d2460804171389`
- Headers: `572f1a705ff009352943a63490905e87c33bafba5c08165ffc7f82246ad7c521`

Use new trusted values for subsequent checked artifacts.

Focused assembly tests: `node --test tools/site-assembly.test.mjs` (also run in Linux Script tests). The owner still controls publishing to the existing Cloudflare Pages/custom HTTPS domain. Before switching any portfolio links, verify the actual public `/web/` path, single effective CSP, WASM gameplay, local save/reload and installable manifest. Do not claim physical iOS home-screen installation from Linux tests. Once an assembled beta is deployed, do not overwrite it via a plain status-only `site/` deployment; reassemble each web/landing release from its verified artifact.

The privacy page covers the informational website and browser beta where available, with local saves/cache, no account, no live advertising/purchases, and independent local practice. Native privacy/distribution status remains separate.

## Automatic updates

The Linux **Logiverse web preview** workflow now checks each relevant main update as a public-beta candidate, runs the real Swift engine and visible browser tests, and stages the exact checked runtime with this assembler. An internal experiment cannot pass the assembly gate. After all browser gates and assembly succeed, a separate, write-scoped job updates only the generated `web-public` hosting branch. The `public/` directory is the Cloudflare Pages output, with no build command or backend. Cloudflare should use that branch for production and disable preview builds from unrelated source branches. Never publish source `site/` alone or configure a raw main deployment.

The generated `/web/release-features.json` records the checked source commit and public beta eligibility. Both clients use the released PuzzleCore catalogue; the browser omits internal puzzles, dev controls, mock or real purchases, test/live ads, native sync and ranked competition. Local practice remains separate from official rankings. Public iOS beta timing and native-only capabilities are independent. A main update that fails any web gate leaves the last public artifact intact.
