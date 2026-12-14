#!/usr/bin/env bash
#
# Vendors the backend's OpenAPI document and regenerates the Swift client from
# it, writing both into Sources/EchnoAPI/.
#
# The document is NOT fetched from the running backend. `springdoc.swagger-ui
# .public-access` defaults to false and the edge vhost 404s the docs paths —
# deliberately, since the document is the entire endpoint surface. The copy
# committed in echno-backend's repository is the source, read from a local
# checkout or fetched from the repository with --ref, and the backend's
# OpenApiSnapshotTest fails its build if that copy drifts from what the code
# serves. Vendoring it is
# therefore as trustworthy as calling the endpoint would be.
#
# Generation runs HERE rather than as a build-tool plugin. Xcode gates build
# plugins behind a per-machine trust prompt, and until it is granted the whole
# scheme fails to build — which breaks SwiftUI previews, not just `xcodebuild`.
# Generating ahead of time keeps previews, builds and CI working on any machine
# with no setup, and has the side benefit that a backend contract change arrives
# as a reviewable diff.
#
# Usage:
#   Scripts/sync-openapi.sh [--check] [path-to-echno-backend]
#   Scripts/sync-openapi.sh [--check] --ref <commit>
#
# --check regenerates into a temporary directory and fails if the committed
# output differs. Run it in CI so a stale client cannot merge.
#
# --ref fetches the document at <commit> from the backend repository instead of
# reading a local checkout, so no clean backend worktree is needed. A full or
# short SHA, a branch or a tag; the stamp always records the full SHA it
# resolved to. The repository is public, so this needs no credentials.
# ECHNO_BACKEND_URL overrides where it is fetched from.

set -euo pipefail

CHECK=false
REF=""
BACKEND=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --check) CHECK=true; shift ;;
    --ref)
      [[ -n "${2:-}" ]] || { echo "error: --ref needs a commit, branch or tag" >&2; exit 1; }
      REF="$2"; shift 2 ;;
    --ref=*) REF="${1#--ref=}"; shift ;;
    -*) echo "error: unknown option $1" >&2; exit 1 ;;
    *) BACKEND="$1"; shift ;;
  esac
done
if [[ -n "$REF" && -n "$BACKEND" ]]; then
  echo "error: pass either --ref or a backend path, not both" >&2
  exit 1
fi

REPO="$(cd "$(dirname "$0")/.." && pwd)"
API_DIR="$REPO/Sources/EchnoAPI"
DOCUMENT="$API_DIR/openapi.json"
CONFIG="$API_DIR/openapi-generator-config.yaml"
GENERATED="$API_DIR/Generated"
STAMP="$API_DIR/openapi.source"

# Removed on exit: the fetched document, and --check's output.
SCRATCH="$(mktemp -d)"
trap 'rm -rf "$SCRATCH"' EXIT

# The full SHA goes in the stamp: CI checks the backend out at exactly that
# commit to run --check, and a fetch needs the whole hash. The short form is
# for messages.
DIRTY=""
if [[ -n "$REF" ]]; then
  URL="${ECHNO_BACKEND_URL:-https://github.com/tornotron/echno-backend.git}"
  FETCHED="$SCRATCH/backend"
  echo "Fetching echno-backend @ ${REF}…"
  git init -q "$FETCHED"
  # Shallow and without blobs: only the one file is read, from the object
  # store, so this costs a few hundred kilobytes rather than the repository.
  # A short SHA cannot be fetched directly; if the server refuses it, fetch
  # every branch's history (still without blobs) and resolve it there.
  if git -C "$FETCHED" fetch -q --depth 1 --filter=blob:none "$URL" "$REF" 2>/dev/null; then
    FULL_SHA="$(git -C "$FETCHED" rev-parse FETCH_HEAD)"
  elif [[ "$REF" =~ ^[0-9a-f]{4,39}$ ]] \
       && git -C "$FETCHED" fetch -q --filter=blob:none "$URL" '+refs/heads/*:refs/remotes/origin/*' 2>/dev/null \
       && FULL_SHA="$(git -C "$FETCHED" rev-parse -q --verify "$REF^{commit}")"; then
    :
  else
    echo "error: could not fetch $REF from $URL" >&2
    echo "       is it a commit, branch or tag on echno-backend, and pushed?" >&2
    exit 1
  fi
  SOURCE="$SCRATCH/openapi.source.json"
  if ! git -C "$FETCHED" show "$FULL_SHA:docs/openapi.json" >"$SOURCE" 2>/dev/null; then
    echo "error: echno-backend @ ${FULL_SHA:0:8} has no docs/openapi.json" >&2
    exit 1
  fi
