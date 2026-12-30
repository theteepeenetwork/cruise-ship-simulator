extends SceneTree
# Headless test for the parts of scripts/luxury.gd that need no ship (the Spa and the Captain's Table), and for the
# two sums that came with them: "The ship wants" in scripts/forecast.gd and excursion seats that follow the headcount
# in scripts/excursions.gd. What the rooms do on a real deck is in the game's own self-test ("LUXURY TEST", --savetest).
# Run:  godot --headless --path . -s tests/test_luxury.gd

const Luxury = preload("res://scripts/luxury.gd")
const Forecast = preload("res://scripts/forecast.gd")
const Excursions = preload("res://scripts/excursions.gd")
const Engineering = preload("res://scripts/engineering.gd")
const Passenger = preload("res://scripts/passenger.gd")
const PaxTypes = preload("res://scripts/passenger_types.gd")
const Ports = preload("res://scripts/ports.gd")
const RoomArt = preload("res://scripts/room_art.gd")
const Career = preload("res://scripts/career.gd")
const Suites = preload("res://scripts/suites.gd")

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func guest(type: String, mood: float):
	var p = Passenger.new()
	p.type = type
	p.T = PaxTypes.get_type(type)
	p.happy = mood
	return p


func _init() -> void:
	# ---------------------------------------------------------------- the two rooms
	var spa: Dictionary = Luxury.DEF_SPA
	var table: Dictionary = Luxury.DEF_TABLE
	check(spa["size"] == Vector2i(4, 3) and int(spa["cost"]) == 9000 and table["size"] == Vector2i(5, 3) and int(table["cost"]) == 12000, "a Spa is 4x3 for $9,000 and a Captain's Table 5x3 for $12,000")
	var shape_ok := true
	for d in [spa, table]:
		for k in ["name", "size", "cost", "cap", "time", "need", "gain", "price", "upkeep", "color"]:
			shape_ok = shape_ok and d.has(k)
	check(shape_ok and str(spa["need"]) == "spa" and str(table["need"]) == "dine", "both have everything a room needs, and a need of their own that nobody is born with")
	check(not Passenger.new().needs.has("spa") and not Passenger.new().needs.has("dine"), "which is a desire and not a need: no passenger carries it about")
	check(Luxury.TYPES == ["spa", "table"] and int(Luxury.RANK["spa"]) == 3 and int(Luxury.RANK["table"]) == 4, "the Spa is for rank 3 and the Captain's Table for rank 4")
	var c = Career.new()
	check(c.rank_name_at(3) == "Captain of Some Repute" and c.rank_name_at(4) == "Commodore of Cocktails" and c.rank_at(3) == 16 and c.rank_at(4) == 28, "that is a Captain of Some Repute (16 anchors) and a Commodore of Cocktails (28)")
	check(Engineering.WEAR.has("spa") and Engineering.WEAR.has("table") and float(Engineering.WEAR["spa"]) > 0.0 and float(Engineering.WEAR["table"]) > 0.0, "both wear out")
	check((RoomArt.SEATS["spa"] as Array).size() == int(spa["cap"]) and (RoomArt.SEATS["table"] as Array).size() == int(table["cap"]), "a place drawn for everybody each holds: %d couches and %d chairs" % [int(spa["cap"]), int(table["cap"])])
	var inside := true
	for t in ["spa", "table"]:
		var sz: Vector2 = Vector2(Luxury.DEF_SPA["size"] if t == "spa" else Luxury.DEF_TABLE["size"]) * 30.0
		for s in RoomArt.SEATS[t]:
			inside = inside and Rect2(Vector2(6, 16), sz - Vector2(12, 22)).has_point(s)
		inside = inside and Rect2(Vector2.ZERO, sz).has_point(RoomArt.POST[t]) and RoomArt.POSE.has(t)
	check(inside, "and every place, and the steward's post, is inside the room")
	check(Luxury.tip("spa").length() < 130 and Luxury.tip("table").length() < 130 and Luxury.card_text("spa").contains("once a day") and Luxury.card_text("table").contains("Suite guests"), "the words for the card and the tip are there, and short")
	check(Luxury.CALM > Luxury.TREAT and Luxury.DINE_SUITE > 0.0 and Luxury.EVENING < 0.55 and Luxury.CALL_AT < Luxury.EVENING and Luxury.LAST_ORDERS > 0.55 and Luxury.LAST_ORDERS < 1.0,
		"a cross passenger gets more out of the Spa than a content one; dinner is called before the gong and is over after it")

	check(Luxury.sittings_for(100) == 1 and Luxury.sittings_for(101) == 2 and Luxury.sittings_for(200) == 2 and Luxury.sittings_for(0) == 1, "one sitting for a hundred aboard, two for a hundred and one")
	check(Luxury.EVENING + Luxury.SECOND_GAP < Luxury.LAST_ORDERS and Luxury.SECOND_ORDERS > Luxury.LAST_ORDERS and Luxury.SECOND_ORDERS < 1.0 and Luxury.tip("table").contains("over 100 aboard"),
		"the second cards go out before last orders and are good a little longer, and the words say when there are two")

	# ---------------------------------------------------------------- who is asked to dinner
	var list: Array = [guest("regular", 40.0), guest("roller", 90.0), guest(Suites.GUEST, 95.0), guest("regular", 20.0), guest("party", 60.0), guest(Suites.GUEST, 50.0), guest("roller", 30.0)]
	list.sort_custom(Luxury.before)
	var order: Array = list.map(func(p): return "%s %d" % [p.type, int(p.happy)])
	check(order == ["%s 50" % Suites.GUEST, "%s 95" % Suites.GUEST, "roller 30", "roller 90", "party 60", "regular 20", "regular 40"], "Suite guests first, then the deepest purse, and the crossest first among equals (%s)" % str(order))
	check(float(PaxTypes.get_type("pincher")["spend"]) < Luxury.MIN_SPEND and float(PaxTypes.get_type("pensioner")["spend"]) >= Luxury.MIN_SPEND, "Penny-Pinchers are not asked; Pensioners are")
	check(float(PaxTypes.get_type("roller")["spend"]) >= Luxury.WELL_OFF and float(PaxTypes.get_type(Suites.GUEST)["spend"]) >= Luxury.WELL_OFF and float(PaxTypes.get_type("party")["spend"]) < Luxury.WELL_OFF,
		"High Rollers and Suite guests go to the Spa for pleasure; nobody else does")

	# ---------------------------------------------------------------- "The ship wants"
	check(Forecast.wants_for(40, true) == {"buffet": 2, "toilet": 3, "fun": 40, "desk": 1, "shop": 1}, "40 aboard want 2 Buffets, 3 Toilets, things to do for 40, a Tour Desk and a shop")
	check(Forecast.wants_for(72, true) == {"buffet": 3, "toilet": 5, "fun": 72, "desk": 1, "shop": 1}, "72 want 3, 5, 72, 1 and 1")
	check(Forecast.wants_for(200, true) == {"buffet": 8, "toilet": 14, "fun": 200, "desk": 3, "shop": 3}, "200 want 8, 14, 200, 3 and 3")
	check(int(Forecast.wants_for(200, false)["desk"]) == 0 and Forecast.wants_for(0, true) == {"buffet": 0, "toilet": 0, "fun": 0, "desk": 0, "shop": 0}, "no port, no Tour Desk; nobody aboard, nothing wanted")
	var grows := true
	for n in range(1, 400):
		var a: Dictionary = Forecast.wants_for(n, true)
		var b: Dictionary = Forecast.wants_for(n + 1, true)
		for k in a:
			grows = grows and int(b[k]) >= int(a[k]) and int(a[k]) >= 1
	check(grows, "one more passenger never wants less, and one passenger wants one of each")

	# ---------------------------------------------------------------- excursion seats
	check(Excursions.seats_for(12, 0) == 12 and Excursions.seats_for(12, 20) == 12 and Excursions.seats_for(12, 40) == 12, "a ship of forty or fewer is offered the seats in the brochure")
	check(Excursions.seats_for(12, 41) == 13 and Excursions.seats_for(12, 60) == 18 and Excursions.seats_for(12, 80) == 24 and Excursions.seats_for(12, 200) == 60, "past forty the coaches grow with her: 13 for 41, 18 for 60, 24 for 80, 60 for 200")
	var ex = Excursions.new()
	var same := true
	var five := true
	var tender_ok := true
	var trips := 0
	for id in Ports.ids():
		var listed: Array = Ports.get_port(str(id)).get("excursions", [])
		ex.fit({}, 40)
		var at40: Array = ex.all_for(str(id))
		ex.fit({}, 200)
		var at200: Array = ex.all_for(str(id))
		ex.fit({str(id): true}, 200)
		var by_boat: Array = ex.all_for(str(id))
		for i in listed.size():
			trips += 1
			same = same and int(at40[i]["capacity"]) == int(listed[i]["capacity"])
			five = five and int(at200[i]["capacity"]) == 5 * int(listed[i]["capacity"])
			tender_ok = tender_ok and int(by_boat[i]["capacity"]) == maxi(1, int(floor(5 * int(listed[i]["capacity"]) * Ports.TENDER_SEATS)))
	check(trips > 20 and same, "every one of the %d trips has exactly the brochure's seats on a 40-bed ship" % trips)
	check(five and tender_ok, "five times as many on a ship of 200, and three quarters of that by tender")
	var fresh = Excursions.new()
	check(fresh.carried == 0 and fresh.tender.is_empty(), "a brochure nobody has fitted to a ship is the old brochure")
	var port: String = str(Ports.ids()[0])
	for id in Ports.ids():
		if (Ports.get_port(str(id)).get("excursions", []) as Array).size() >= 2:
			port = str(id)
			break
	ex.auto_plan([port])
	ex.fit({}, 40)
	var small: Dictionary = ex.forecast(port, 150, true)
	ex.fit({}, 200)
	var big: Dictionary = ex.forecast(port, 150, true)
	check(int(big["sales"]) > int(small["sales"]) and float(big["margin"]) > float(small["margin"]), "150 keen passengers buy more tickets from a ship of 200 than the same crowd could from a ship of 40 (%d against %d)" % [int(big["sales"]), int(small["sales"])])
	var state: Dictionary = ex.save_state()
	check(not state.has("carried") and not state.has("tender"), "neither the headcount nor the tenders go in the save: the game works them out again")

	print("")
	print("LUXURY: %s" % ("PASS" if failed == 0 else "FAIL"))
	quit(0 if failed == 0 else 1)
