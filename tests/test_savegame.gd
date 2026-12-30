extends SceneTree
# Headless test for scripts/savegame.gd and the save_state() / load_state() pair of every
# stateful module (excursions, prices, refit, provisions, entertainment).
# Run:  godot --headless --path . -s tests/test_savegame.gd

const SaveGame = preload("res://scripts/savegame.gd")
const Ports = preload("res://scripts/ports.gd")
const Excursions = preload("res://scripts/excursions.gd")
const Prices = preload("res://scripts/prices.gd")
const Refit = preload("res://scripts/refit.gd")
const Provisions = preload("res://scripts/provisions.gd")
const Entertainment = preload("res://scripts/entertainment.gd")

const SLOT := 97

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.0001


# What a save file does to a Dictionary: out to JSON text and back.
func through_json(d: Dictionary) -> Dictionary:
	var v = JSON.parse_string(JSON.stringify(d))
	if v is Dictionary:
		var out: Dictionary = v
		return out
	return {}


# Only JSON-safe things: String keys; null, bool, numbers, Strings, Arrays, Dictionaries.
func json_safe(v) -> bool:
	if v is Dictionary:
		for k in v:
			if not (k is String) or not json_safe(v[k]):
				return false
		return true
	if v is Array:
		for e in v:
			if not json_safe(e):
				return false
		return true
	return v == null or v is bool or v is int or v is float or v is String


func _init() -> void:
	test_excursions()
	test_prices()
	test_refit()
	test_provisions()
	test_entertainment()
	test_files()
	test_cells()
	print("")
	print("SAVEGAME: %s" % ("PASS" if failed == 0 else "FAIL"))
	quit(0 if failed == 0 else 1)


# ---------------------------------------------------------------- excursions
func test_excursions() -> void:
	var port_a := "flipflop_cay"
	var port_b := "sangria_sands"
	var list_a: Array = Ports.get_port(port_a)["excursions"]
	var list_b: Array = Ports.get_port(port_b)["excursions"]
	var a0: String = str(list_a[0]["name"])
	var a1: String = str(list_a[list_a.size() - 1]["name"])
	var b0: String = str(list_b[0]["name"])
	check(a0 != a1, "excursions: the test port has at least two excursions")

	var x = Excursions.new()
	x.set_level(port_a, a0, Excursions.LEVEL_PREMIUM)
	x.set_coach(port_a, a0, "luxury")
	x.set_offered(port_a, a1, false)
	x.set_level(port_b, b0, Excursions.LEVEL_BARGAIN)
	x.set_coach(port_b, b0, "banger")
	x.record_sale(port_a, a0, 50.0, 20.0)
	x.record_turned_away(port_a)
	var saved: Dictionary = x.save_state()
	check(json_safe(saved), "excursions: save_state is JSON-safe")
	check(not JSON.stringify(saved).contains("sales"), "excursions: the cruise stats are not saved")
	var d: Dictionary = through_json(saved)

	var y = Excursions.new()
	y.set_offered(port_b, b0, false)      # must be overwritten by the save
	y.load_state(d)
	check(y.level_of(port_a, a0) == 2 and y.coach_of(port_a, a0) == "luxury" and y.is_offered(port_a, a0), "excursions: level and coach survive the round trip")
	check(typeof(y.plan[port_a + "|" + a0]["level"]) == TYPE_INT, "excursions: levels come back as ints")
	check(not y.is_offered(port_a, a1) and y.is_offered(port_b, b0), "excursions: offered flags survive (and replace what was there)")
	check(y.level_of(port_b, b0) == 0 and y.coach_of(port_b, b0) == "banger", "excursions: second port survives")
	check(JSON.stringify(y.all_for(port_a)) == JSON.stringify(x.all_for(port_a)) and JSON.stringify(y.offer(port_b)) == JSON.stringify(x.offer(port_b)), "excursions: all_for() / offer() match the original")
	check(y.offer(port_a).size() == list_a.size() - 1, "excursions: the withdrawn excursion stays off sale")
	var fx: Dictionary = x.forecast(port_a, 30, true)
	var fy: Dictionary = y.forecast(port_a, 30, true)
	check(int(fx["sales"]) == int(fy["sales"]) and near(float(fx["margin"]), float(fy["margin"])), "excursions: forecast() matches the original")
	check(y.total_sales() == 0 and y.total_turned_away() == 0, "excursions: a loaded game starts with clean stats")
	check(JSON.stringify(y.save_state()) == JSON.stringify(saved), "excursions: saving the loaded state gives the same save")

	var z = Excursions.new()
	z.set_level(port_a, a0, 0)
	z.load_state({})
	check(z.level_of(port_a, a0) == 0, "excursions: load_state({}) keeps what is set")
	z.load_state({"something_new": 3, "plan": {
		"atlantis|Lost City Tour": {"offered": false, "level": 2.0, "coach": "luxury"},
		"no bar in this key": {"offered": false},
		port_a + "|" + a1: {"coach": "jetpack", "level": 9.0, "mystery": true},
		port_b + "|" + b0: "junk",
	}})
	check(z.plan.size() == 1 and z.level_of(port_a, a0) == 1, "excursions: unknown ports, junk entries and unknown keys are ignored")
	check(z.level_of(port_a, a1) == 2 and z.coach_of(port_a, a1) == "standard" and z.is_offered(port_a, a1), "excursions: missing and silly values fall back to defaults (level clamped)")


