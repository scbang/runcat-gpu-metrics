#!/bin/sh
# Smoke check for update-gpu.sh: one snapshot must be valid JSON, carry the six
# GPU rows, keep normalizedValue in [0, 1] and stay exactly 1024 bytes. Fails if
# an IORegistry key or a macmon field name drifts, or if the padding regresses.
#
# --stub replaces ioreg and macmon with fixed values, for machines without an
# Apple GPU such as CI runners.
set -eu
dir=$(cd "$(dirname "$0")" && pwd)
if [ "${1:-}" = "--stub" ]; then
    export PATH="$dir/tests/stubs:$PATH" MACMON="$dir/tests/stubs/macmon"
fi
out=$(mktemp -t runcat-gpu-test)
RUNCAT_OUT_FILE="$out" "$(dirname "$0")/update-gpu.sh" --once
python3 - "$out" <<'PY'
import json, os, sys
d = json.load(open(sys.argv[1]))
assert d["title"] == "GPU", d
assert d["metricsBarValue"].endswith("%"), d
titles = [m["title"] for m in d["metrics"]]
assert titles == ["Usage", "Temp", "Power", "Clock", "VRAM", "Render / Tiler"], titles
for m in d["metrics"]:
    assert m["formattedValue"], m
    assert 0 <= m.get("normalizedValue", 0) <= 1, m
assert os.path.getsize(sys.argv[1]) == 1024, "padding regressed"
print("ok:", " | ".join(f'{m["title"]} {m["formattedValue"]}' for m in d["metrics"]))
PY
# Foundation's JSONDecoder is the one that must accept the space padding.
command -v swift >/dev/null && swift "$(dirname "$0")/decode-check.swift" "$out"
if [ "${1:-}" = "--stub" ]; then
    grep -q '"formattedValue": "42%"' "$out"
    grep -q '"formattedValue": "12.5 W"' "$out"
    inode=$(stat -f %i "$out")
    RUNCAT_OUT_FILE="$out" "$dir/update-gpu.sh" --once
    [ "$inode" = "$(stat -f %i "$out")" ] || { echo "output inode changed" >&2; exit 1; }
    before=$(cat "$out")
    if STUB_SAMPLE='{"renamed_power":1}' RUNCAT_OUT_FILE="$out" "$dir/update-gpu.sh" --once 2>/dev/null; then
        echo "a sample with missing fields must fail" >&2
        exit 1
    fi
    [ "$before" = "$(cat "$out")" ] || { echo "a bad sample overwrote the last good one" >&2; exit 1; }
    echo "ok: stable inode, bad samples ignored"
fi
rm -f "$out"
