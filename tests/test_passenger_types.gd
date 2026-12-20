extends SceneTree
# Headless checks for scripts/passenger_types.gd.
# Run:  godot --headless --path . -s tests/test_passenger_types.gd

const PT = preload("res://scripts/passenger_types.gd")

# Copied from game.gd for the paper value model (kept local so the test needs no scene).
const DECAY := {"food": 0.6, "loo": 0.9, "fun": 0.8, "rest": 0.45, "shop": 0.3}
const DAY_LEN := 80.0
const VENUE := {      # gain, price, joy, dirt
	"buffet": [100.0, 14.0, 1.5, 2.0], "toilet": [100.0, 0.0, 0.0, 3.0], "bar": [35.0, 9.0, 2.0, 1.2],
	"theatre": [85.0, 18.0, 5.0, 0.8], "shop": [100.0, 22.0, 3.0, 0.6], "pool": [55.0, 5.0, 4.0, 1.0],
	"cabins": [100.0, 0.0, 0.0, 2.5],
}
const NEED_ROOMS := {"food": ["buffet"], "loo": ["toilet"], "fun": ["bar", "theatre", "pool"], "rest": ["cabins"], "shop": ["shop"]}
const FARE_PER_DAY := 64.0      # the opening $192 ticket over 3 days
const PORT_DAY_SHARE := 0.33
const EXC_MARGIN := 25.0        # typical excursion price minus cost

const MULT_KEYS := ["speed", "patience", "spend", "dirt_tolerance", "mess", "shore_go", "shore_paid", "fare", "fuss"]
const ALL_KEYS := ["id", "name", "short", "crowd", "desc", "tag", "color", "lines", "decay", "speed", "patience", "spend",
	"pref", "dirt_tolerance", "mess", "shore_go", "shore_paid", "exc_risk", "exc_price", "fare", "fuss", "price_sens"]

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func base_ctx() -> Dictionary:
	return {"regions": ["tropics"], "days": 3, "appeal": 40.0, "price_level": 1.0, "reputation": 60.0,
		"rooms": {"checkin": 1, "cabins": 4, "buffet": 1, "toilet": 2, "bar": 1, "theatre": 1, "shop": 1, "pool": 1}}


func with(key: String, value) -> Dictionary:
	var c: Dictionary = base_ctx()
	c[key] = value
	return c


func with_room(room: String, n: int) -> Dictionary:
	var c: Dictionary = base_ctx()
	var rooms: Dictionary = c["rooms"]
	rooms[room] = n
	return c


func share(ctx: Dictionary, id: String) -> float:
	var w: Dictionary = PT.mix_weights(ctx)
	return float(w[id])


func print_mix(label: String, ctx: Dictionary) -> void:
	var w: Dictionary = PT.mix_weights(ctx)
	var row := "   %-34s" % label
	for id in PT.ids():
		row += " %4d%%" % int(round(float(w[id]) * 100.0))
	print(row)
	print("      why: " + " | ".join(PackedStringArray(PT.mix_reasons(ctx))))


