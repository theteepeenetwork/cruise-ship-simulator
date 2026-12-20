extends SceneTree
# Headless checks for scripts/ports.gd.
# Run:  godot --headless --path . -s tests/test_ports.gd

const Ports = preload("res://scripts/ports.gd")

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	var home: String = Ports.HOME
	var free: Array = Ports.free_ports()
	var all: Array = Ports.ids()

	# ---- table sanity
	check(all.size() >= 10 and all.size() <= 12, "10-12 ports (%d)" % all.size())
	check(not Ports.get_port(home).is_empty(), "home port exists")
	check(Ports.get_port("atlantis").is_empty(), "unknown port gives {}")
	check(free.has(home) and free.size() >= 3 and free.size() <= 4, "home plus 2-3 free starter ports")
	var fields_ok := true
	var values_ok := true
	var exc_ok := true
	var margin_ok := true
	var seen := {}
	var regions := {}
	for id in all:
		var p: Dictionary = Ports.get_port(id)
		for k in ["id", "name", "region", "pos", "fee", "appeal", "unlock", "max_beds", "desc", "excursions"]:
			if not p.has(k):
				fields_ok = false
				print("      %s lacks %s" % [id, k])
		if not fields_ok:
			continue
		if seen.has(id):
			values_ok = false
		seen[id] = true
		regions[p["region"]] = true
		var pos: Vector2 = p["pos"]
		var appeal: int = p["appeal"]
		var fee: float = p["fee"]
		var unlock: float = p["unlock"]
		var max_beds: int = p["max_beds"]
		var pname: String = p["name"]
		var desc: String = p["desc"]
		if pos.x < 0.0 or pos.x > 1.0 or pos.y < 0.0 or pos.y > 1.0 or appeal < 1 or appeal > 10 \
				or fee <= 0.0 or unlock < 0.0 or max_beds < 20 or pname == "" or desc == "" \
				or not Ports.REGION_NAMES.has(p["region"]):
			values_ok = false
			print("      bad values in %s" % id)
		var excs: Array = p["excursions"]
		if excs.size() < 2 or excs.size() > 3:
			exc_ok = false
		for e in excs:
			var ex: Dictionary = e
			for k in ["name", "price", "cost", "capacity", "appeal", "risk", "duration"]:
				if not ex.has(k):
					exc_ok = false
					print("      excursion in %s lacks %s" % [id, k])
			if not exc_ok:
				continue
			var price: float = ex["price"]
			var cost: float = ex["cost"]
			var cap: int = ex["capacity"]
			var ea: int = ex["appeal"]
			var risk: float = ex["risk"]
			var dur: float = ex["duration"]
			if price <= cost:
				margin_ok = false
				print("      %s loses money" % ex["name"])
			if cost <= 0.0 or cap < 1 or ea < 1 or ea > 10 or risk < 0.0 or risk > 1.0 or dur < 0.3 or dur > 0.8:
				exc_ok = false
				print("      bad excursion values: %s" % ex["name"])
	check(fields_ok, "every port has all fields")
	check(values_ok, "port values are sane and ids unique")
	check(regions.size() == 3, "three regions")
	check(exc_ok, "every port has 2-3 well-formed excursions")
	check(margin_ok, "every excursion price exceeds its cost")
	check(float(Ports.get_port(home)["unlock"]) == 0.0, "home is free")

	# ---- distance and sea days
	var sym := true
	var days_ok := true
	for a in all:
		for b in all:
			if absf(Ports.distance(a, b) - Ports.distance(b, a)) > 0.00001:
				sym = false
			var n: int = Ports.sea_days_between(a, b)
			if n != Ports.sea_days_between(b, a) or n < 1 or n > 3:
				days_ok = false
			var same: bool = Ports.get_port(a)["region"] == Ports.get_port(b)["region"]
			if same and n != 1:
				days_ok = false
			if not same and n < 2:
				days_ok = false
	check(sym, "distance is symmetric")
	check(Ports.distance(home, home) == 0.0, "distance to self is 0")
	check(days_ok, "sea days: 1 in region, 2-3 across, symmetric")
	check(Ports.sea_days_between(home, "columnopolis") == 3, "a far crossing takes 3 days")
	check(Ports.sea_days_between("sangria_sands", "crumblios") == 2, "a near crossing takes 2 days")

	# ---- plan_days
	var empty: Array = Ports.plan_days([])
	check(empty.size() == 2 and empty[0]["type"] == "sea" and empty[1]["type"] == "sea", "empty = 2 sea days to nowhere")
	var one: Array = Ports.plan_days(["flipflop_cay"])
	check(one.size() == 3 and one[0]["type"] == "sea" and one[1]["type"] == "port"
		and one[1]["port"] == "flipflop_cay" and one[2]["type"] == "sea", "one stop = sea, port, sea")
	var multi_stops := ["sangria_sands", "crumblios", "toga_major", "nippy_haven"]
	var multi: Array = Ports.plan_days(multi_stops)
	var port_days: Array = []
	for d in multi:
		var day: Dictionary = d
		if day["type"] == "port":
			port_days.append(day["port"])
	check(multi[0]["type"] == "sea", "multi-region route starts with a sea day")
	check(port_days == multi_stops, "multi-region route has each stop once, in order")
	var back: int = Ports.sea_days_between("nippy_haven", home)
	var tail_ok := true
	for i in back:
		if multi[multi.size() - 1 - i]["type"] != "sea":
			tail_ok = false
	check(tail_ok and multi[multi.size() - 1 - back]["type"] == "port", "route ends with the sea days home")
	# 1 + P + 2 + P + 1 + P + (ruins->fjords) + P + (fjords->home)
	var expect: int = 1 + 2 + 1 + Ports.sea_days_between("toga_major", "nippy_haven") + back + 4
	check(multi.size() == expect, "multi-region day count adds up (%d)" % multi.size())
	check(Ports.plan_days(multi_stops) == multi, "plan_days is deterministic")

	# ---- fees
	check(Ports.itinerary_fees([]) == 0.0, "no stops, no fees")
	check(Ports.itinerary_fees(["flipflop_cay", "sangria_sands"]) == 600.0, "fees add up")

	# ---- validate
	check(Ports.validate([], free, 40) == "", "empty itinerary is allowed")
	check(Ports.validate(["flipflop_cay", "sangria_sands"], free, 40) == "", "starter loop is valid")
	check(Ports.validate(["crumblios"], free, 40) != "", "locked port rejected")
	check(Ports.validate(["crumblios"], all, 40) == "", "same port fine once unlocked")
	check(Ports.validate(["lilo_lagoon"], all, 200) != "", "big ship rejected by small port")
	check(Ports.validate(["lilo_lagoon"], all, 40) == "", "small ship fits small port")
	check(Ports.validate(["narnia"], all, 40) != "", "unknown port rejected")
	check(Ports.validate([home], all, 40) != "", "home as a stop rejected")
	var long_stops := ["flipflop_cay", "sangria_sands", "flipflop_cay", "sangria_sands", "flipflop_cay", "sangria_sands"]
	check(Ports.plan_days(long_stops).size() > Ports.MAX_DAYS and Ports.validate(long_stops, free, 40) != "", "over 10 days rejected")
	var ten := ["flipflop_cay", "sangria_sands", "flipflop_cay", "sangria_sands"]
	check(Ports.plan_days(ten).size() <= Ports.MAX_DAYS and Ports.validate(ten, free, 40) == "", "a cruise within 10 days is fine")

	# ---- appeal
	var varied: float = Ports.itinerary_appeal(["flipflop_cay", "sangria_sands"])
	var repeated: float = Ports.itinerary_appeal(["flipflop_cay", "flipflop_cay"])
	check(varied > repeated, "varied beats repeated (%.1f > %.1f)" % [varied, repeated])
	check(Ports.itinerary_appeal(["flipflop_cay"]) > Ports.itinerary_appeal([]), "any port beats nowhere")
	check(Ports.itinerary_appeal(["sangria_sands", "crumblios"]) > Ports.itinerary_appeal(["sangria_sands", "flipflop_cay"]),
		"a second region beats staying local")
	check(Ports.itinerary_appeal(["lilo_lagoon"]) > Ports.itinerary_appeal(["flipflop_cay"]), "nicer port scores higher")

	# ---- ticket multiplier bounds, over every 0, 1 and 2 stop itinerary
	var lo := 99.0
	var hi := 0.0
	var bounds_ok := true
	var routes: Array = [[]]
	for a in all:
		if a == home:
			continue
		routes.append([a])
		for b in all:
			if b != home:
				routes.append([a, b])
				routes.append([a, b, a])
	routes.append(["sangria_sands", "toga_major", "columnopolis", "knitwear_sound"])
	for r in routes:
		var m: float = Ports.suggested_ticket_multiplier(r)
		var ap: float = Ports.itinerary_appeal(r)
		lo = minf(lo, m)
		hi = maxf(hi, m)
		if m < 0.8 or m > 1.6 or ap < 0.0 or ap > 100.0:
			bounds_ok = false
	check(bounds_ok, "multiplier within 0.8..1.6 and appeal within 0..100 (saw %.2f..%.2f)" % [lo, hi])
	check(is_equal_approx(Ports.suggested_ticket_multiplier([]), 0.8), "cruise to nowhere is 0.8")
	check(Ports.suggested_ticket_multiplier(["sangria_sands", "toga_major", "columnopolis", "knitwear_sound"]) > 1.4,
		"a grand tour charges well over 1.4")
	check(Ports.suggested_ticket_multiplier(["flipflop_cay", "sangria_sands"]) > Ports.suggested_ticket_multiplier(["flipflop_cay"]),
		"longer cruise can charge more")

	print("PORTS TESTS: " + ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit()