else
  BACKEND="${BACKEND:-$(dirname "$REPO")/echno-backend}"
  SOURCE="$BACKEND/docs/openapi.json"
  if [[ ! -f "$SOURCE" ]]; then
    echo "error: no OpenAPI document at $SOURCE" >&2
    echo "       pass the echno-backend path, or --ref <commit> to fetch it" >&2
    exit 1
  fi
  FULL_SHA="$(git -C "$BACKEND" rev-parse HEAD 2>/dev/null || echo unknown)"
  if ! git -C "$BACKEND" diff --quiet -- docs/openapi.json 2>/dev/null; then
    DIRTY=" (uncommitted local changes)"
  fi
fi
SHA="${FULL_SHA:0:8}"

normalise() {
  python3 - "$SOURCE" "$1" <<'PY'
import json, sys

source, dest = sys.argv[1], sys.argv[2]
doc = json.load(open(source))

# swift-openapi-generator requires root tag names to be unique and refuses the
# whole document otherwise. Six controller pairs declare the same @Tag on both
# the mobile and the web controller where the other 26 suffix the web one with
# "(Web)". Dropping the duplicate declaration unblocks generation; it does NOT
# fix filtering, because the operations still share a tag. Delete this block
# once the backend gives each web controller its own "(Web)" tag.
seen, unique, dropped = set(), [], []
for tag in doc.get("tags", []):
    if tag["name"] in seen:
        dropped.append(tag["name"])
        continue
    seen.add(tag["name"])
    unique.append(tag)
doc["tags"] = unique

# ensure_ascii=False matters: the generator parses this JSON with a YAML parser,
# which rejects some \uXXXX escapes that json.dump would otherwise emit.
with open(dest, "w", encoding="utf-8") as handle:
    json.dump(doc, handle, ensure_ascii=False)

ops = sum(1 for methods in doc["paths"].values() for m in methods
          if m in ("get", "post", "put", "patch", "delete"))
print(f"  paths      {len(doc['paths'])}")
print(f"  operations {ops}")
print(f"  schemas    {len(doc.get('components', {}).get('schemas', {}))}")
if dropped:
    print(f"  deduped root tags: {', '.join(sorted(set(dropped)))}")
PY
}

# The generator narrates its whole configuration to stdout and stderr on every
# run. Captured and replayed only on failure, so a successful sync stays quiet
# and a failed one still shows why.
generate() {
  local document="$1" output="$2" log
  log="$(mktemp)"
  mkdir -p "$output"
  if ! swift run --package-path "$REPO" swift-openapi-generator generate \
       "$document" --config "$CONFIG" --output-directory "$output" >"$log" 2>&1; then
    echo "error: generation failed" >&2
    cat "$log" >&2
    rm -f "$log"
    return 1
  fi
  rm -f "$log"
}

if [[ "$CHECK" == true ]]; then
  TEMP="$SCRATCH/check"
  mkdir -p "$TEMP"
  normalise "$TEMP/openapi.json" >/dev/null
  generate "$TEMP/openapi.json" "$TEMP/Generated"
  if diff -rq "$GENERATED" "$TEMP/Generated" >/dev/null 2>&1 \
     && diff -q "$DOCUMENT" "$TEMP/openapi.json" >/dev/null 2>&1; then
    echo "OpenAPI client is up to date with echno-backend @ $SHA"
    exit 0
  fi
  echo "error: the generated client is stale." >&2
  echo "       run Scripts/sync-openapi.sh and commit the result." >&2
  diff -rq "$GENERATED" "$TEMP/Generated" 2>&1 | sed 's/^/       /' >&2 || true
  exit 1
fi

echo "Vendoring the OpenAPI document…"
normalise "$DOCUMENT"

echo "Generating the Swift client…"
rm -rf "$GENERATED"
generate "$DOCUMENT" "$GENERATED"
echo "  $(find "$GENERATED" -name '*.swift' | wc -l | tr -d ' ') files, \
$(find "$GENERATED" -name '*.swift' -exec cat {} + | wc -l | tr -d ' ') lines"

cat > "$STAMP" <<EOF
# Generated by Scripts/sync-openapi.sh — do not edit.
source   echno-backend/docs/openapi.json
commit   $FULL_SHA$DIRTY
synced   $(date -u +%Y-%m-%dT%H:%M:%SZ)
EOF

echo "  source     echno-backend @ $SHA$DIRTY"
echo "Done. Commit Sources/EchnoAPI/ so every machine builds without setup."
