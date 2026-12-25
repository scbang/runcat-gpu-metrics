#!/bin/sh
# Smoke check for update-gpu.sh: one snapshot must be valid JSON, carry the six
# GPU rows, keep normalizedValue in [0, 1] and stay exactly 1024 bytes. Fails if
# an IORegistry key or a macmon field name drifts, or if the padding regresses.
set -eu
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
rm -f "$out"
