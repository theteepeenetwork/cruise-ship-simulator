extends RefCounted
# Cruise Shipulator - the self-test for the gangways (scripts/gangways.gd).
#
# Run with the others by `--autotest --savetest` (scripts/selftests.gd calls run()). One gangway is exactly what it
# always was; four hurry a crowd and nobody else; every one stands on deck that can be walked to, and stands aside for
# a wall; passengers share them out; the forecast keeps step; and a save with the old, single upgrade still loads. One line, ending in PASS or FAIL.

const Gangways = preload("res://scripts/gangways.gd")
const Forecast = preload("res://scripts/forecast.gd")
const Pax = preload("res://scripts/passenger.gd")

var why := ""


func note(ok: bool, what: String) -> bool:
	if not ok:
		why += " [" + what + "]"
	return ok


func run(g) -> void:
	var levels: Dictionary = g.refit.levels.duplicate()
	var walls: Dictionary = g.walls.duplicate()

	g.refit.set_level("gangway", 0)
	var one: bool = note(Gangways.count(g) == 1 and g.gangs.gates(g) == [g.GANGWAY] and Gangways.gap(g, 200) == 1.2 and Gangways.gap(g, 16) == 1.2 and Gangways.fee(g, 200) == 0.0, "one gangway is not as it was")
	one = note(is_equal_approx(Forecast.gangway_days(g, 200), 2.9) and Forecast.gangway_days(g, 40) == 0.0, "the forecast with one") and one

	var crowd := true
	var last: float = Gangways.board_days(g, 200)
	var last_fc: float = Forecast.gangway_days(g, 200)
	for lv in [1, 2, 3]:
		g.refit.set_level("gangway", lv)
		crowd = note(Gangways.count(g) == lv + 1 and Gangways.board_days(g, 200) < last - 0.3 and Forecast.gangway_days(g, 200) < last_fc - 0.3, "level %d hurries nobody" % lv) and crowd
		crowd = note(Gangways.gap(g, 40) == 1.2 and Gangways.fee(g, 40) == 0.0 and Forecast.gangway_days(g, 40) == 0.0 and Gangways.fee(g, 200) == 10.0 * lv, "level %d and forty aboard" % lv) and crowd
		last = Gangways.board_days(g, 200)
		last_fc = Forecast.gangway_days(g, 200)
	crowd = note(last < 1.6, "200 aboard still take %.2f days" % last) and crowd

	# ---- four of them, on open deck, each reached from the first; a wall where one stood moves it along
	var all: Array = g.gangs.gates(g).duplicate()
	var stand: bool = note(all.size() == 4 and all[0] == g.GANGWAY, "%d stand" % all.size())
	for c in all:
		stand = note(g.walkable(c) and c.x == g.GANGWAY.x and (c == g.GANGWAY or not g.find_path(c, g.GANGWAY).is_empty()) and all.count(c) == 1, "no way in at %s" % str(c)) and stand
	var share := true
	for i in 8:
		var p = Pax.new()
		p.gate = i
		share = note(g.gangs.gate(g, p) == all[i % all.size()], "passenger %d" % i) and share
	var aside := true
	if all.size() > 1:
		g.walls[all[1]] = true
		g.rebuild_nav()
		var now: Array = g.gangs.gates(g)
		aside = note(not now.has(all[1]) and now[0] == g.GANGWAY, "one stands in a wall")
	g.walls = walls
	g.rebuild_nav()

	# ---- saved, and an old save with the one upgrade there used to be
	var again = g.refit.get_script().new()
	again.load_state(JSON.parse_string(JSON.stringify(g.refit.save_state())))
	var saved: bool = note(again.level("gangway") == 3, "saved")
	g.refit.set_level("gangway", 1)
	again.load_state(JSON.parse_string(JSON.stringify(g.refit.save_state())))
	saved = note(again.level("gangway") == 1 and again.next_cost("gangway") == 6000.0 and is_equal_approx(again.value("board_gap_mult"), 0.6), "old save") and saved

	g.refit.levels = levels
	g.apply_refit()
	print("GANGWAY TEST: %s  one as before %s, a crowd hurried %s (200 in %.2f days), four stand %s, shared out %s, stands aside %s, saved %s%s" % ["PASS" if one and crowd and stand and share and aside and saved else "FAIL", one, crowd, last, stand, share, aside, saved, why])
