#!/usr/bin/env bash
set -eu
# Run only after the existing PR-only internal build removes its deploy headers.
# This package is never linked into the ordinary web or product package.
test "${PUZZALL_INTERNAL_PUZZLES:-}" = true
cd "$(dirname "$0")"
dest="$PWD/../dist/picture-jigsaw-proof"
test -d "$PWD/../dist"
test ! -e "$PWD/../dist/_headers"
test ! -e "$dest"
swift package --swift-sdk swift-6.4.4-RELEASE_wasm js -c release
core=.build/checkouts/puzzlecore
test "$(git -C "$core" rev-parse HEAD)" = eca562f252a13466415851c71a4ea6b666278168
mkdir -p "$dest/engine" "$dest/shared"
cp -a .build/plugins/PackageToJS/outputs/Package/. "$dest/engine/"
test -s "$dest/engine/index.js"
test -s "$dest/engine/PictureJigsawProof.wasm"
npm install --prefix "$dest/engine" --ignore-scripts --omit=dev --no-audit --no-fund
mkdir -p "$dest/engine/vendor/browser_wasi_shim"
cp -a "$dest/engine/node_modules/@bjorn3/browser_wasi_shim/dist" "$dest/engine/vendor/browser_wasi_shim/"
rm -rf "$dest/engine/node_modules"
test -s "$dest/engine/vendor/browser_wasi_shim/dist/index.js"
# Obtain the actual renderer from the resolved engine checkout, never a fork.
for file in controller.mjs view.mjs style.css; do
    git -C "$core" show "HEAD:web/picture-jigsaw/$file" > "$dest/shared/$file"
    test -s "$dest/shared/$file"
done
cp index.html harness.mjs store.mjs image.svg "$dest/"
( cd "$dest"; test -z "$(find . -type l -print -quit)"; find . -type f ! -name proof-sha256.txt -print0 | sort -z | xargs -0 sha256sum > proof-sha256.txt )
cat "$dest/proof-sha256.txt"
