#!/bin/sh
# Installs to ~/.runcat and starts a LaunchAgent. LABEL overrides the agent name.
set -eu
label="${LABEL:-dev.runcat.gpu-metrics}"
agent="$HOME/Library/LaunchAgents/$label.plist"
command -v macmon >/dev/null || { echo "macmon is required: brew install macmon" >&2; exit 1; }
cd "$(dirname "$0")"
mkdir -p "$HOME/.runcat" "$HOME/Library/LaunchAgents"
install -m 755 update-gpu.sh "$HOME/.runcat/update-gpu.sh"
# Create the file before RunCat imports it, so the producer can stay stopped.
"$HOME/.runcat/update-gpu.sh" --once
sed -e "s#@LABEL@#$label#" -e "s#@HOME@#$HOME#g" launch-agent.plist > "$agent"
if [ "${1:-}" = "--start" ]; then
    launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
    launchctl bootstrap "gui/$(id -u)" "$agent"
    echo "started $label"
else
    echo "Import ~/.runcat/gpu.json in RunCat Neo, then run: ./install.sh --start"
fi
