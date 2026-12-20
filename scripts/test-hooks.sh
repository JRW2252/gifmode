#!/bin/zsh
# Tests .githooks/pre-commit: a commit with a fake secret must be blocked,
# and a clean commit must pass. Usage: scripts/test-hooks.sh
set -euo pipefail
HOOK="$(cd "$(dirname "$0")/.." && pwd)/.githooks/pre-commit"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cd "$TMP"
git init -q
git config user.name test
git config user.email test@example.com
git config core.hooksPath "$(dirname "$HOOK")"

fail() { echo "FAIL: $1" >&2; exit 1; }

echo 'let greeting = "hello"' > Clean.swift
git add Clean.swift
git commit -qm clean >/dev/null 2>&1 || fail "clean commit was blocked"
echo "ok: clean commit allowed"

# Fake GitHub token built at runtime so this script itself doesn't trip scanners.
FAKE="ghp_$(printf 'a1B2c3D4e5F6g7H8i9J0k1L2m3N4o5P6q7R8')"
echo "let token = \"$FAKE\"" > Leak.swift
git add Leak.swift
if git commit -qm leak >/dev/null 2>&1; then fail "commit with a secret was allowed"; fi
echo "ok: commit with a secret blocked"

echo "All hook tests passed."