# Paper model of one passenger of this type for one day on a ship with these
# rooms (cabins and toilets are assumed). Returns income and trouble figures.
func paper(id: String, have: Array) -> Dictionary:
	var t: Dictionary = PT.get_type(id)
	var spend_mult: float = t["spend"]
	var onboard := 0.0
	var joy := 0.0
	var visits := 0.0
	var dirt := 0.0
	for need in NEED_ROOMS:
		var rooms: Array = []
		for nr in NEED_ROOMS[need]:
			if have.has(nr) or nr == "cabins" or nr == "toilet":
				rooms.append(nr)
		if rooms.is_empty():
			continue
		var wsum := 0.0
		for r in rooms:
			wsum += PT.pref(id, r)
		var drop: float = float(DECAY[need]) * PT.decay(id, need) * DAY_LEN
		for r in rooms:
			var v: Array = VENUE[r]
			var frac: float = PT.pref(id, r) / wsum
			var n: float = drop * frac / float(v[0])
			visits += n
			onboard += n * float(v[1]) * spend_mult
			joy += n * float(v[2]) * PT.pref(id, r)
			dirt += n * float(v[3]) * float(t["mess"])
	var ch: Dictionary = PT.shore_chances(id)
	var exc: float = PORT_DAY_SHARE * float(ch["ashore"]) * float(ch["paid"]) * EXC_MARGIN * (1.0 + 0.5 * float(t["exc_price"]))
	var fare: float = FARE_PER_DAY * float(t["fare"])
	# Trouble: how often they need something x how badly they take waiting for it,
	# plus corridor time (slow walkers), plus the mess they make and mind.
	var queue_trouble: float = visits / float(t["patience"]) * float(t["fuss"])
	var corridor: float = visits / float(t["speed"])
	var dirt_trouble: float = dirt / float(t["dirt_tolerance"]) * float(t["fuss"])
	var trouble: float = queue_trouble + 0.5 * corridor + 0.25 * dirt_trouble
	return {"fare": fare, "onboard": onboard, "exc": exc, "income": fare + onboard + exc, "joy": joy,
		"visits": visits, "queue": queue_trouble, "corridor": corridor, "dirt": dirt_trouble, "trouble": trouble}


