#!/usr/bin/env bash
# Runs the headless checks and says which failed: ./run.sh check [name]
# With a name, only the checks starting with it (door, entry, stack...). Uses a
# throwaway save folder, so your own saves and settings are left alone.

set -uo pipefail
cd "$(dirname "$0")/.."
export GODOT="${GODOT:-godot4}"
OUT="$(mktemp -d)"
export OUT XDG_DATA_HOME="$OUT/data"
trap 'rm -rf "$OUT"' EXIT

list() {
	local m
	for m in quiet picked blown loud raid rush quietrush switch bothways inside single askquiet nopick notools hard arrest menu school_quiet school_hard school_auto; do
		echo "door_$m door_test -- $m"
	done
	for m in 2 3 4 "4 pro"; do echo "entry_${m// /_} entry_test -- $m"; done
	for m in "loud 60" "quiet 60" "rush 60" "loud 60 0 early"; do echo "flow_${m// /_} flow_test -- $m"; done
	for m in file wall moving; do echo "stack_$m stack_test -- $m"; done
	for m in flash dynamic opendyn; do echo "exposure_$m exposure_test -- $m"; done
	echo "suppress_flash suppress_test -- flash 2"; echo "suppress_noflash suppress_test -- noflash 3"
	for m in "mout 4 3" "mout 6 5" raid "map 1" "takeover 4 3"; do echo "commander_${m// /_} commander_test -- $m"; done
	echo "cohesion_high cohesion_test -- 3 2 22"; echo "cohesion_elite cohesion_test -- 4 2 22"
	echo "arrest arrest_test -- 2 5 3 1"; echo "unarmed_bare unarmed_test -- bare 1 3 1"; echo "unarmed_hidden unarmed_test -- hidden 1 3 1"
	for m in figure gear flash_react practice_kit turn bullet controls contact mind save fog nerve wound wound_mission phone team hearing voice grapple finish flash_budget recruit angle knockdown bleed rearm close_quarters drop director sound position house cover van replay; do echo "$m ${m}_test"; done
	for m in locked unlocked quiet nopicks alone; do echo "callout_$m callout_test -- $m"; done
	for m in play carry_on; do echo "officer_$m officer_test -- $m"; done
}

run_one() {
	local name=$1 script=$2 log="$OUT/$1.log"
	shift 2
	timeout 280 "$GODOT" --headless --fixed-fps 60 -s "tools/$script.gd" "$@" >"$log" 2>&1
	local code=$?
	if [[ $code == 124 ]] || grep -qE "FAILED|WRONG|SCRIPT ERROR|TIMEOUT|STUCK" "$log" \
			|| ! grep -qE "OK|finished|^(DOOR|FLOW|ENTRY|CONTACT|STACK|MIND|OFFICER|PHONE|LEG|Composure|CALLOUT|TURN|FIGURE|BULLET|CONTROLS)" "$log"; then
		echo "FAILED  $name"
		grep -E "FAILED|WRONG|SCRIPT ERROR|TIMEOUT|STUCK" "$log" | head -5 | cut -c1-300 | sed 's/^/        /'
	else
		echo "ok      $name"
	fi
}
export -f run_one

list | grep "^${1:-}" | xargs -P "${JOBS:-6}" -L 1 bash -c 'run_one "$@"' _ | tee "$OUT/summary"
failed=$(grep -c "^FAILED" "$OUT/summary")
echo "$(grep -cE "^(ok|FAILED) " "$OUT/summary") checks, $failed failed"
[[ $failed == 0 ]]
