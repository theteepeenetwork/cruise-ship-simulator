extends SceneTree
# Headless test for the parts of scripts/stars.gd (the Shipping Gazette's stars) and scripts/follies.gd
# (the follies) that need no ship: the thresholds, the extra conditions, the sentence about the next
# star, the fare, the catalogue and its prices, what each folly does to a sum, and the save file.
# What they do on a real deck is in the game's own self-test ("STARS TEST", --autotest --savetest).
# Run:  godot --headless --path . -s tests/test_stars.gd

const Stars = preload("res://scripts/stars.gd")
const Follies = preload("res://scripts/follies.gd")
const Career = preload("res://scripts/career.gd")
const Engineering = preload("res://scripts/engineering.gd")
const GameAudio = preload("res://scripts/audio.gd")

var failed := 0


class Ship:
	# As much of a ship as the Gazette looks at.
	var have := {}
	var rooms: Array = []
	var rating := 0.0
	var v_n := 0
	var v_furious := 0
	var wear_on := false
	var money := 0.0
	var gazette

	func count_rooms(type: String) -> int:
		return int(have.get(type, 0))


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func sail(s: Ship, gz, rating: float, n: int = 100, furious: int = 0) -> int:
	s.rating = rating
	s.v_n = n
	s.v_furious = furious
	gz.record(s)
	return gz.stars


func after(s: Ship, ratings: Array, n: int = 100, furious: int = 0) -> int:
	# The stars a ship has after these cruises, starting from nothing.
	var gz = Stars.new()
	for r in ratings:
		sail(s, gz, float(r), n, furious)
	return gz.stars


