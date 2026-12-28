#!/bin/bash
# Marks the forecast against real cruises: runs a spread of test ships, three cruises each,
# and compares what the forecast said at sailing with what came home.
# Usage: tests/forecast_check.sh [first seed]     GODOT must point at the Godot 4 console binary.
G="${GODOT:-godot}"
cd "$(dirname "$0")/.."
s0="${1:-100}"; tmp="$(mktemp)"; i=0
for k in 0 1 2 3 4 5; do
  s=$((s0 + k))
  for cfg in "" "--starter" "--stewards=4" "--blocks=7" "--starter --stewards=2" "--blocks=9 --upper --upperextra --stairs=2 --lifts=2 --stewards=8"; do
    "$G" --headless --path . -- --autotest --fcdata --seed=$s $cfg 2>&1 | grep FCDATA >> "$tmp" &
    i=$((i + 1)); if [ $((i % 6)) -eq 0 ]; then wait; fi
  done
done; wait
perl -ne 'next unless /FCDATA (.*)/; my %d = $1 =~ /(\w+)=(-?\d+)/g; $t++; $plain = $d{finc} - $d{fcost};
  $a++ if $plain >= 0 && $d{profit} < 0; $b++ if $d{fc} >= 0 && $d{profit} < 0; $c++ if $d{fc} < 0 && $d{profit} >= 0;
  $eo += abs($d{profit} - $plain); $en += abs($d{profit} - $d{fc}); $r += $d{refunds}; $fr += $d{fref}; $e -= $d{events}; $fe += $d{fev};
  END { printf "FORECAST CHECK: %d cruises\n  refunds: real \$%d, forecast \$%d a cruise\n  events:  real \$%d, forecast \$%d a cruise\n  average miss: \$%d (it would be \$%d without refunds and events)\n  forecast a profit, came home at a loss: %d (%d without)\n  forecast a loss, came home in profit: %d\n", $t, $r/$t, $fr/$t, $e/$t, $fe/$t, $en/$t, $eo/$t, $b+0, $a+0, $c+0 }' "$tmp"
rm -f "$tmp"
