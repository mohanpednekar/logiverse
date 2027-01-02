# Shared picture-jigsaw BridgeJS browser proof (test only)

This is an isolated engineering fixture, not a playable product route or catalogue
entry. It compiles the actual shared `PuzzleMechanics` from protected revision
`eca562f252a13466415851c71a4ea6b666278168`, with JavaScriptKit 0.65.0 and
the same Swift 6.4.4 WASM SDK as the existing Puzzall preview. The only BridgeJS
export forwards the UTF-8 request/response to `PictureJigsawWireV1`. The build
copies the shared renderer/controller/CSS directly from that resolved revision;
it does not implement puzzle generation, rules, geometry or moves.

The existing PR-only internal preview build runs this separate Swift package
after removing deployment headers. No new workflow, permissions, job, runner,
public export, product engine pin, or catalog admission is needed. The standard
artifact is uploaded before the proof is compiled, and is explicitly checked
not to contain the fixture; the internal artifact lacks deployment headers.
The private proof uses its own origin-local save keys, tests a sequential stale
tab and leaves ordinary keys untouched. This is not a guarantee of simultaneous
cross-tab transactional writes, multi-device persistence or product usability.

For local reproduction use an authorized disposable Linux checkout with Swift
6.4.4, matching checksum-verified SDK and Node 22, and the existing web build
instructions. Build the internal preview, ensure its `dist/_headers` is absent,
then from `web/`:

```sh
PUZZALL_INTERNAL_PUZZLES=true bash picture-jigsaw-proof/build.sh
npm ci --ignore-scripts --no-audit --no-fund
node --test picture-jigsaw-proof/store.test.mjs
npx playwright install --with-deps chromium
npx playwright test --config picture-jigsaw-proof/playwright.config.mjs
```

The proof gets its solve witnesses from actual engine picture metadata, then
uses the shared renderer's normal visible buttons, not hidden gameplay inputs.
Both structural levels, rotations, wrong placement, completion, reload, Undo,
explicit restart/cancel, and sequential stale-tab failure are exercised.
No haptic is added to this non-product, isolated fixture. The geometric image
is the same original fixture described in PuzzleCore's neutral browser test.
The generated runtime, copied files, and WASM SHA are recorded only in the
internal artifact. No physical browser/device, app admission, public beta or
production claim is implied by a green fixture.
