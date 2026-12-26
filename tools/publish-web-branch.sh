#!/usr/bin/env bash
# Publish only the exact, tested static website artifact to the dedicated generated branch.
# No force push, source checkout mutation, third-party credential or native release.
set -euo pipefail
site=$(realpath "$1")
source_sha="$2"
[[ "$source_sha" =~ ^[a-f0-9]{40}$ ]]
[[ "$(git rev-parse HEAD)" == "$source_sha" ]]
test -s "$site/index.html"
test -s "$site/_headers"
test -s "$site/web/service-worker.js"
test -s "$site/web/release-features.json"
validate_manifest() {
  node - "$1" "${2:-}" <<'JS'
const m=require(process.argv[2]);
if(m.profile!=='beta'||!(/^[a-f0-9]{40}$/).test(m.sourceSha)||(process.argv[3]&&m.sourceSha!==process.argv[3])||m.features?.releasedCatalogue!=='releasedKindsV1'||m.features.localLeaguePractice!==true) process.exit(1);
for(const flag of ['devMode','internalPuzzles','mockPurchases','livePurchases','testAds','liveAds','rankedCompetition','nativeSync']) if(m.features[flag]!==false) process.exit(1);
process.stdout.write(m.sourceSha);
JS
}
validate_manifest "$site/web/release-features.json" "$source_sha" >/dev/null
if find "$site" \( -type l -o -name '*.wasm' -o -name '.git' -o -type f -size +26214399c \) -print -quit | grep -q .; then
  echo 'Invalid static deployment asset' >&2; exit 1
fi
branch=web-public
tmp=$(mktemp -d)
worktree="$tmp/tree"
cleanup() { git worktree remove --force "$worktree" >/dev/null 2>&1 || true; rm -rf "$tmp"; }
trap cleanup EXIT
rc=0
git ls-remote --exit-code origin "refs/heads/$branch" >"$tmp/ref" || rc=$?
if [[ "$rc" == 0 ]]; then
  git fetch --no-tags origin "refs/heads/$branch"
  git worktree add --detach "$worktree" FETCH_HEAD
  # Reject unrelated branch contents; only our generated deployment may be updated.
  [[ "$(git -C "$worktree" ls-tree --name-only HEAD)" == public ]] || { echo 'Unrecognized hosting branch root' >&2; exit 1; }
  previous=$(validate_manifest "$worktree/public/web/release-features.json")
  if [[ "$previous" == "$source_sha" ]]; then echo 'Already published this source'; exit 0; fi
  git cat-file -e "$previous^{commit}"
  if git merge-base --is-ancestor "$source_sha" "$previous"; then echo 'A newer checked release is already published'; exit 0; fi
  git merge-base --is-ancestor "$previous" "$source_sha" || { echo 'Deployment source histories diverged' >&2; exit 1; }
  git -C "$worktree" rm -r --ignore-unmatch -- .
elif [[ "$rc" == 2 ]]; then
  git worktree add --detach --no-checkout "$worktree" "$source_sha"
  git -C "$worktree" switch --orphan logiverse-web-bootstrap
else
  echo "Cannot determine hosting branch (git exit $rc)" >&2; exit "$rc"
fi
mkdir -p "$worktree/public"
cp -a "$site/." "$worktree/public/"
git -C "$worktree" add --all
git -C "$worktree" -c user.name='github-actions[bot]' -c user.email='41898282+github-actions[bot]@users.noreply.github.com' commit -m "Deploy checked public beta $source_sha"
git -C "$worktree" push origin "HEAD:refs/heads/$branch"
