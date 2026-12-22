#!/usr/bin/env bash
# Run Private Security from the project root.
#
#   ./run.sh                 play the game (starts at the title page)
#   ./run.sh mission         jump straight into the test mission
#   ./run.sh mout            run the MOUT test house (setup first; R: new run, F: show everyone, T: squad tactics)
#   ./run.sh tutorial        play the school tutorial directly
#   ./run.sh editor          open the project in the Godot editor
#   ./run.sh sim [c] [m]     headless campaign sim: c campaigns of m missions (default 1 20, 20 missions total max)
#   ./run.sh test            headless single mission, prints the result
#   ./run.sh check [name]    every headless AI and system check (or those starting with name)
#
#   ./run.sh windows [scene] play in the Windows version of Godot (smoothest on WSL)
#
# Set GODOT to use a different Godot binary (default: godot4).
# On WSL the game draws on the graphics card through OpenGL, because WSL's
# Vulkan falls back to the processor. Set GPU=0 to go back to that.
# Set GODOT_WIN to the Windows Godot .exe if it isn't found in Downloads.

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

# Rendering options for anything that opens a window.
GFX=()
if [[ "${GPU:-1}" != 0 && -e /dev/dxg ]]; then
	export GALLIUM_DRIVER=d3d12
	export MESA_D3D12_DEFAULT_ADAPTER_NAME="${MESA_D3D12_DEFAULT_ADAPTER_NAME:-NVIDIA}"
	GFX=(--rendering-method gl_compatibility)
fi

# The Windows Godot: GODOT_WIN, else one in a Windows Downloads folder. The
# download unpacks to a folder named like the .exe inside it.
windows_godot() {
	if [[ -n "${GODOT_WIN:-}" ]]; then
		echo "$GODOT_WIN"
		return
	fi
	local exe
	for exe in /mnt/c/Users/*/Downloads/Godot_v4.7*_win64.exe{,/Godot_v4.7*_win64.exe}; do
		if [[ -f "$exe" ]]; then
			echo "$exe"
			return
		fi
	done
	return 1
}

case "${1:-play}" in
	play)
		"$GODOT" --path . "${GFX[@]}" 2>&1 | filter
		;;
	mission)
		"$GODOT" --path . "${GFX[@]}" res://scenes/mission/mission.tscn 2>&1 | filter
		;;
	mout)
		"$GODOT" --path . "${GFX[@]}" res://scenes/mission/maps/mout_house.tscn 2>&1 | filter
		;;
	tutorial)
		"$GODOT" --path . "${GFX[@]}" res://scenes/mission/school_tutorial.tscn 2>&1 | filter
		;;
	editor)
		"$GODOT" --path . "${GFX[@]}" --editor
		;;
	windows)
		if ! exe="$(windows_godot)"; then
			echo "Windows Godot 4.7 not found. Set GODOT_WIN=/mnt/c/path/to/Godot.exe." >&2
			exit 1
		fi
		"$exe" --path "$(wslpath -w .)" "${@:2}" 2>&1 | filter
		;;
	sim)
		"$GODOT" --path . --headless --fixed-fps 60 -s tools/campaign_sim.gd -- "${2:-1}" "${3:-20}" 2>&1 \
			| grep -E "^CAMPAIGN|^  wins|SCRIPT ERROR|^ERROR" || true
		;;
	test)
		"$GODOT" --path . --headless --fixed-fps 60 --quit-after 10800 res://scenes/mission/mission.tscn -- --autoplay 2>&1 | filter
		;;
	check)
		GODOT="$GODOT" bash tools/check.sh "${2:-}"
		;;
	-h|--help|help)
		sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'
		;;
	*)
		echo "Unknown command: $1 (try ./run.sh help)" >&2
		exit 1
		;;
esac