# ---------------------------------------------------------------- prices
func test_prices() -> void:
	var p = Prices.new()
	p.set_level("fare", 4)
	p.set_level("bar", 0)
	p.set_level("casino", 3)
	p.record_sale("bar", 40.0)
	p.record_balk("casino")
	var saved: Dictionary = p.save_state()
	check(json_safe(saved), "prices: save_state is JSON-safe")
	var d: Dictionary = through_json(saved)

	var q = Prices.new()
	q.load_state(d)
	var same := true
	for c in Prices.CATS:
		if q.level(c) != p.level(c) or not near(q.mult(c), p.mult(c)) or not near(q.joy(c, 0.6), p.joy(c, 0.6)) or not near(q.attract(c), p.attract(c)):
			same = false
	check(same, "prices: every category's level, mult, joy and attract match after the round trip")
	check(q.level("fare") == 4 and q.level("bar") == 0 and q.level("casino") == 3 and q.level("pool") == Prices.DEFAULT_LEVEL, "prices: the levels are the ones that were set")
	check(typeof(q.levels["fare"]) == TYPE_INT, "prices: levels come back as ints")
	check(near(q.fare_mult(), 1.35) and near(q.demand_mult(), 0.5) and near(q.arrival_mood(), -7.0), "prices: the fare effects follow")
	check(near(q.balk_chance("casino"), 0.08) and q.describe("bar") == p.describe("bar"), "prices: balk chance and flavour text follow")
	check(near(q.total_sales(), 0.0) and q.total_balks() == 0, "prices: a loaded game starts with clean stats")

	var r = Prices.new()
	r.set_level("shop", 1)
	r.load_state({})
	check(r.level("shop") == 1, "prices: load_state({}) keeps what is set")
	r.load_state({"levels": {"bar": 3.0, "minibar": 4.0, "pool": 99.0, "buffet": "lots"}, "extra": [1, 2]})
	check(r.level("bar") == 3 and r.level("shop") == 1 and r.level("pool") == 4 and r.level("buffet") == 2 and not r.has_cat("minibar"), "prices: missing categories keep their level, unknown ones are ignored, junk is skipped, levels clamp")
	r.load_state({"levels": "nonsense"})
	check(r.level("bar") == 3, "prices: a junk \"levels\" changes nothing")


