#!/usr/bin/env bash
# Check the archive that the consumers of the action get (`git archive`, which applies the
# export-ignore rules of .gitattributes, and which GitHub also serves as the tarball that tools
# such as OpenSSF Scorecard read). The repository ships everything by default; this checks that:
#   1. the files the action needs at runtime and the files the tools look for are exported
#      (REQUIRED below),
#   2. the directories that are not used at runtime are not exported (IGNORED below),
#   3. the archive stays under MAX_BYTES, so a big file does not slip in.
# `uses: ./` runs the whole checkout, so a file marked export-ignore by mistake would pass the
# tests and break the release. When the action starts using a new file, add it to REQUIRED and
# make sure .gitattributes does not ignore it.
# It checks the files of HEAD, with the .gitattributes of the working tree.
set -euo pipefail

REQUIRED="CODEOWNERS
LICENSE
README.md
action.yaml"

IGNORED=".make/
dev/
review/
scripts/
test/"

# Maximum size of the archive in bytes (a tar is padded, so this is a rough budget).
MAX_BYTES=262144

archive="$(mktemp)"
trap 'rm -f "$archive"' EXIT
git archive --worktree-attributes HEAD >"$archive"
actual="$(tar tf "$archive" | LC_ALL=C sort)"
size="$(wc -c <"$archive" | tr -d ' ')"

status=0
for f in $REQUIRED; do
	if ! grep -Fxq -- "$f" <<<"$actual"; then
		echo "::error::$f is needed but is not exported (check .gitattributes)"
		status=1
	fi
done
for d in $IGNORED; do
	if grep -q -- "^${d//./\\.}" <<<"$actual"; then
		echo "::error::$d is exported but must be ignored (check .gitattributes)"
		status=1
	fi
done
if [ "$size" -gt "$MAX_BYTES" ]; then
	echo "::error::The archive is $size bytes, more than $MAX_BYTES: ignore the big files in .gitattributes"
	status=1
fi
[ "$status" -eq 0 ] || exit 1

echo "✅ The archive has the required files and is $size bytes:"
printf '%s\n' "$actual"