func _init() -> void:
	# ---------------------------------------------------------------- the numbers in the plan
	check(Stars.RATE.size() == 4 and float(Stars.RATE[0]) == 60.0 and float(Stars.RATE[1]) == 75.0 and float(Stars.RATE[2]) == 80.0 and float(Stars.RATE[3]) == 88.0 and Stars.OVER == 3 and Stars.TOP == 5, "two stars at 60%, three at 75%, four at 80%, five at 88%, over the last three cruises")
	check(Stars.FARE_PER_STAR == 0.03 and Stars.FARE_FROM == 3 and Stars.FURIOUS_MAX == 0.05, "3% on the fare for each star past three; no more than 5 in 100 furious")
	var gz = Stars.new()
	var plain = Ship.new()
	check(gz.on and gz.stars == 1 and gz.history.is_empty() and gz.fare_mult() == 1.0 and gz.stats() == {"stars": 1}, "a new ship has one star, and it does nothing to the fare")
	check(gz.next_wants(plain) == "Next star wants: a cruise rated 60% or better.", "and one plain sentence about the next: \"%s\"" % gz.next_wants(plain))
	check(gz.tip(plain) == "The Shipping Gazette gives her one star.\nNext star wants: a cruise rated 60% or better.", "the top bar's tooltip says both")

	# ---------------------------------------------------------------- the mean of the last three, one star at a time
	check(after(plain, [59.9]) == 1 and after(plain, [60.0]) == 2, "59.9% is one star and 60% is two")
	check(after(plain, [95.0]) == 2 and after(plain, [95.0, 95.0]) == 3, "a marvellous first cruise is two stars, not three: they are given out one at a time")
	gz = Stars.new()
	sail(plain, gz, 95.0)
	check(gz.moved == 1 and gz.rate(plain) == 3 and gz.next_wants(plain) == "Next star wants: one more cruise like her last. The Gazette gives them out one at a time.", "and the sentence says so: \"%s\"" % gz.next_wants(plain))
	check(after(plain, [74.0, 75.0, 75.0]) == 2 and after(plain, [75.0, 75.0, 75.0]) == 3 and after(plain, [70.0, 70.0, 70.0]) == 2, "74, 75, 75 is two stars; 75, 75, 75 is three; 70 all round, which used to be three, is two")
	check(after(plain, [10.0, 75.0, 75.0, 75.0]) == 2 and after(plain, [10.0, 75.0, 75.0, 75.0, 75.0]) == 3 and after(plain, [75.0, 75.0, 75.0, 10.0]) == 1, "only the last three count; a star is won one cruise at a time and lost as fast as the mean falls (three to one in a cruise)")
	gz = Stars.new()
	for r in [78.0, 78.0, 78.0, 40.0]:
		sail(plain, gz, r)
	check(gz.stars == 2 and gz.moved == -1 and is_equal_approx(gz.mean(), 196.0 / 3.0) and gz.history.size() == 3, "78, 78, 78, 40: a mean of 65%, two stars, one taken away")
	check(gz.report_line(plain) == "Shipping Gazette: two stars, one fewer than before. Next star wants: 75% or better over her last three cruises (now 65%).\n", "the report's paragraph: %s" % gz.report_line(plain).strip_edges())

	# ---------------------------------------------------------------- four stars: a Spa or a Captain's Table, and few furious
	check(after(plain, [99.0, 99.0, 99.0, 99.0, 99.0]) == 3, "no ship without a Spa or a Captain's Table has four stars, at any rating")
	gz = Stars.new()
	for i in 4:
		sail(plain, gz, 99.0)
	check(gz.next_wants(plain) == "Next star wants: a Spa or a Captain's Table.", "\"%s\"" % gz.next_wants(plain))
	var spa = Ship.new()
	spa.have = {"spa": 1}
	var table = Ship.new()
	table.have = {"table": 1}
	check(after(spa, [80.0, 80.0, 80.0]) == 4 and after(table, [80.0, 80.0, 80.0]) == 4 and after(spa, [79.0, 80.0, 80.0]) == 3, "either will do, at 80%: 79, 80, 80 is three")
	check(after(spa, [90.0, 90.0, 90.0], 100, 5) == 4 and after(spa, [90.0, 90.0, 90.0], 100, 6) == 3, "5 furious in 100 is four stars and 6 is three")
	gz = Stars.new()
	sail(spa, gz, 90.0, 200, 30)
	sail(spa, gz, 90.0, 200, 0)
	sail(spa, gz, 90.0, 200, 0)
	check(gz.stars == 4 and is_equal_approx(gz.furious_in_100(), 5.0), "the furious are counted over the same three cruises: 30 in 600 is 5 in 100, and four stars")
	sail(spa, gz, 90.0, 200, 31)
	check(gz.stars == 3 and gz.next_wants(spa) == "Next star wants: no more than 5 in 100 furious (now 6).", "31 in the last 600 is too many: \"%s\"" % gz.next_wants(spa))
	check(gz.fare_mult() == 1.0, "and the fare goes back where it was")

	# ---------------------------------------------------------------- five: both, a Suite, 88%, and nothing out of order
	var both = Ship.new()
	both.have = {"spa": 1, "table": 1}
	var grand = Ship.new()
	grand.have = {"spa": 1, "table": 2, "suite": 3}
	check(after(both, [95.0, 95.0, 95.0, 95.0, 95.0]) == 4 and after(spa, [95.0, 95.0, 95.0, 95.0, 95.0]) == 4, "both luxury rooms and no Suite is four stars at any rating; so is a Spa and a Suite short of a Table")
	gz = Stars.new()
	for i in 5:
		sail(spa, gz, 85.0)
	check(gz.next_wants(spa) == "Next star wants: 88% or better over her last three cruises (now 85%), a Captain's Table and a Suite.", "\"%s\"" % gz.next_wants(spa))
	check(Stars.listed([]) == "" and Stars.listed(["a"]) == "a" and Stars.listed(["a", "b"]) == "a and b" and Stars.listed(["a", "b", "c"]) == "a, b and c", "lists read as English")
	check(after(grand, [88.0, 88.0, 88.0, 88.0]) == 5 and after(grand, [88.0, 88.0, 88.0]) == 4 and after(grand, [87.0, 88.0, 88.0, 88.0, 88.0]) == 5 and after(grand, [88.0, 88.0, 88.0, 88.0, 87.0]) == 4, "all three and 88% is five stars, on the fourth cruise at the soonest; 87.7% is not")
	gz = Stars.new()
	for i in 4:
		sail(grand, gz, 92.0)
	check(gz.stars == 5 and is_equal_approx(gz.fare_mult(), 1.06) and gz.fare_words() == " Fares are up 6% on the strength of it." and gz.next_wants(grand).begins_with("Next star wants: nothing."), "five stars: fares up 6%, and nothing more to want")
	check(gz.report_line(grand) == "Shipping Gazette: five stars, the fifth new; fares up 6%. Next star wants: nothing. The Gazette has run out of stars, and has written to the printers.\n", "the report at five stars: %s" % gz.report_line(grand).strip_edges())
	grand.wear_on = true
	var bar := {"type": "bar", "wear": Engineering.BROKEN, "dead": false}
	var broken_n: int = Engineering.count_broken([bar])
	if broken_n == 1:
		grand.rooms = [bar]
		sail(grand, gz, 92.0)
		check(gz.stars == 4 and is_equal_approx(gz.fare_mult(), 1.03) and gz.next_wants(grand) == "Next star wants: nothing out of order at the gangway.", "a room out of order when she ties up costs the fifth: \"%s\"" % gz.next_wants(grand))
		grand.rooms = []
		sail(grand, gz, 92.0)
		check(gz.stars == 5 and gz.moved == 1, "and a cruise with everything working brings it back")
	else:
		check(true, "(a broken room needs a real room: see STARS TEST in --savetest)")

	# ---------------------------------------------------------------- off, as under --autotest
	var off = Stars.new()
	off.setup(PackedStringArray(["--seed=7"]), true)
	sail(grand, off, 99.0)
	check(not off.on and off.stars == 1 and off.history.is_empty() and off.fare_mult() == 1.0 and off.report_line(grand) == "" and off.header_stars(4) == 4 and off.stats() == {"stars": 0}, "under --autotest the Gazette prints nothing, moves no fare and leaves the report's stars alone")
	off.setup(PackedStringArray(["--stars"]), true)
	check(off.on and off.stars == 1, "--stars switches it on")
	off.setup(PackedStringArray(["--stars=4"]), true)
	check(off.on and off.stars == 4 and off.history.size() == 3 and off.rate(spa) == 4 and is_equal_approx(off.fare_mult(), 1.03), "--stars=4 starts with four, and three cruises that earned them")
	off.setup(PackedStringArray([]), false)
	check(off.on, "and in real play it is on")

	# ---------------------------------------------------------------- the save file
	var back = Stars.new()
	back.load_state(JSON.parse_string(JSON.stringify(gz.save_state())))
	check(back.stars == gz.stars and back.history.size() == 3 and is_equal_approx(back.mean(), gz.mean()) and typeof(back.history[0]["n"]) == TYPE_INT, "stars and the three cruises behind them survive a save")
	back.load_state({})
	check(back.stars == 1 and back.history.is_empty() and back.moved == 0, "a save from before the Gazette loads with one star")
	back.load_state({"stars": "lots", "history": "none"})
	check(back.stars == 1 and back.history.is_empty(), "and so does nonsense")
	back.load_state({"stars": 9.0, "history": [{"r": 80.0, "n": 10.0, "f": 1.0, "b": 0.0}, 4, {"r": 81.0}, {"r": 82.0}, {"r": 83.0}]})
	check(back.stars == 5 and back.history.size() == 3 and float(back.history[0]["r"]) == 81.0 and int(back.history[0]["n"]) == 0, "too many stars are five, and too many cruises are the last three")

	# ---------------------------------------------------------------- the follies: the catalogue
	var want := {"barge": [20000.0, 0], "taps": [30000.0, 0], "helipad": [40000.0, 4], "orchestra": [25000.0, 0], "funnel": [100000.0, 5]}
	var list_ok: bool = Follies.LIST.size() == 5
	for f in Follies.LIST:
		list_ok = list_ok and want.has(f["id"]) and float(f["cost"]) == float(want[f["id"]][0]) and int(f["stars"]) == int(want[f["id"]][1]) and str(f["name"]) != "" and str(f["blurb"]).length() > 10 and str(f["does"]).length() > 5
	check(list_ok, "five follies: Fireworks Barge $20,000, Gold Taps $30,000, Helipad $40,000 (four stars), Ship's Orchestra $25,000, Solid Gold Funnel $100,000 (five)")
	check(Follies.FIREWORKS_FEE == 1200.0 and Follies.FIREWORKS_MOOD == 6.0 and Follies.TAPS_DIRT == 0.75 and Follies.ORCHESTRA_DAY == 150.0 and Follies.ORCHESTRA_MORE == 1.2 and Follies.HELI_CALLOUT == 150.0 and Engineering.CALLOUT_FEE == 350.0,
		"$1,200 and +6 for the fireworks, Toilets 25% slower to dirty, $150 a day and a fifth more for the orchestra, call-outs $150 and not $350")
	var funnel: Dictionary = Follies.new().get_folly("funnel")
	check(str(funnel["blurb"]) == "It does nothing. It is gold.", "the Solid Gold Funnel: \"%s\"" % str(funnel["blurb"]))
	var fo = Follies.new()
	check(fo.count() == 0 and fo.dirt("toilet") == 1.0 and fo.theatre_time() == 1.0 and fo.amuse("theatre") == 1.0 and fo.daily() == 0.0 and fo.callout_fee() == 350.0 and fo.cruise_cost() == 0.0 and fo.spent() == 0.0 and fo.cost_note() == "" and fo.stats() == {"follies": 0},
		"a ship with none: every sum is as it was")
	fo.setup(PackedStringArray(["--follies=all", "--fireworks"]), true)
	check(not fo.on and fo.count() == 5 and fo.lit and fo.spent() == 215000.0 and fo.dirt("toilet") == 0.75 and fo.dirt("buffet") == 1.0 and is_equal_approx(fo.theatre_time(), 1.0 / 1.2) and fo.amuse("theatre") == 1.2 and fo.amuse("casino") == 1.0
		and fo.daily() == 150.0 and fo.callout_fee() == 150.0 and fo.cruise_cost() == 1200.0 and fo.stats() == {"follies": 5}, "--follies=all --fireworks: all five for $215,000, and each does its sum")
	check(fo.summary() == "FOLLIES: barge, taps, helipad, orchestra, funnel; fireworks lit", fo.summary())
	fo.setup(PackedStringArray(["--follies=taps,moat"]), true)
	var one = Follies.new()
	one.setup(PackedStringArray(["--follies=taps"]), true)
	check(one.count() == 1 and one.has("taps") and not one.lit and one.cruise_cost() == 0.0 and one.shelf_sub() == "No barge yet", "--follies=taps: one, and no fireworks without a barge")
	one.setup(PackedStringArray(["--follies"]), true)
	check(one.on, "--follies opens the shop under --autotest; without it nothing can be bought")

	# ---------------------------------------------------------------- the gates
	var purse = Ship.new()
	purse.gazette = Stars.new()
	purse.money = 39999.0
	var shop = Follies.new()
	check(shop.block_reason(purse, "barge") == "" and shop.block_reason(purse, "taps") == "" and shop.block_reason(purse, "orchestra") == "" and shop.block_reason(purse, "helipad") == "Needs four stars" and shop.block_reason(purse, "funnel") == "Needs five stars" and shop.block_reason(purse, "moat") == "No such thing",
		"one star and $39,999: three within reach, two waiting for stars")
	purse.gazette.grant(4)
	check(shop.block_reason(purse, "helipad") == "Can't afford" and shop.block_reason(purse, "funnel") == "Needs five stars", "four stars: the Helipad wants only the money now")
	purse.gazette.grant(5)
	purse.money = 100000.0
	check(shop.block_reason(purse, "funnel") == "" and shop.block_reason(purse, "helipad") == "", "five stars and $100,000: the Funnel")
	shop.owned["funnel"] = true
	check(shop.block_reason(purse, "funnel") == "Fitted", "and only one of each")

	# ---------------------------------------------------------------- the switch, and the save file
	var sw = Follies.new()
	sw.load_state({"owned": ["barge", "orchestra"], "lit": true})
	check(sw.count() == 2 and sw.lit and sw.cruise_cost() == 1200.0 and sw.shelf_sub() != "No barge yet" and sw.rows(null).size() == 1, "a saved barge comes back lit, and the forecast has its line")
	sw.fired = true
	check(sw.cruise_cost() == 0.0 and sw.shelf_sub() == "Gone up" and sw.cost_note() == "  (fireworks $1,200)", "once they have gone up there is nothing more to pay this cruise")
	sw.sail(null)
	check(not sw.fired and sw.lit and not sw.showing(), "and the next cruise starts with a full barge")
	var kept = Follies.new()
	kept.load_state(JSON.parse_string(JSON.stringify(sw.save_state())))
	check(kept.count() == 2 and kept.has("barge") and kept.has("orchestra") and kept.lit, "follies and the switch survive a save")
	kept.load_state({})
	check(kept.count() == 0 and not kept.lit, "a save from before the follies loads with none")
	kept.load_state({"owned": ["taps", "moat", 3, "taps"], "lit": true})
	check(kept.count() == 1 and kept.has("taps") and not kept.lit, "unknown follies are left on the quay, and nothing is lit without a barge")
	kept.load_state({"owned": "everything", "lit": "yes"})
	check(kept.count() == 0 and not kept.lit, "and nonsense is none")

	# ---------------------------------------------------------------- the career's three
	var c = Career.new()
	var titles := {}
	for g in Career.GOALS:
		if ["four_star", "five_star", "because_we_could"].has(g["id"]):
			titles[g["id"]] = [str(g["title"]), int(g["anchors"]), str(g["tier"])]
	check(titles == {"four_star": ["Four Stars", 4, "admiral"], "five_star": ["Five Stars", 4, "admiral"], "because_we_could": ["Because We Could", 4, "admiral"]}, "three Admiral's goals, four anchors each: Four Stars, Five Stars, Because We Could")
	check(c.rank_at(1) == 3 and c.rank_at(2) == 8 and c.rank_at(3) == 16 and c.rank_at(4) == 28 and c.rank_at(5) == 42 and c.rank_at(6) == 60, "and the ranks are where they were: 3, 8, 16, 28, 42 and 60 anchors")

	# ---------------------------------------------------------------- the sound
	check(GameAudio.SOUNDS.has("fireworks") and float(GameAudio.MIN_GAP["fireworks"]) >= 2.0 and float(GameAudio.LEVEL["fireworks"]) <= 0.7, "the fireworks have a sound, no louder than the gong and not twice in two seconds")

	print("STARS: %s" % ("PASS" if failed == 0 else "FAIL (%d)" % failed))
	quit()