# ---------------------------------------------------------------- refit
func test_refit() -> void:
	var r = Refit.new()
	var bill := 0.0
	bill += r.buy("lifeboats")
	bill += r.buy("lifeboats")
	bill += r.buy("hull")
	bill += r.buy("engines")
	bill += r.buy("hold")
	bill += r.buy("hold")
	bill += r.buy("gangway")
	bill += r.buy("gangway")
	bill += r.buy("gangway")
	var saved: Dictionary = r.save_state()
	check(json_safe(saved), "refit: save_state is JSON-safe")
	var d: Dictionary = through_json(saved)

	var s = Refit.new()
	s.load_state(d)
	var same := true
	for id in r.ids():
		if s.level(id) != r.level(id) or not near(s.next_cost(id), r.next_cost(id)):
			same = false
	for u in Refit.UPGRADES:
		if not near(s.value(u["key"]), r.value(u["key"])):
			same = false
	check(same, "refit: every level, next cost and effect value match after the round trip")
	check(s.level("lifeboats") == 2 and near(s.value("pax_limit"), 80.0) and near(s.value("hull_cols"), 35.0) and near(s.value("hold_bonus"), 260.0), "refit: the bought levels and their effects are back")
	check(typeof(s.levels["lifeboats"]) == TYPE_INT, "refit: levels come back as ints")
	check(s.is_maxed("gangway") and near(s.buy("gangway"), 0.0) and near(s.buy("lifeboats"), 9000.0), "refit: buying carries on from the loaded level")
	check(near(s.spent(), bill + 9000.0), "refit: the money spent so far is restored")
	check(s.summary().begins_with("Refits: Lifeboats 3/5, Hull Extension 1/2"), "refit: summary() reads the loaded levels")

	var t = Refit.new()
	t.buy("pilot")
	t.load_state({})
	check(t.level("pilot") == 1 and near(t.spent(), 1000.0), "refit: load_state({}) keeps what is there")
	t.load_state({"levels": {"engines": 2.0, "jacuzzi": 3.0, "hull": 99.0, "hold": -4.0, "livery": "shiny"}, "colour": "pink"})
	check(t.level("engines") == 2 and t.level("pilot") == 1 and t.level("hull") == 2 and t.level("hold") == 0 and t.level("livery") == 0, "refit: missing upgrades keep their level, junk is skipped, levels clamp")
	check(not t.levels.has("jacuzzi") and near(t.spent(), 1000.0), "refit: unknown upgrades are ignored and a missing \"paid\" is kept")


# ---------------------------------------------------------------- provisions
func test_provisions() -> void:
	var p = Provisions.new(500)
	p.buy("food", "slop", 30, "")
	p.buy("food", "decent", 60, "")
	p.buy("food", "fancy", 20, "")
	p.buy("drink", "", 90, "")
	p.buy("gifts", "", 45, "")
	p.consume("food")
	p.consume("drink")
	p.end_of_day()
	var saved: Dictionary = p.save_state()
	check(json_safe(saved), "provisions: save_state is JSON-safe")
	check(not saved.has("stats") and not saved.has("rate_scale"), "provisions: the cruise stats and the static rate_scale are not saved")
	var d: Dictionary = through_json(saved)

	var q = Provisions.new()
	q.load_state(d)
	var same := true
	for line in Provisions.LINES:
		for t in Provisions.tiers_of(line):
			if q.units(line, t) != p.units(line, t):
				same = false
	check(same and q.total_units() == p.total_units() and q.total_units() > 200, "provisions: every tier's stock matches after the round trip")
	check(q.capacity == 500 and q.free_space() == p.free_space(), "provisions: capacity and free space match")
	check(typeof(q.stock["food"]["fancy"]) == TYPE_INT and typeof(q.capacity) == TYPE_INT, "provisions: units and capacity come back as ints")
	check(q.summary() == p.summary() and q.serving_tier("food") == "fancy", "provisions: summary() and serving_tier() match")
	check(near(q.quote("drink", "", 1000, ""), p.quote("drink", "", 1000, "")) and q.fit(1000) == p.fit(1000), "provisions: buying is limited by the same free space")
	var sp: Dictionary = p.shortfall(40, 4)
	var sq: Dictionary = q.shortfall(40, 4)
	check(JSON.stringify(sp) == JSON.stringify(sq), "provisions: shortfall() matches")
	var cp: Dictionary = p.consume("food")
	var cq: Dictionary = q.consume("food")
	check(cq["ok"] and cq["tier"] == cp["tier"] and int(cq["left"]) == int(cp["left"]), "provisions: the next meal is served from the same stock")
	var ep: Dictionary = p.end_of_day()
	var eq: Dictionary = q.end_of_day()
	check(int(ep["total"]) == int(eq["total"]) and int(eq["total"]) > 0, "provisions: the same food goes off overnight")
	check(near(float(q.stats["spent"]), 0.0) and int(q.stats["served"]["food"]) == 1 and q.total_missed() == 0, "provisions: a loaded game starts with clean stats")

	var r = Provisions.new(300)
	r.buy("drink", "", 50, "")
	r.load_state({})
	check(r.capacity == 300 and r.units("drink") == 50, "provisions: load_state({}) keeps what is there")
	r.load_state({"stock": {"food": {"decent": 12.0, "caviar": 500.0, "slop": -3.0, "fancy": "some"}, "rum": {"standard": 9.0}, "gifts": 7.0}, "mood": "peckish"})
	check(r.capacity == 300 and r.units("food", "decent") == 12 and r.units("food") == 12 and r.units("drink") == 50 and r.units("gifts") == 0, "provisions: missing lines keep their stock; unknown lines, unknown tiers and junk are ignored")
	check(not r.stock.has("rum") and not r.stock["food"].has("caviar"), "provisions: nothing unknown is added to the hold")
	r.load_state({"capacity": 20.0})
	check(r.capacity == 20 and r.total_units() == 62 and r.free_space() == 0, "provisions: capacity alone loads, and stock over capacity is kept")


