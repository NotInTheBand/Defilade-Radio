#!/bin/bash
# Tries the API and the examples in Godot 4.7.1, without the game: dev/api/run.sh [names of tests, such as test_voices]
# All tests run at the same time, about 10 seconds. GODOT=<file> if it isn't called godot.
here=$(cd "$(dirname "$0")" && pwd); G="${GODOT:-godot}"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/home"; cp -r "$here/../../examples" "$T/home/"; cp -r "$here/../../defilade_radio" "$T/home/mod"; cp -r "$here" "$T/dev"; cp -r "$here/../../docs" "$T/home/"
cp "$here/main.gd" "$T/home/mod/main.gd"     # only the API, without the rest of the radio
HOME="$T" "$G" --headless --no-header --path "$T/dev" --script tones.gd -- "$T/home/examples" || exit 1
export RADIO_HOME="$T/home"
names="$*"; [ -n "$names" ] || names=$(grep -oE '^func test_\w+' "$here/try.gd" | cut -c6-)
for n in $names; do
  ( mkdir "$T/$n"; HOME="$T/$n" XDG_DATA_HOME="$T/$n" timeout 60 "$G" --headless --no-header --path "$T/dev" --script try.gd -- "$n" >"$T/$n.txt" 2>&1; echo "exit $?" >>"$T/$n.txt" ) &
  while [ "$(jobs -r | wc -l)" -ge 6 ]; do sleep 0.05; done
done; wait; bad=0
for n in $names; do
  if grep -qE "SCRIPT ERROR|Parse Error|FAIL" "$T/$n.txt" || ! grep -q "^exit 0" "$T/$n.txt" || grep -q "^0 checks" "$T/$n.txt"; then bad=1; cat "$T/$n.txt"; else grep -E "^ok" "$T/$n.txt"; fi
done; exit $bad
