#!/usr/bin/env bash
# Catch rate for a runner on the Chapter 1 maps, headless.
#   tools/chase_test.sh [squad size] [skill] [runs per map] (default 6, capped at 20 total)
# Targets: 4 operators at any skill always catch him. One operator alone:
# about 50% at skill 30, 65% at 50, 80% at 70, 95% or more at 90.
set -euo pipefail
cd "$(dirname "$0")/.."
size="${1:-4}" skill="${2:-30}" runs="${3:-6}"
if [[ ! "$runs" =~ ^[1-9][0-9]*$ ]]; then
	echo "Runs per map must be a positive integer." >&2
	exit 1
fi
# Rotate maps so the last partial round stays balanced.
maps=(house trailer motel)
for ((i=0; i<20 && i<runs*${#maps[@]}; i++)); do
	echo "${maps[i % ${#maps[@]}]}"
done | xargs -P 6 -I{} timeout 100 "${GODOT:-godot4}" --headless --fixed-fps 60 \
	-s tools/chase_test.gd -- {} "$size" "$skill" 2>&1 | grep -E "^CHASE|SCRIPT ERROR" | sort | uniq -c
