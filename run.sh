#!/usr/bin/env bash
# Run Aftermath from the project root.
#
#   ./run.sh                 play the game (starts at the base screen)
#   ./run.sh mission         jump straight into the test mission
#   ./run.sh tutorial        play the school tutorial directly
#   ./run.sh editor          open the project in the Godot editor
#   ./run.sh sim [c] [m]     headless campaign sim: c campaigns of m missions (default 3 30)
#   ./run.sh test            headless single mission, prints the result
#
# Set GODOT to use a different Godot binary (default: godot4).

set -euo pipefail
cd "$(dirname "$0")"

GODOT="${GODOT:-godot4}"
if ! command -v "$GODOT" >/dev/null 2>&1; then
	echo "Godot not found: '$GODOT'. Install it or set GODOT=/path/to/godot." >&2
	exit 1
fi

# Godot's runtime-bake performance warning is expected; hide it and its backtrace.
filter() {
	grep -vE "^\s+(at:|GDScript backtrace|\[[0-9]+\]|This poses|For runtime)|parse RenderingServer meshes" || true
}

case "${1:-play}" in
	play)
		"$GODOT" --path . 2>&1 | filter
		;;
	mission)
		"$GODOT" --path . res://scenes/mission/mission.tscn 2>&1 | filter
		;;
	tutorial)
		"$GODOT" --path . res://scenes/mission/school_tutorial.tscn 2>&1 | filter
		;;
	editor)
		"$GODOT" --path . --editor
		;;
	sim)
		"$GODOT" --path . --headless --fixed-fps 60 -s tools/campaign_sim.gd -- "${2:-3}" "${3:-30}" 2>&1 \
			| grep -E "^CAMPAIGN|^  wins|SCRIPT ERROR|^ERROR" || true
		;;
	test)
		"$GODOT" --path . --headless --fixed-fps 60 --quit-after 10800 res://scenes/mission/mission.tscn -- --autoplay 2>&1 | filter
		;;
	-h|--help|help)
		sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'
		;;
	*)
		echo "Unknown command: $1 (try ./run.sh help)" >&2
		exit 1
		;;
esac
