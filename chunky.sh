#!/usr/bin/env bash
# chunky — split repo files over a size cap into committable chunks, and rebuild them.
# Run from the root of the target repo. Verbs: chunk (default), rebuild, verify.
set -euo pipefail

THRESHOLD_MB="${CHUNKY_THRESHOLD_MB:-100}"   # detect files strictly larger than this
PIECE="${CHUNKY_PIECE:-95M}"                 # chunk piece size (must stay < GitHub's 100MB)
THRESHOLD_BYTES=$(( THRESHOLD_MB * 1024 * 1024 ))
CHUNKY=.chunky
MANIFEST="$CHUNKY/manifest.sha256"

big_files() {
  # %P = path relative to CWD, no leading ./ ; skip .git and our own .chunky
  find . -type f \
    -not -path './.git/*' \
    -not -path "./$CHUNKY/*" \
    -size +"${THRESHOLD_BYTES}"c -printf '%P\n'
}

cmd_chunk() {
  local found=0
  rm -rf "$CHUNKY"; mkdir -p "$CHUNKY"   # ponytail: full regen each run; cheap vs tracking deltas
  : > "$MANIFEST"
  touch .gitignore
  while IFS= read -r rel; do
    [ -z "$rel" ] && continue
    found=1
    grep -qxF "$rel" .gitignore || printf '%s\n' "$rel" >> .gitignore
    mkdir -p "$CHUNKY/$(dirname "$rel")"
    split -b "$PIECE" -d -a 3 "$rel" "$CHUNKY/$rel.part"
    sha256sum "$rel" >> "$MANIFEST"        # the "quickhash db" over originals
    echo "chunked: $rel"
  done < <(big_files)
  if [ "$found" -eq 0 ]; then
    echo "nothing over ${THRESHOLD_MB}MB — nothing to do"
  else
    echo "commit: $CHUNKY/ and .gitignore   (videos stay ignored)"
  fi
}

cmd_rebuild() {
  [ -f "$MANIFEST" ] || { echo "no $MANIFEST — run chunky chunk first" >&2; exit 1; }
  # strip "sha256(64hex) + two spaces" to recover each original path (spaces in names safe)
  sed 's/^[0-9a-f]\{64\}  //' "$MANIFEST" | while IFS= read -r rel; do
    mkdir -p "$(dirname "$rel")"
    cat "$CHUNKY/$rel".part* > "$rel"      # part* sorts lexically = original byte order
  done
  sha256sum -c "$MANIFEST"                  # runnable check: fails loudly on any mismatch
  echo "rebuilt + verified."
}

cmd_verify() {
  [ -f "$MANIFEST" ] || { echo "no $MANIFEST" >&2; exit 1; }
  sha256sum -c "$MANIFEST"
}

case "${1:-chunk}" in
  chunk)   cmd_chunk ;;
  rebuild) cmd_rebuild ;;
  verify)  cmd_verify ;;
  *) echo "usage: chunky {chunk|rebuild|verify}" >&2; exit 2 ;;
esac