# ---------------------------------------------------------------- entertainment
func test_entertainment() -> void:
	var mix := {"nostalgia": 3.0, "party": 2.0, "family": 1.0}
	var e = Entertainment.new()
	e.set_day_kinds(["sea", "port", "sea", "port"])
	e.book(1, 1, "bingo")
	e.book(2, 0, "magic")
	e.book(2, 1, "bingo")
	e.book(3, 1, "tribute")
	e.book(4, 1, "bingo")
	e.begin_show(1, 1, 0.9)
	e.record_sale(1, 1, 15.0)
	var saved: Dictionary = e.save_state()
	check(json_safe(saved), "entertainment: save_state is JSON-safe")
	check(not saved.has("stats") and not saved.has("shows"), "entertainment: the cruise's results are not saved")
	var d: Dictionary = through_json(saved)

	var f = Entertainment.new()
	f.load_state(d)
	var same := true
	for day in range(0, 6):
		for slot in range(-1, 3):
			if f.booked(day, slot) != e.booked(day, slot) or f.repeats_before(day, slot) != e.repeats_before(day, slot):
				same = false
			if not near(f.attendance(day, slot), e.attendance(day, slot)) or not near(f.staleness(day, slot), e.staleness(day, slot)):
				same = false
			if not near(float(f.expected(day, slot, mix)["value"]), float(e.expected(day, slot, mix)["value"])):
				same = false
	check(same, "entertainment: bookings, repeats, attendance, staleness and forecasts match after the round trip")
	check(f.days == 4 and typeof(f.days) == TYPE_INT and f.sheet.size() == 4 and f.kinds == ["sea", "port", "sea", "port"], "entertainment: the length of the cruise and the port days are back")
	check(f.booked(2, 0) == "magic" and f.booked(4, 1) == "bingo" and f.booked(1, 0) == "" and f.booked_count() == 5, "entertainment: the sheet reads as it was booked")
	check(near(f.total_fees(), e.total_fees()) and near(f.fees_from(3), e.fees_from(3)) and near(f.total_fees(), 30.0 * 3 + 75.0 + 85.0), "entertainment: the fees add up the same")
	check(near(f.attendance(2, 0), 0.35) and f.repeats_before(4, 1) == 2, "entertainment: a port-day matinee is still thin and bingo is still going stale")
	check(f.stats.is_empty() and f.shows.is_empty() and f.report_text() == "", "entertainment: a loaded game starts with a clean cruise")
	var show: Dictionary = f.tick(1, 0.7, 0.9)
	check(show.get("act", "") == "bingo" and show["status"] == "ok" and near(float(show["fee"]), 30.0), "entertainment: the loaded sheet puts the show on")
	check(f.visit(1, 0.7, "nostalgia")["act"] == "bingo", "entertainment: and passengers get to see it")
	f.book(5, 0, "magic")
	f.set_days(5)
	f.book(5, 0, "magic")
	check(f.booked(5, 0) == "magic" and f.booked(4, 1) == "bingo", "entertainment: the loaded sheet can still be resized and booked")
	check(JSON.stringify(Entertainment.new().save_state()) == JSON.stringify({"days": 0, "sheet": [], "kinds": []}), "entertainment: an unbooked sheet saves as empty")

	var g = Entertainment.new()
	g.set_days(2)
	g.book(1, 0, "karaoke")
	g.load_state({})
	check(g.days == 2 and g.booked(1, 0) == "karaoke", "entertainment: load_state({}) keeps what is there")
	g.load_state({"sheet": [["", "knots"], ["juggling_otters", "bingo", "magic"], "junk", ["hypno"]], "encore": true})
	check(g.days == 4 and g.booked(1, 0) == "" and g.booked(1, 1) == "knots" and g.booked(2, 0) == "" and g.booked(2, 1) == "bingo", "entertainment: a sheet without \"days\" sets the length; unknown acts become the house band")
	check(g.booked(3, 0) == "" and g.booked(3, 1) == "" and g.booked(4, 0) == "hypno" and g.booked(4, 1) == "" and g.sheet[3].size() == 2, "entertainment: junk rows, short rows and extra slots are tolerated")
	check(g.kinds == ["sea", "sea", "sea", "sea"], "entertainment: missing \"kinds\" leaves every day a sea day")
	g.load_state({"days": 3.0, "kinds": ["port", "volcano", "port", "port", "port"]})
	check(g.days == 3 and g.booked(1, 1) == "knots" and g.kinds == ["port", "sea", "port"], "entertainment: \"days\" alone resizes and keeps bookings; odd and extra kinds are tolerated")


