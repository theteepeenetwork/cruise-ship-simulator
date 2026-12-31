extends SceneTree
# Headless test for the parts of the Gazette's Season (scripts/season.gd) and of what the Gazette minded
# (scripts/minded.gd) that need no ship: the cards, the counts that shrink with the ship and the percentages
# that do not, when a Season is won, lost or past saving, a file full of rubbish, and which complaint belongs
# to which cause. The rest is in the game's own self-test ("SEASON TEST", --autotest --savetest).
# Run:  godot --headless --path . -s tests/test_season.gd

const Season = preload("res://scripts/season.gd")
const Minded = preload("res://scripts/minded.gd")
const Pennants = preload("res://scripts/pennants.gd")

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func cruise(r: float, more: Dictionary = {}) -> Dictionary:
	return {"r": r, "regions": [], "fjords": 0, "dry": 0, "over": 0, "dear": 0, "sang": 0, "broken": 0, "dodged": 0}.merged(more, true)


func _init() -> void:
	var ids := {}
	for c in Season.CARDS:
		ids[c["id"]] = true
		check(c.has("title") and str(c["ask"]) != "" and str(c["blurb"]) != "" and str(c["won"]) != "" and not (c["conds"] as Array).is_empty() and Pennants.COLOURS.has(c["id"]), "%s has its words, a condition and a colour" % c["title"])
	check(ids.size() == 8, "eight different cards")

	# ---------------------------------------------------------------- the ship's size
	var w = Season.new()
	var cold: Dictionary = w.written(Season.find("cold"), 75)
	var quiet: Dictionary = w.written(Season.find("quiet"), 70)
	var full: int = int(cold["conds"][0][2])
	check(Season.need_of(cold, cold["conds"][0], 200) == full and Season.need_of(cold, cold["conds"][0], 100) == full, "a ship of 100 or more is asked for all of it")
	check(Season.need_of(cold, cold["conds"][0], 50) < full and Season.need_of(cold, cold["conds"][0], 10) == 1 and Season.need_of(quiet, quiet["conds"][0], 60) == 3, "a smaller one for fewer, and never for none")
	var tour: Dictionary = Season.find("tour")
	check(Season.need_of(tour, tour["conds"][0], 40) == 3, "three regions are three regions")

	for c in Season.CARDS:
		var low: int = int(c["mean"])
		check(Season.ask_for(c, 0.0) == low and Season.ask_for(c, 40.0) == low and Season.ask_for(c, 84.0) == maxi(low, 84 + int(c["form"])) and Season.ask_for(c, 100.0) <= Season.MOST, "%s asks more of a ship in form, never less than its own figure, and never the moon" % c["title"])

	check(Season.form([90.0, 90.0]) == 0.0 and Season.form([60.0, 90.0, 87.0, 84.0]) == 87.0, "her form is the mean of her last three")
	check(is_equal_approx(Season.form([90.0, 90.0, 90.0, 90.0, 90.0, 40.0, 40.0, 40.0]), 90.0 - Season.SLIP) and is_equal_approx(Season.form([90.0, 90.0, 90.0, 87.0, 87.0, 87.0]), 87.0), "three poor cruises do not buy an easy card, and an ordinary dip is let off")

	# ---------------------------------------------------------------- the judging
	var good: Array = []
	for i in 5:
		check(Season.judge(cold, good, 200) == "", "cold after %d good cruises: still on" % i)
		good.append(cruise(80.0, {"fjords": 1 if i < full else 0}))
	check(Season.judge(cold, good, 200) == "", "and won at the fifth")
	good[0]["fjords"] = 0
	check(Season.judge(cold, good, 200).contains("calls in the fjords"), "one call short is lost, and says so")
	check(Season.judge(cold, [cruise(0.0), cruise(0.0)], 200).contains("mean"), "past saving after two dreadful cruises")
	check(Season.judge(cold, [cruise(float(cold["mean"]) - 10.0)], 200) == "", "one middling cruise is not")
	var shape: Dictionary = w.written(Season.find("shipshape"), 0)
	check(Season.judge(shape, [cruise(5.0)], 200) == "" and Season.judge(shape, [cruise(95.0, {"broken": 1})], 200).contains("out of order"), "Shipshape cares for nothing but the rooms")
	var dry: Dictionary = w.written(Season.find("dry"), 72)
	check(Season.judge(dry, [cruise(90.0), cruise(90.0), cruise(90.0)], 200).contains("no port"), "too few cruises left to stay at sea")
	check(Season.judge(quiet, [cruise(90.0, {"sang": 3}), cruise(90.0, {"sang": 3})], 200).contains("6 left singing"), "the singers are added up")
	check(Season.total("regions", [cruise(1, {"regions": ["fjords"]}), cruise(1, {"regions": ["fjords", "ruins"]})]) == 2, "a region counts once")
	check(is_equal_approx(Season.wanted_now(cold, [cruise(float(cold["mean"]) - 4.0)]), float(cold["mean"]) + 1.0), "what is wanted from here on")

	# ---------------------------------------------------------------- the file
	var s = Season.new()
	s.pennants = ["net", "cold"]
	s.card = "quiet"
	s.size = 80
	s.asked = 81
	s.past = [80.0, 77.5]
	s.begun = true
	s.log = [cruise(71.0, {"sang": 2, "regions": ["ruins"]})]
	var t = Season.new()
	t.load_state(JSON.parse_string(JSON.stringify(s.save_state())))
	check(t.pennants == s.pennants and t.card == "quiet" and t.size == 80 and t.asked == 81 and t.past == [80.0, 77.5] and t.begun and t.log.size() == 1 and int(t.log[0]["sang"]) == 2 and t.log[0]["regions"] == ["ruins"] and is_equal_approx(t.log[0]["r"], 71.0), "a Season half sailed comes back")
	t.load_state({})
	check(t.pennants.is_empty() and t.card == "" and t.offers.is_empty() and not t.begun and t.log.is_empty(), "an old save has none")
	t.load_state({"pennants": ["net", "net", 7, "teapot"], "card": "teapot", "offers": "x", "log": 4, "size": "big", "begun": 3})
	check(t.pennants == ["net"] and t.card == "" and t.offers.is_empty() and t.size == 0 and not t.begun, "nor does a file full of rubbish")
	t.load_state({"card": "cold", "log": [{"r": 500}, 3, {}, {}, {}, {}, {}]})
	check(t.log.size() == 4 and t.log[0]["r"] == 100.0, "never more cruises than there is a Season for")
	t.setup(PackedStringArray(["--autotest"]), true)
	check(not t.on, "off under --autotest")
	t.setup(PackedStringArray(["--autotest", "--season=cold", "--seed=4"]), true)
	check(t.on and t.auto == "cold", "on with --season")

	# ---------------------------------------------------------------- what they minded
	var m = Minded.new()
	for pair in [["The Pool is closed!", Minded.QUEUES], ["Queue for the Bar!", Minded.QUEUES], ["The Toilets are out of order!", Minded.DIRT], ["Disgusting state of the Buffet", Minded.DIRT], ["Is this lift ever coming?", Minded.CRUSH], ["Stuck in a queue for the stairs", Minded.CRUSH],
		["Can't get to my cabin!", Minded.CRUSH], ["No toilets on this ship?!", Minded.LOO], ["No fun on this ship?!", Minded.BORED], ["The coach broke down", Minded.TRIPS], ["Daylight robbery at the Bar", Minded.TRIPS], ["Caught something aboard", Minded.SICK], ["The Captain's Table served an apology", Minded.FOOD]]:
		check(m.kind(pair[0]) == pair[1], "\"%s\" is %s" % [pair[0], Minded.NAMES[pair[1]]])
	m.hear("Queue for the Bar!", 8.0)
	m.hear("Queue for the Bar!", 0.0)
	m.hear("Rowdy passengers", 5.0)
	check(m.sum[Minded.QUEUES] == 8.0 and m.sum[Minded.SINGING] == 0.0, "only what was really lost, and the singing not twice")
	check(Minded.points_text(1.2) == "1 point a head" and Minded.points_text(22.6) == "23 points a head", "points, in words")
	m.sail()
	check(m.sum[Minded.QUEUES] == 0.0 and Minded.NAMES.size() == Minded.N and Minded.THE.size() == Minded.N, "each cruise starts from nothing")

	print("SEASON: PASS" if failed == 0 else "SEASON: FAIL (%d)" % failed)
	quit(0 if failed == 0 else 1)
