#!/bin/sh
# RunCat Neo — GPU metrics producer (Apple Silicon).
#
# Writes a Custom Metrics JSON snapshot with GPU utilization, temperature, power,
# clock and VRAM. Two sources, each the best available for its metric:
#
#  - IORegistry `AGXAccelerator` → `PerformanceStatistics`: utilization (device /
#    renderer / tiler) and in-use system memory. Instantaneous, sudo-free.
#  - `macmon pipe` (IOReport + HID sensors, sudo-free): power, die temperature,
#    clock. `powermetrics` would need root and still reports no GPU die temp on
#    Apple Silicon, so macmon is the only sudoless path to temp+power.
#
# macmon also drives the cadence — it emits one JSON line per interval, so the
# loop reacts to its stream instead of sleeping. If macmon dies the pipeline ends,
# the script exits and launchd's KeepAlive restarts it.
#
# The cadence follows RunCat's own Settings → Metrics → Update Interval. macmon's
# interval is fixed when it is spawned, so a settings change is picked up by
# exiting and letting KeepAlive respawn the script.
#
# Fixed-size in-place write instead of the upstream samples' atomic `mv`: `mv`
# swaps the inode every tick, which (a) ends RunCat's DispatchSource watch (it
# re-opens on a 5s retry — pathological at a 2s cadence) and (b) crashed RunCat
# 1.0.3 while importing the source (SIGTRAP in SwiftUI's fileImporter, upstream
# issue #47 — unreleased fix). So the payload is padded to a fixed size and
# rewritten through an `<>` fd (no O_TRUNC): same inode forever, no truncate
# window, no leftovers from a longer snapshot. JSON allows trailing whitespace.
# ⚠ Never `rm` the output file — RunCat's security-scoped bookmark is tied to
# that inode, and re-creating it means importing the source again by hand.

version=1.0.0

set -eu

if [ "${1:-}" = "--version" ]; then
    echo "$version"
    exit 0
fi

# Byte semantics everywhere: the "°C" glyph is 2 bytes, and awk's padding must
# agree with ${#snapshot} or the fixed-size write check fails.
export LC_ALL=C

outputFile="${RUNCAT_OUT_FILE:-$HOME/.runcat/gpu.json}"

# Match RunCat's own metrics cadence so the card beats with the built-in cards.
# UPDATE_INTERVAL is an Int enum (3 / 5 / 10 s, UpdateInterval.swift) and the key
# is absent until the user changes it from the app default of 5s.
readAppInterval() {
    case "$(defaults read com.kyome.Neo.RunCat UPDATE_INTERVAL 2>/dev/null)" in
        3) printf 3 ;;
        10) printf 10 ;;
        *) printf 5 ;;
    esac
}

interval="${RUNCAT_GPU_INTERVAL:-$(readAppInterval)}"
macmonBin="${MACMON:-$(command -v macmon || echo /opt/homebrew/bin/macmon)}"
snapshotSize=1024

# Bar ceilings. Defaults measured on an M5 Max (40-core GPU) with a 20s mlx matmul
# stress: peak 97 W / 92.3 °C / 1620 MHz. Recalibrate on different hardware.
powerMax="${RUNCAT_GPU_POWER_MAX:-100}"
tempMax="${RUNCAT_GPU_TEMP_MAX:-100}"
freqMax="${RUNCAT_GPU_FREQ_MAX:-1620}"

totalMemory=$(sysctl -n hw.memsize)
mkdir -p "$(dirname "$outputFile")"

# $1 = flattened source text, $2 = key. Every key below occurs once per sample.
readValue() {
    printf '%s' "$1" | sed -nE "s/.*\"$2\"[:=]([0-9.]+).*/\1/p"
}

