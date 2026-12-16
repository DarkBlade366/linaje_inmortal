#!/usr/bin/env bash
# Plays many simulated games on several processes at once and prints the
# summary. Usage, from the project folder:
#   tools/simulation/run.sh [games per profile] [processes] [extra options...]
# Example: tools/simulation/run.sh 200 6 --debt=duel
set -euo pipefail
games="${1:-100}"
processes="${2:-6}"
shift $(( $# > 2 ? 2 : $# ))
folder="$(mktemp -d)"
trap 'rm -rf "$folder"' EXIT
each=$(( (games + processes - 1) / processes ))
files=""
for (( part = 0; part < processes; part++ )); do
	file="$folder/part-$part.jsonl"
	files="$files,$file"
	nice -n 10 godot --headless --audio-driver Dummy --path . -s tools/simulation/simulate.gd -- \
		--games="$each" --seed=$(( 1 + part * each )) --out="$file" "$@" > /dev/null &
done
wait
nice -n 10 godot --headless --audio-driver Dummy --path . -s tools/simulation/simulate.gd -- --read="${files#,}" | grep -v "^Godot Engine"