# ---------------------------------------------------------------- the save file
# Put this exact text in the test slot, behind SaveGame's back.
func raw_file(text: String) -> void:
	var f := FileAccess.open(SaveGame.path(SLOT), FileAccess.WRITE)
	f.store_string(text)
	f.close()


func test_files() -> void:
	check(SaveGame.VERSION == 1, "savegame: VERSION is 1")
	check(SaveGame.path(SLOT) == "user://save_97.json" and SaveGame.path(1) == "user://save_1.json", "savegame: path() is user://save_<slot>.json")
	SaveGame.remove(SLOT)
	check(not SaveGame.exists(SLOT), "savegame: slot 97 starts empty")
	check(SaveGame.read(SLOT).is_empty(), "savegame: reading a missing save gives {}")
	check(SaveGame.summary(SLOT) == "Empty", "savegame: summary of a missing save is \"Empty\"")
	SaveGame.remove(SLOT)      # removing nothing is not an error

	# A whole game's worth: every module plus the sort of thing game.gd will add.
	var x = Excursions.new()
	var port := "flipflop_cay"
	var ex: String = str(Ports.get_port(port)["excursions"][0]["name"])
	x.set_coach(port, ex, "banger")
	var p = Prices.new()
	p.set_level("bar", 4)
	var r = Refit.new()
	r.buy("hold")
	var v = Provisions.new(480)
	v.buy("food", "fancy", 33, "")
	var e = Entertainment.new()
	e.set_days(2)
	e.book(2, 1, "karaoke")
	var cells := [Vector2i(3, 4), Vector2i(-2, 17)]
	var data := {"voyage": 7, "money": 12340.4, "signed_acts": ["foam"], "carpet": SaveGame.cells_to(cells),
		"excursions": x.save_state(), "prices": p.save_state(), "refit": r.save_state(),
		"provisions": v.save_state(), "entertainment": e.save_state()}
	check(SaveGame.write(SLOT, data), "savegame: write() returns true")
	check(not data.has("version") and not data.has("saved_at"), "savegame: write() leaves the caller's Dictionary alone")
	check(SaveGame.exists(SLOT) and FileAccess.file_exists("user://save_97.json"), "savegame: the file exists afterwards")
	var d: Dictionary = SaveGame.read(SLOT)
	check(int(d.get("version", 0)) == SaveGame.VERSION, "savegame: the version is stamped in")
	var at: String = str(d.get("saved_at", ""))
	check(at.length() == 19 and at[4] == "-" and at[10] == " " and at[13] == ":" and at.begins_with(str(Time.get_date_dict_from_system()["year"])), "savegame: saved_at is a text timestamp (%s)" % at)
	check(int(d["voyage"]) == 7 and near(float(d["money"]), 12340.4) and d["signed_acts"] == ["foam"], "savegame: plain values read back")
	check(SaveGame.cells_from(d["carpet"]) == cells, "savegame: cells read back from the file")

	var x2 = Excursions.new()
	x2.load_state(d["excursions"])
	var p2 = Prices.new()
	p2.load_state(d["prices"])
	var r2 = Refit.new()
	r2.load_state(d["refit"])
	var v2 = Provisions.new()
	v2.load_state(d["provisions"])
	var e2 = Entertainment.new()
	e2.load_state(d["entertainment"])
	check(x2.coach_of(port, ex) == "banger" and p2.level("bar") == 4 and r2.level("hold") == 1, "savegame: excursions, prices and refit load from the file")
	check(v2.capacity == 480 and v2.units("food", "fancy") == 33 and e2.days == 2 and e2.booked(2, 1) == "karaoke", "savegame: provisions and entertainment load from the file")

	var s: String = SaveGame.summary(SLOT)
	check(s == "Cruise 7, $12,340, saved " + at.substr(0, 16), "savegame: summary() is one line for the menu (%s)" % s)
	check(SaveGame.write(SLOT, {"money": 950.0}), "savegame: writing again overwrites")
	check(not SaveGame.read(SLOT).has("voyage") and SaveGame.summary(SLOT).begins_with("$950, saved 2"), "savegame: summary() copes with missing keys")
	check(SaveGame._money(1234567.0) == "$1,234,567" and SaveGame._money(-2500.0) == "-$2,500" and SaveGame._money(0.0) == "$0", "savegame: money is written with commas")

	# Files that are there but are no use.
	for junk in ["{ this is not json", "[1, 2, 3]", "\"just a string\"", ""]:
		var f := FileAccess.open(SaveGame.path(SLOT), FileAccess.WRITE)
		f.store_string(junk)
		f.close()
		check(SaveGame.exists(SLOT) and SaveGame.read(SLOT).is_empty() and SaveGame.summary(SLOT).begins_with("Unreadable"), "savegame: an unusable file reads as {} and \"Empty\" (%s)" % junk)

	# The version stamp: this version reads, anything newer, missing or not a number does not.
	var raw_ok := true
	for good in ["{\"version\": 1, \"money\": 5}", "{\"version\": 1.0, \"money\": 5}", "{\"version\": %d, \"money\": 5}" % SaveGame.VERSION]:
		raw_file(good)
		var dg: Dictionary = SaveGame.read(SLOT)
		if dg.is_empty() or int(dg.get("money", 0)) != 5 or SaveGame.summary(SLOT) != "$5":
			raw_ok = false
	check(raw_ok, "savegame: a save stamped with the current version is read")
	for bad in ["{\"version\": %d, \"money\": 5}" % (SaveGame.VERSION + 1), "{\"version\": 1.5, \"money\": 5}", "{\"version\": 99, \"money\": 5}",
			"{\"money\": 5}", "{\"version\": \"1\", \"money\": 5}", "{\"version\": true, \"money\": 5}", "{\"version\": null, \"money\": 5}",
			"{\"version\": [1], \"money\": 5}", "{}"]:
		raw_file(bad)
		check(SaveGame.exists(SLOT) and SaveGame.read(SLOT).is_empty() and SaveGame.summary(SLOT).begins_with("Unreadable"),
			"savegame: a newer, missing or non-numeric version reads as {} and \"Empty\" (%s)" % bad)
	check(SaveGame.write(SLOT, {"version": 99, "money": 7.0}) and int(SaveGame.read(SLOT)["version"]) == SaveGame.VERSION,
		"savegame: write() always stamps its own version, so what it writes can be read back")

	# Atomic writes: the new save is built beside the old one and swapped in whole.
	var tmp: String = SaveGame.path(SLOT) + ".tmp"
	check(not FileAccess.file_exists(tmp) and not DirAccess.dir_exists_absolute(tmp), "savegame: write() leaves no temporary file behind")
	var stale := FileAccess.open(tmp, FileAccess.WRITE)
	stale.store_string("{ half a save from a crash last ti")
	stale.close()
	check(int(SaveGame.read(SLOT)["money"]) == 7, "savegame: a half-written temporary file does not affect the save that is there")
	check(SaveGame.write(SLOT, {"money": 8.0}) and int(SaveGame.read(SLOT)["money"]) == 8 and not FileAccess.file_exists(tmp),
		"savegame: the next write replaces a stale temporary file and cleans up")
	var listed := 0
	for name in DirAccess.get_files_at("user://"):
		if str(name).begins_with("save_97"):
			listed += 1
	check(listed == 1, "savegame: the slot is exactly one file on disk (%d)" % listed)
	# Make the write fail part-way (the temporary file cannot be created): the old save must survive.
	DirAccess.make_dir_absolute(tmp)
	var before: String = FileAccess.get_file_as_string(SaveGame.path(SLOT))
	check(not SaveGame.write(SLOT, {"money": 9.0}), "savegame: write() returns false when it cannot write")
	check(FileAccess.get_file_as_string(SaveGame.path(SLOT)) == before and int(SaveGame.read(SLOT)["money"]) == 8,
		"savegame: a failed write leaves the existing save untouched")
	DirAccess.remove_absolute(tmp)
	check(not DirAccess.dir_exists_absolute(tmp) and SaveGame.write(SLOT, {"money": 9.0}) and int(SaveGame.read(SLOT)["money"]) == 9,
		"savegame: and writing works again afterwards")

	SaveGame.remove(SLOT)
	check(not SaveGame.exists(SLOT) and not FileAccess.file_exists("user://save_97.json"), "savegame: remove() deletes the file")
	check(SaveGame.read(SLOT).is_empty() and SaveGame.summary(SLOT) == "Empty", "savegame: and the slot is empty again")


