#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/agent-quota-test.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
xcrun swiftc -parse-as-library -module-cache-path "$scratch/cache" "$root/Sources/WidgetStore.swift" \
    "$root/Tests/SnapshotTests.swift" -o "$scratch/SnapshotTests"
"$scratch/SnapshotTests"
PYTHONPYCACHEPREFIX="$scratch/pycache" /usr/bin/python3 -m py_compile "$root/Sources/quota.py"