func _init() -> void:
	var ids: Array = PT.ids()
	var def: String = PT.default_type()

	# ---------------------------------------------------------------- the table
	check(ids.size() >= 5 and ids.size() <= 6, "5 or 6 bookable types (%d)" % ids.size())
	check(not ids.has(def), "default type is not in the bookable list")
	var keys_ok := true
	var range_ok := true
	var text_ok := true
	var tags := {}
	var colours := {}
	var all_ids: Array = ids.duplicate()
	all_ids.append(def)
	for id in all_ids:
		var t: Dictionary = PT.get_type(id)
		for k in ALL_KEYS:
			if not t.has(k):
				keys_ok = false
				print("      %s lacks %s" % [id, k])
		if not keys_ok:
			continue
		for k in MULT_KEYS:
			var v: float = t[k]
			if v < 0.4 or v > 2.0:
				range_ok = false
				print("      %s.%s = %s outside 0.4..2.0" % [id, k, v])
		var dec: Dictionary = t["decay"]
		for need in PT.NEEDS:
			if not dec.has(need) or float(dec[need]) < 0.4 or float(dec[need]) > 2.0:
				range_ok = false
				print("      %s.decay.%s missing or outside 0.4..2.0" % [id, need])
		var prefs: Dictionary = t["pref"]
		for room in PT.PREF_ROOMS:
			if not prefs.has(room) or float(prefs[room]) < 0.4 or float(prefs[room]) > 2.0:
				range_ok = false
				print("      %s.pref.%s missing or outside 0.4..2.0" % [id, room])
		for k in ["exc_risk", "exc_price"]:
			var taste: float = t[k]
			if taste < -1.0 or taste > 1.0:
				range_ok = false
				print("      %s.%s outside -1..1" % [id, k])
		var sens: float = t["price_sens"]
		if sens < -1.5 or sens > 3.0:
			range_ok = false
		var tag: String = t["tag"]
		var lines: Array = t["lines"]
		var col: Color = t["color"]
		if tag.length() != 1 or tags.has(tag) or str(t["name"]) == "" or str(t["desc"]) == "" or str(t["short"]) == "" \
				or str(t["id"]) != id or colours.has(col.to_html()):
			text_ok = false
			print("      bad text, tag or colour on %s" % id)
		if id != def and (lines.size() < 3 or lines.size() > 5):
			text_ok = false
			print("      %s has %d lines" % [id, lines.size()])
		for l in lines:
			if str(l).length() < 3 or str(l).length() > 34:
				text_ok = false
				print("      %s line too long or short: %s" % [id, l])
		tags[tag] = true
		colours[col.to_html()] = true
	check(keys_ok, "every type has every documented key")
	check(range_ok, "multipliers, decay and prefs all within 0.4..2.0; tastes within -1..1; price_sens within -1.5..3")
	check(text_ok, "names, descriptions, unique one-letter tags, unique colours, 3-5 short lines")

	# ---------------------------------------------------------------- default type
	var d: Dictionary = PT.get_type(def)
	var neutral := true
	for k in MULT_KEYS:
		if not is_equal_approx(float(d[k]), 1.0):
			neutral = false
	for need in PT.NEEDS:
		if not is_equal_approx(PT.decay(def, need), 1.0):
			neutral = false
	for room in PT.PREF_ROOMS:
		if not is_equal_approx(PT.pref(def, room), 1.0) or not is_zero_approx(PT.room_bias(def, room)):
			neutral = false
	if not is_zero_approx(float(d["exc_risk"])) or not is_zero_approx(float(d["exc_price"])):
		neutral = false
	check(neutral, "default type is all-neutral (multipliers 1.0, tastes 0.0, no room bias)")
	var ch: Dictionary = PT.shore_chances(def)
	check(is_equal_approx(float(ch["ashore"]), 0.8) and is_equal_approx(float(ch["ashore"]) * float(ch["paid"]), 0.55),
		"default shore chances reproduce today's 80% ashore, 55% on an excursion")
	var ex := {"name": "Test Trip", "price": 85.0, "cost": 45.0, "capacity": 10, "appeal": 9, "risk": 0.28, "duration": 0.4}
	check(is_equal_approx(PT.excursion_score(def, ex, 0.5), 4.5), "default excursion score is appeal x roll")
	check(PT.get_type("martian")["id"] == def and is_equal_approx(PT.pref("pensioner", "casino"), 1.0),
		"unknown type gives the default; unknown room type gets pref 1.0")
	var copy: Dictionary = PT.get_type("pensioner")
	copy["speed"] = 9.0
	check(is_equal_approx(float(PT.get_type("pensioner")["speed"]), 0.75), "get_type returns a copy, the table cannot be edited")
	var risky := {"price": 85.0, "appeal": 7, "risk": 0.28}
	var safe := {"price": 30.0, "appeal": 7, "risk": 0.03}
	check(PT.excursion_score("party", risky, 0.5) > PT.excursion_score("party", safe, 0.5)
		and PT.excursion_score("pensioner", risky, 0.5) < PT.excursion_score("pensioner", safe, 0.5)
		and PT.excursion_score("roller", risky, 0.5) > PT.excursion_score("roller", safe, 0.5)
		and PT.excursion_score("pincher", risky, 0.5) < PT.excursion_score("pincher", safe, 0.5),
		"excursion taste: party and rollers pick the risky dear trip, pensioners and pinchers the safe cheap one")
	check(PT.line("party", 0.0) != "" and PT.line("party", 0.999) != "" and PT.line("party", 1.0) != "", "line() is safe at both ends of the roll")

	# ---------------------------------------------------------------- mix weights
	var w: Dictionary = PT.mix_weights(base_ctx())
	var total := 0.0
	for id in ids:
		total += float(w.get(id, -1.0))
	check(w.size() == ids.size() and is_equal_approx(total, 1.0), "weights: one share per type, summing to 1.0 (%.4f)" % total)
	var empty: Dictionary = PT.mix_weights({})
	var etotal := 0.0
	for id in ids:
		etotal += float(empty[id])
	check(is_equal_approx(etotal, 1.0), "an empty ctx still gives a valid mix")

	check(share(with("regions", ["fjords"]), "pensioner") > share(base_ctx(), "pensioner") * 1.5, "fjords raise pensioners")
	check(share(with("regions", ["ruins"]), "culture") > share(base_ctx(), "culture") * 1.5, "ruins raise culture vultures")
	check(share(with("regions", ["fjords"]), "family") < share(base_ctx(), "family")
		and share(with("regions", ["fjords"]), "party") < share(base_ctx(), "party"), "fjords lower families and party animals")
	check(share(with("regions", []), "party") > share(with("regions", ["ruins"]), "party"), "a cruise to nowhere beats ruins for party animals")
	check(share(with("days", 8), "pensioner") > share(base_ctx(), "pensioner")
		and share(with("days", 8), "party") < share(base_ctx(), "party"), "long cruises raise pensioners, lower party animals")
	check(share(with("appeal", 85.0), "roller") > share(base_ctx(), "roller")
		and share(with("appeal", 85.0), "pincher") < share(base_ctx(), "pincher"), "a dazzling itinerary raises high rollers, lowers pinchers")
	check(share(with("price_level", 1.5), "pincher") < share(base_ctx(), "pincher") * 0.6
		and share(with("price_level", 1.5), "roller") > share(base_ctx(), "roller") * 1.4, "dear tickets drive off pinchers and draw high rollers")
	check(share(with("price_level", 0.7), "pincher") > share(base_ctx(), "pincher") * 1.4
		and share(with("price_level", 0.7), "family") > share(with("price_level", 1.3), "family"), "cheap tickets draw pinchers and families")
	check(share(with("reputation", 90.0), "roller") > share(with("reputation", 30.0), "roller") * 2.0
		and share(with("reputation", 90.0), "pincher") < share(with("reputation", 30.0), "pincher"), "reputation draws high rollers, a bad name leaves you the pinchers")
	var ruins_no_theatre: Dictionary = with_room("theatre", 0)
	ruins_no_theatre["regions"] = ["ruins"]
	check(share(ruins_no_theatre, "culture") < share(with("regions", ["ruins"]), "culture") * 0.6
		and share(ruins_no_theatre, "pensioner") < share(with("regions", ["ruins"]), "pensioner"), "on a ruins cruise, no theatre lowers culture vultures and pensioners")
	check(share(with_room("pool", 0), "family") < share(base_ctx(), "family") * 0.6
		and share(with_room("pool", 2), "family") > share(base_ctx(), "family"), "no pool lowers families, a second pool raises them")
	check(share(with_room("bar", 0), "party") < share(base_ctx(), "party") * 0.5
		and share(with_room("bar", 3), "party") > share(base_ctx(), "party"), "no bar lowers party animals, three bars raise them")
	check(share(with_room("shop", 0), "roller") < share(base_ctx(), "roller"), "no gift shop lowers high rollers")
	check(share(with_room("pool", 9), "family") == share(with_room("pool", 2), "family"), "room bonuses cap (nine pools is no better than two)")

	# make_ctx agrees with the ports table.
	var mc: Dictionary = PT.make_ctx(["flipflop_cay", "sangria_sands"], 1.1, 55.0, {"bar": 1})
	var mregions: Array = mc["regions"]
	check(mregions == ["tropics", "tropics"] and int(mc["days"]) == 5 and float(mc["appeal"]) > 0.0
		and is_equal_approx(float(mc["price_level"]), 1.1), "make_ctx reads regions, days and appeal from the itinerary")

	# ---------------------------------------------------------------- mix tables
	var starter := {"checkin": 1, "cabins": 3, "buffet": 1, "toilet": 1, "bar": 1}
	var full := {"checkin": 1, "cabins": 6, "buffet": 2, "toilet": 3, "bar": 2, "theatre": 1, "shop": 1, "pool": 1}
	var party_boat := {"checkin": 1, "cabins": 5, "buffet": 1, "toilet": 2, "bar": 3, "pool": 2}
	var grand := {"checkin": 2, "cabins": 8, "buffet": 2, "toilet": 4, "bar": 1, "theatre": 2, "shop": 2}
	var cases := [
		["Starter ship, Sangria Sands, 3d", {"regions": ["tropics"], "days": 3, "appeal": 40.0, "price_level": 1.0, "reputation": 60.0, "rooms": starter}],
		["Full ship, two tropic ports, 5d", {"regions": ["tropics", "tropics"], "days": 5, "appeal": 41.0, "price_level": 1.0, "reputation": 65.0, "rooms": full}],
		["Party boat to nowhere, cheap, 2d", {"regions": [], "days": 2, "appeal": 10.0, "price_level": 0.8, "reputation": 45.0, "rooms": party_boat}],
		["Grand ship, fjords, dear, 7d", {"regions": ["fjords", "fjords", "fjords"], "days": 7, "appeal": 64.0, "price_level": 1.3, "reputation": 85.0, "rooms": grand}],
		["Grand ship, ruins, 6d", {"regions": ["ruins", "ruins"], "days": 6, "appeal": 53.0, "price_level": 1.0, "reputation": 75.0, "rooms": grand}],
		["Full ship, grand tour, 10d", {"regions": ["tropics", "ruins", "fjords"], "days": 10, "appeal": 70.0, "price_level": 1.2, "reputation": 80.0, "rooms": full}],
		["Starter ship, awful name, cheap", {"regions": ["tropics"], "days": 3, "appeal": 40.0, "price_level": 0.7, "reputation": 20.0, "rooms": starter}],
		["Party boat, fjords, dear, 8d", {"regions": ["fjords", "fjords"], "days": 8, "appeal": 60.0, "price_level": 1.5, "reputation": 90.0, "rooms": party_boat}],
	]
	print("")
	var head := "   %-34s" % "MIX BY CRUISE"
	for id in ids:
		head += " %5s" % str(PT.get_type(id)["short"]).substr(0, 5)
	print(head)
	var bounds_ok := true
	var reasons_ok := true
	var leaders := {}
	for c in cases:
		var label: String = c[0]
		var ctx: Dictionary = c[1]
		print_mix(label, ctx)
		var cw: Dictionary = PT.mix_weights(ctx)
		var top := ""
		for id in ids:
			var s: float = cw[id]
			if s > 0.6 + 0.0001 or s <= 0.0:
				bounds_ok = false
			if top == "" or s > float(cw[top]):
				top = id
		leaders[top] = true
		var rs: Array = PT.mix_reasons(ctx)
		if rs.size() < 2 or rs.size() > 4:
			reasons_ok = false
		for r in rs:
			if typeof(r) != TYPE_STRING or str(r).length() < 8 or str(r).length() > 60:
				reasons_ok = false
				print("      bad reason: %s" % str(r))
	print("")
	check(bounds_ok, "no type above 60%% or at 0%% on any of the %d representative ships" % cases.size())
	check(leaders.size() >= 4, "the biggest group changes with the cruise (%d different leaders in %d cruises)" % [leaders.size(), cases.size()])
	check(reasons_ok, "each representative cruise gives 2-4 reasons of 8-60 characters")

	# Fuzz: silly contexts still give bounded shares and 1-4 reasons.
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261219
	var region_pool := ["tropics", "ruins", "fjords"]
	var room_pool := ["buffet", "toilet", "bar", "theatre", "shop", "pool", "casino"]
	var fuzz_ok := true
	var lowest := 1.0
	var highest := 0.0
	for i in 500:
		var regs: Array = []
		for j in rng.randi_range(0, 5):
			regs.append(region_pool[rng.randi_range(0, 2)])
		var rooms := {}
		for room in room_pool:
			rooms[room] = rng.randi_range(0, 4)
		var fctx := {"regions": regs, "days": rng.randi_range(1, 12), "appeal": rng.randf_range(0.0, 100.0),
			"price_level": rng.randf_range(0.3, 3.0), "reputation": rng.randf_range(0.0, 100.0), "rooms": rooms}
		var fw: Dictionary = PT.mix_weights(fctx)
		var fsum := 0.0
		for id in ids:
			var s: float = fw[id]
			fsum += s
			lowest = minf(lowest, s)
			highest = maxf(highest, s)
		var frs: Array = PT.mix_reasons(fctx)
		if not is_equal_approx(fsum, 1.0) or frs.is_empty() or frs.size() > 4:
			fuzz_ok = false
	check(fuzz_ok and lowest >= 0.03 - 0.0001 and highest <= 0.6 + 0.0001,
		"500 random cruises: shares sum to 1 and stay within 3%%..60%% (seen %.1f%%..%.1f%%); reasons 1-4" % [lowest * 100.0, highest * 100.0])
	var plain: Array = PT.mix_reasons({"regions": ["ruins", "tropics", "fjords"], "days": 4, "appeal": 50.0, "price_level": 1.0, "reputation": 60.0,
		"rooms": {"buffet": 1, "bar": 1, "theatre": 1, "shop": 1, "pool": 1}})
	check(plain.size() >= 1 and plain.size() <= 4, "a thoroughly average cruise still gets a reason (%s)" % str(plain[0]))
	var fj: Array = PT.mix_reasons(with("regions", ["fjords"]))
	check(fj.has("Fjord cruises attract pensioners"), "fjord cruise reasons include 'Fjord cruises attract pensioners'")
	var np: Array = PT.mix_reasons(with_room("pool", 0))
	check(np.has("No pool: families are booking elsewhere"), "no-pool reasons include 'No pool: families are booking elsewhere'")

	# ---------------------------------------------------------------- roll_mix
	var r1 := RandomNumberGenerator.new()
	r1.seed = 1234
	var r2 := RandomNumberGenerator.new()
	r2.seed = 1234
	var r3 := RandomNumberGenerator.new()
	r3.seed = 99
	var a: Array = PT.roll_mix(w, 37, r1)
	var b: Array = PT.roll_mix(w, 37, r2)
	var c3: Array = PT.roll_mix(w, 37, r3)
	check(a == b, "roll_mix is deterministic for a seeded RNG")
	check(a != c3, "a different seed gives a different boarding order")
	var size_ok := true
	var close_ok := true
	for n in [0, 1, 5, 12, 37, 48, 200]:
		var rr := RandomNumberGenerator.new()
		rr.seed = 7 + n
		var got: Array = PT.roll_mix(w, n, rr)
		if got.size() != n:
			size_ok = false
		var cnt: Dictionary = PT.counts(got)
		for id in got:
			if not ids.has(id):
				size_ok = false
		for id in ids:
			if absf(float(cnt.get(id, 0)) - float(w[id]) * n) > 1.0001:
				close_ok = false
	check(size_ok, "roll_mix returns exactly `count` known type ids (0, 1, 5, 12, 37, 48, 200)")
	check(close_ok, "every type's head count is within one passenger of its share")
	check(PT.roll_mix({}, 4, r1) == [def, def, def, def] and PT.roll_mix(w, 6).size() == 6,
		"no weights gives default passengers; a missing RNG is tolerated")

	# ---------------------------------------------------------------- summary
	var s1: String = PT.summary(["party", "pensioner", "family", "pensioner", "party", "pensioner"])
	check(s1 == "Pensioners 3  Party 2  Families 1", "summary sorts biggest first: " + s1)
	check(PT.summary([]) == "Nobody aboard" and PT.summary(a, 3).ends_with("+%d" % (37 - int(PT.counts(a)[_top(a, 0)]) - int(PT.counts(a)[_top(a, 1)]) - int(PT.counts(a)[_top(a, 2)]))),
		"summary handles an empty ship and lumps the tail: " + PT.summary(a, 3))
	check(PT.summary(a).length() <= 90, "full summary fits a HUD line (%d chars): %s" % [PT.summary(a).length(), PT.summary(a)])

	# ---------------------------------------------------------------- paper value
	# One passenger-day on a ship with every venue. $ in, trouble out.
	print("")
	print("   PAPER VALUE per passenger-day (every venue built)")
	print("   %-13s %5s %7s %5s %7s | %6s %6s %5s %5s %7s | %6s" % ["type", "fare", "onboard", "exc", "INCOME", "visits", "queue", "walk", "dirt", "TROUBLE", "$/trbl"])
	var rows := {}
	for id in all_ids:
		var p: Dictionary = paper(id, ["buffet", "shop", "bar", "theatre", "pool"])
		rows[id] = p
		print("   %-13s %5.0f %7.1f %5.1f %7.1f | %6.2f %6.2f %5.2f %5.2f %7.2f | %6.1f" % [id, p["fare"], p["onboard"], p["exc"], p["income"],
			p["visits"], p["queue"], p["corridor"], p["dirt"], p["trouble"], float(p["income"]) / float(p["trouble"])])
	# Nobody is better on every axis: fare, onboard spend, excursion income, queue
	# trouble, corridor time and dirt trouble.
	var dominated := ""
	for x in ids:
		for y in ids:
			if x == y:
				continue
			var px: Dictionary = rows[x]
			var py: Dictionary = rows[y]
			var ge := true
			for k in ["fare", "onboard", "exc"]:
				if float(px[k]) < float(py[k]):
					ge = false
			for k in ["queue", "corridor", "dirt"]:
				if float(px[k]) > float(py[k]):
					ge = false
			if ge:
				dominated += "%s beats %s on every axis; " % [x, y]
	check(dominated == "", "no type is at least as good as another on all six axes " + dominated)
	var lo := INF
	var hi := 0.0
	var inc_lo := INF
	var inc_hi := 0.0
	for id in ids:
		var p2: Dictionary = rows[id]
		var ratio: float = float(p2["income"]) / float(p2["trouble"])
		lo = minf(lo, ratio)
		hi = maxf(hi, ratio)
		inc_lo = minf(inc_lo, float(p2["income"]))
		inc_hi = maxf(inc_hi, float(p2["income"]))
	check(hi / lo <= 2.4, "income per unit of trouble is within 2.4x across types (%.1f .. %.1f)" % [lo, hi])
	check(inc_hi / inc_lo >= 1.4, "but the types really do differ in income (%.0f .. %.0f a day)" % [inc_lo, inc_hi])
	# The top earner must also be among the most troublesome, the calmest among the poorest.
	var by_income: Array = ids.duplicate()
	by_income.sort_custom(func(m, n): return float(rows[m]["income"]) > float(rows[n]["income"]))
	var by_trouble: Array = ids.duplicate()
	by_trouble.sort_custom(func(m, n): return float(rows[m]["trouble"]) > float(rows[n]["trouble"]))
	check(by_trouble.find(by_income[0]) <= 2 and by_income.find(by_trouble[by_trouble.size() - 1]) >= 3,
		"best payer (%s) is in the top half for trouble; calmest (%s) is in the bottom half for income" % [by_income[0], by_trouble[by_trouble.size() - 1]])

	# Fit: happiness a day's venues give each type on three differently built ships.
	var ships := [["everything", ["buffet", "shop", "bar", "theatre", "pool"]], ["no theatre", ["buffet", "shop", "bar", "pool"]], ["theatre only", ["buffet", "shop", "theatre"]], ["bar only", ["buffet", "shop", "bar"]], ["no shop", ["buffet", "bar", "theatre", "pool"]]]
	print("")
	print("   JOY per passenger-day by what the ship has built (income in brackets)")
	var jhead := "   %-13s" % "type"
	for s in ships:
		jhead += " %16s" % str(s[0])
	print(jhead)
	var best_on := {}
	var swing_ok := true
	for id in all_ids:
		var row := "   %-13s" % id
		var jmin := INF
		var jmax := 0.0
		for s in ships:
			var p3: Dictionary = paper(id, s[1])
			row += " %8.1f ($%3.0f)" % [p3["joy"], p3["income"]]
			jmin = minf(jmin, float(p3["joy"]))
			jmax = maxf(jmax, float(p3["joy"]))
		print(row)
		if id != def and jmax / jmin < 1.3:
			swing_ok = false
	for s in ships:
		var top_id := ""
		var top_j := 0.0
		for id in ids:
			var p4: Dictionary = paper(id, s[1])
			if float(p4["joy"]) > top_j:
				top_j = p4["joy"]
				top_id = id
		best_on[top_id] = true
	print("")
	check(swing_ok, "every type's joy swings by at least 30% with what the ship offers")
	check(best_on.size() >= 2, "different ships have different happiest customers (%d)" % best_on.size())

	print("")
	print("PASSENGER TYPES TESTS: " + ("PASS" if fails == 0 else "FAIL"))
	quit()


# The id of the i-th biggest group in a list (same ordering rule as summary()).
func _top(list: Array, i: int) -> String:
	var c: Dictionary = PT.counts(list)
	var keys: Array = []
	for id in PT.ids():
		if c.has(id):
			keys.append(id)
	for a in range(1, keys.size()):
		var j: int = a
		while j > 0 and int(c[keys[j]]) > int(c[keys[j - 1]]):
			var tmp = keys[j]
			keys[j] = keys[j - 1]
			keys[j - 1] = tmp
			j -= 1
	return str(keys[i])