# ---------------------------------------------------------------- grid cells
func test_cells() -> void:
	check(SaveGame.cell_to(Vector2i(3, -4)) == [3, -4], "cells: cell_to gives [x, y]")
	check(SaveGame.cell_from([3, -4]) == Vector2i(3, -4), "cells: cell_from reads ints")
	check(SaveGame.cell_from([3.0, -4.0]) == Vector2i(3, -4) and SaveGame.cell_from([6.9999999, 2.0000001]) == Vector2i(7, 2), "cells: cell_from tolerates floats")
	check(typeof(SaveGame.cell_from([1.0, 2.0])) == TYPE_VECTOR2I, "cells: cell_from returns a Vector2i")
	check(SaveGame.cell_from([]) == Vector2i.ZERO and SaveGame.cell_from([5]) == Vector2i.ZERO and SaveGame.cell_from("3,4") == Vector2i.ZERO and SaveGame.cell_from(null) == Vector2i.ZERO and SaveGame.cell_from(["a", 2]) == Vector2i.ZERO, "cells: cell_from of junk is (0, 0)")
	var grid := {Vector2i(0, 0): true, Vector2i(12, 5): true, Vector2i(-1, 40): true}
	var arr: Array = SaveGame.cells_to(grid.keys())
	check(arr == [[0, 0], [12, 5], [-1, 40]] and json_safe(arr), "cells: cells_to turns a Dictionary's keys into JSON-safe pairs")
	var back: Array = SaveGame.cells_from(JSON.parse_string(JSON.stringify(arr)))
	check(back == grid.keys() and typeof(back[1]) == TYPE_VECTOR2I, "cells: cells_from brings them back through JSON as Vector2i")
	var again := {}
	for c in back:
		again[c] = true
	check(again.has(Vector2i(12, 5)) and again.size() == 3, "cells: and they work as Dictionary keys again")
	check(SaveGame.cells_to([]).is_empty() and SaveGame.cells_from([]).is_empty(), "cells: empty lists stay empty")
