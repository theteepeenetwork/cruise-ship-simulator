#!/bin/bash
# Runs the three seed-7 ships and compares them with tests/baseline. Usage: tests/seed_check.sh [save]
# GODOT must point at the Godot 4 console binary (or be on PATH as "godot").
G="${GODOT:-godot}"
cd "$(dirname "$0")/.."
ok=0
run() { # name, flags
  "$G" --headless --path . -- --autotest --seed=7 $2 2>&1 | grep -v "^Godot Engine\|^$\|^OpenGL\|^Vulkan" > "tests/baseline/$1.new" &
}
run default ""; run starter "--starter"; run upper "--upper --upperextra --stairs=1 --lifts=1"; wait
for n in default starter upper; do
  if [ "$1" = "save" ]; then mv "tests/baseline/$n.new" "tests/baseline/$n.txt"; echo "saved $n ($(wc -l < tests/baseline/$n.txt) lines)";
  elif cmp -s "tests/baseline/$n.new" "tests/baseline/$n.txt"; then echo "SEED CHECK $n: IDENTICAL"; rm "tests/baseline/$n.new";
  else echo "SEED CHECK $n: DIFFERENT"; diff "tests/baseline/$n.txt" "tests/baseline/$n.new" | head -8; ok=1; fi
done
exit $ok