writeSnapshot() {
    sample=$1
    stats=$(ioreg -r -d 1 -c AGXAccelerator | sed -nE 's/.*"PerformanceStatistics" = \{(.*)\}.*/\1/p' | head -1)
    device=$(readValue "$stats" "Device Utilization %")
    renderer=$(readValue "$stats" "Renderer Utilization %")
    tiler=$(readValue "$stats" "Tiler Utilization %")
    inUseMemory=$(readValue "$stats" "In use system memory")
    power=$(readValue "$sample" "gpu_power")
    temp=$(readValue "$sample" "gpu_temp_avg")
    freq=$(readValue "$sample" "gpu_freq_mhz")

    # A renamed IORegistry key or a macmon schema change would otherwise publish
    # zeros as if they were readings — keep the previous snapshot and complain.
    for value in "$device" "$renderer" "$tiler" "$inUseMemory" "$power" "$temp" "$freq"; do
        if [ -z "$value" ]; then
            echo "Incomplete GPU sample (ioreg or macmon field missing)" >&2
            return 1
        fi
    done

    # awk pads the payload to exactly $snapshotSize bytes ("%-*s") so every write
    # covers the whole file — no truncate, no leftover tail from a longer snapshot.
    snapshot=$(
        awk -v device="$device" -v renderer="$renderer" -v tiler="$tiler" \
            -v used="$inUseMemory" -v total="$totalMemory" -v power="$power" \
            -v temp="$temp" -v freq="$freq" -v powerMax="$powerMax" \
            -v tempMax="$tempMax" -v freqMax="$freqMax" \
            -v now="$(date -u +%Y-%m-%dT%H:%M:%SZ)" -v size="$snapshotSize" 'BEGIN {
            gib = 1073741824
            s = "{\n"
            s = s "  \"title\": \"GPU\",\n"
            s = s "  \"symbol\": \"square.stack.3d.up.fill\",\n"
            s = s sprintf("  \"metricsBarValue\": \"%d%%\",\n", device)
            s = s "  \"metrics\": [\n"
            s = s sprintf("    { \"title\": \"Usage\", \"formattedValue\": \"%d%%\", \"normalizedValue\": %.2f },\n", device, device / 100)
            s = s sprintf("    { \"title\": \"Temp\", \"formattedValue\": \"%.0f°C\", \"normalizedValue\": %.2f },\n", temp, temp / tempMax)
            s = s sprintf("    { \"title\": \"Power\", \"formattedValue\": \"%.1f W\", \"normalizedValue\": %.3f },\n", power, power / powerMax)
            s = s sprintf("    { \"title\": \"Clock\", \"formattedValue\": \"%d MHz\", \"normalizedValue\": %.2f },\n", freq, freq / freqMax)
            s = s sprintf("    { \"title\": \"VRAM\", \"formattedValue\": \"%.2f GB / %.0f GB\", \"normalizedValue\": %.4f },\n", \
                used / gib, total / gib, (total > 0 ? used / total : 0))
            s = s sprintf("    { \"title\": \"Render / Tiler\", \"formattedValue\": \"%d%% / %d%%\" }\n", renderer, tiler)
            s = s "  ],\n"
            s = s sprintf("  \"lastUpdatedDate\": \"%s\"\n", now)
            s = s "}"
            if (length(s) > size) {
                print "Snapshot exceeds " size " bytes; widen snapshotSize" > "/dev/stderr"
                exit 1
            }
            printf "%-*s", size, s
        }'
    )
    [ "${#snapshot}" -eq "$snapshotSize" ] || return 1

    currentSize=$(stat -f %z "$outputFile" 2>/dev/null || echo 0)
    if [ "$currentSize" -ne "$snapshotSize" ]; then
        printf '%s' "$snapshot" > "$outputFile"
        return 0
    fi
    { printf '%s' "$snapshot" >&3; } 3<> "$outputFile"
}

if [ "${1:-}" = "--once" ]; then
    writeSnapshot "$("$macmonBin" pipe -s 1 -i 500)"
    exit 0
fi

ticks=0
"$macmonBin" pipe -i "$((interval * 1000))" | while IFS= read -r sample; do
    writeSnapshot "$sample" || true
    # ~1 min between checks: the app's interval changes about never, and each
    # check is a `defaults` fork.
    ticks=$((ticks + 1))
    if [ -z "${RUNCAT_GPU_INTERVAL:-}" ] && [ $((ticks % 12)) -eq 0 ] \
        && [ "$(readAppInterval)" != "$interval" ]; then
        echo "RunCat UPDATE_INTERVAL changed; exiting so KeepAlive re-syncs the cadence" >&2
        exit 0
    fi
done
