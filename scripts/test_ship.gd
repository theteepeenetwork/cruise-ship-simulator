extends RefCounted
# Cruise Shipulator - the test ships and the test captain.
#
# --autotest, --perf, the screenshots and the voyage playtest all start from a ship built here
# from the command line: how many Cabin Blocks, Suites and crew, which extras, an upper deck,
# worn rooms, too few lifeboats, or (--bigship) the biggest ship the yard allows. Between cruises the test captain can also act on what the last
# one taught (--latebay, --hireat=N). The game (game.gd) owns everything that is built; this
# only decides what, like scripts/selftests.gd it drives the real game through `g`.

const Engineering = preload("res://scripts/engineering.gd")
const Ports = preload("res://scripts/ports.gd")
const Prices = preload("res://scripts/prices.gd")
const SelfTests = preload("res://scripts/selftests.gd")
const Sickbay = preload("res://scripts/sickbay.gd")
const Suites = preload("res://scripts/suites.gd")

var g


func setup(game) -> void:
	g = game


func build() -> void:
	# Test ships. Default: a comfortable 40-bed ship. --blocks=N changes the
	# cabin blocks per side (11 = an overcrowded 88 beds). --starter builds
	# what a new player can afford and pays for it properly.
	var args := OS.get_cmdline_user_args()
	var starter: bool = args.has("--starter")
	var big: bool = args.has("--bigship") and not starter      # 200 beds on two decks: big_plan() below
	var blocks := 5
	var stewards := 3 if starter else (26 if big else 6)
	var cleaners := 1 if starter else (9 if big else 2)
	var engineers := 3 if big else 0
	var officers := 2 if big else 0
	if big:
		g.stops = ["toga_major"]      # the default port takes 120 and she carries 200: this one takes her alongside
		g.unlocked.append("toga_major")
		g.refit.set_level("hold", g.refit.max_level("hold"))      # nobody feeds 200 from the hold she was launched with
	var extras: PackedStringArray = PackedStringArray()      # --extras=desk,casino,boutique
	var nodesk: bool = args.has("--nodesk")
	for a in args:
		if a.begins_with("--stewards="):
			stewards = int(a.get_slice("=", 1))
		elif a.begins_with("--cleaners="):
			cleaners = int(a.get_slice("=", 1))
		elif a.begins_with("--engineers="):
			engineers = int(a.get_slice("=", 1))
		elif a.begins_with("--officers="):
			officers = int(a.get_slice("=", 1))
		elif a.begins_with("--blocks="):
			blocks = int(a.get_slice("=", 1))
		elif a == "--refit=max":
			g.refit.max_all()
		elif a.begins_with("--tenders="):      # 0, 1 or 2: anchor off ports the ship is too big for (scripts/ports.gd)
			g.refit.set_level("tenders", clampi(int(a.get_slice("=", 1)), 0, g.refit.max_level("tenders")))
		elif a == "--unlock=all":
			for p in Ports.PORTS:
				if not g.unlocked.has(str(p["id"])):
					g.unlocked.append(str(p["id"]))
		elif a.begins_with("--stabilisers="):      # for the weather: 0, 1 or 2
			g.refit.set_level("stabilisers", clampi(int(a.get_slice("=", 1)), 0, g.refit.max_level("stabilisers")))
		elif a.begins_with("--price="):
			for cat in Prices.CATS:
				if cat != "fare":
					g.prices.set_level(cat, int(a.get_slice("=", 1)))
		elif a.begins_with("--fare="):
			g.prices.set_level("fare", int(a.get_slice("=", 1)))
		elif a.begins_with("--extras="):
			extras = a.get_slice("=", 1).split(",")
		elif a == "--noshows":
			g.no_shows = true
		elif a == "--plainpax":
			g.plain_pax = true
		elif a == "--nogong":
			g.gong_on = false
		elif a == "--noevents":
			g.no_events = true
		elif a == "--stops=none":
			g.stops = []
		elif a.begins_with("--stops="):
			g.stops = []
			for s in a.get_slice("=", 1).split(","):
				if Ports.get_port(s).is_empty():
					print("Unknown port in --stops: ", s)
					continue
				g.stops.append(s)
				if not g.unlocked.has(s):
					g.unlocked.append(s)
	var plan: Array = []
	if starter:
		plan = [
			["checkin", Vector2i(3, 7), 1], ["buffet", Vector2i(10, 8), 0], ["toilet", Vector2i(17, 5), 0],
			["bar", Vector2i(22, 8), 1], ["mess", Vector2i(22, 3), 0],
		]
		var sc := 4
		for a in args:
			if a.begins_with("--cabins="):
				sc = int(a.get_slice("=", 1))
		for i in sc:
			plan.append(["cabins", Vector2i(2 + i * 3, 0), 0])
	elif big:
		plan = big_plan()
	else:
		plan = [
			["checkin", Vector2i(3, 7), 1], ["checkin", Vector2i(3, 11), 1],
			["buffet", Vector2i(10, 8), 0], ["toilet", Vector2i(17, 5), 0], ["toilet", Vector2i(17, 13), 2],
			["bar", Vector2i(22, 8), 1], ["theatre", Vector2i(27, 3), 0],
			["shop", Vector2i(22, 13), 2], ["pool", Vector2i(27, 12), 2],
		]
		if not args.has("--nomess"):
			plan.append(["mess", Vector2i(22, 3), 0])
		for i in blocks:
			plan.append(["cabins", Vector2i(2 + i * 3, 0), 0])
			plan.append(["cabins", Vector2i(2 + i * 3, 18), 2])
	for a in args:
		if a.begins_with("--suites="):      # Suites carry on where the cabins leave off, top row then bottom: --blocks=6 is the same floor as --suites=2
			var first: int = blocks
			for item in plan:
				if item[0] == "cabins" and item[1].y == 0:
					first = maxi(first, (item[1].x - 2) / 3 + 1)
			for i in clampi(int(a.get_slice("=", 1)), 0, 12):
				plan.append(["suite", Vector2i(2 + (first + i / 2) * 3, 0 if i % 2 == 0 else 18), 0 if i % 2 == 0 else 2])
	# Test ships get the full hull and enough lifeboats, so layouts and old balance runs still hold.
	g.refit.set_level("hull", g.refit.max_level("hull"))
	while beds_planned(plan) > int(g.refit.value("pax_limit")) and not g.refit.is_maxed("lifeboats"):
		g.refit.set_level("lifeboats", g.refit.level("lifeboats") + 1)
	if args.has("--fewboats"):
		g.refit.set_level("lifeboats", 0)     # the ship a new player has: beds outrun the seats
	g.apply_refit()
	if (not starter and not nodesk and not big) or extras.has("desk"):
		plan.append(["desk", Vector2i(13, 4), 0])
	if extras.has("casino"):
		plan.append(["casino", Vector2i(6, 13), 2])
	if extras.has("boutique"):
		plan.append(["boutique", Vector2i(32, 8), 1])
	if args.has("--sickbay"):      # a Sick Bay by the cabins, and one more steward to be the nurse
		plan.append(["sickbay", Vector2i(6, 4), 0])
		stewards += 1
	var roomy: bool = args.has("--roomy")      # a ship provisioned for its headcount: a second Buffet and two more Toilets, and another of each upstairs
	if roomy and not starter and not big:
		plan.append(["buffet", Vector2i(9, 4), 0])
		plan.append(["toilet", Vector2i(20, 5), 0])
		plan.append(["toilet", Vector2i(25, 13), 2])
		stewards += 1
	if big:
		g.upper_deck = true
		for i in BIG_STAIRS.size():      # three flights of stairs, then two lifts
			g.stairs[BIG_STAIRS[i]] = BIG_STAIRS[i] + Vector2i(0, g.DECK_OFF)
			g.stairs[BIG_STAIRS[i] + Vector2i(0, g.DECK_OFF)] = BIG_STAIRS[i]
			if i >= 3:
				g.lifts[BIG_STAIRS[i]] = g.new_lift()
		g.rebuild_nav()
	elif args.has("--upper"):
		g.upper_deck = true
		g.rebuild_nav()
		var nstairs := 2
		for a in args:
			if a.begins_with("--stairs="):
				nstairs = int(a.get_slice("=", 1))
		var spots := [Vector2i(8, 6), Vector2i(20, 12), Vector2i(14, 12), Vector2i(26, 6)]
		var nlifts := 0
		for a in args:
			if a.begins_with("--lifts="):
				nlifts = int(a.get_slice("=", 1))
		for i in mini(nstairs + nlifts, spots.size()):
			g.stairs[spots[i]] = spots[i] + Vector2i(0, g.DECK_OFF)
			g.stairs[spots[i] + Vector2i(0, g.DECK_OFF)] = spots[i]
			if i >= nstairs:
				g.lifts[spots[i]] = g.new_lift()
		# The bottom row of cabins moves upstairs, with a bar and toilets for company.
		for item in plan:
			if item[0] == "cabins" and item[1].y == 18:
				item[1] = Vector2i(item[1].x, g.DECK_OFF)
				item[2] = 0
		plan.append(["bar", Vector2i(10, g.DECK_OFF + 12), 2])
		plan.append(["toilet", Vector2i(16, g.DECK_OFF + 12), 2])
		if roomy:
			plan.append(["buffet", Vector2i(28, g.DECK_OFF + 8), 0])
			plan.append(["toilet", Vector2i(23, g.DECK_OFF + 12), 2])
			stewards += 1
		if args.has("--upperextra"):
			# A second helping of cabins upstairs, to see what the stairs can take.
			for i in blocks:
				plan.append(["cabins", Vector2i(2 + i * 3, g.DECK_OFF + 18), 2])
			while beds_planned(plan) > int(g.refit.value("pax_limit")) and not g.refit.is_maxed("lifeboats"):
				g.refit.set_level("lifeboats", g.refit.level("lifeboats") + 1)
		g.rebuild_nav()
	for a in args:      # --pool=none: no Pool aboard. --pool=upper: it goes upstairs (with --upper). --pool=broken: it starts OUT OF ORDER
		if a.begins_with("--pool="):
			for item in plan.duplicate():
				if item[0] == "pool" and a == "--pool=none":
					plan.erase(item)
				elif item[0] == "pool" and a == "--pool=upper" and g.upper_deck:
					item[1] = Vector2i(item[1].x, g.DECK_OFF + item[1].y)
	for item in plan:
		if g.place_room(item[0], item[1], item[2], not starter) == null:
			print("DEMO: could not place ", item)
	if not starter:
		# A corridor spine down the middle, and walls fencing in the check-in queues.
		g.money += 5000.0
		g.tool = "carpet"
		for x in range(2, 34):
			g.paint(Vector2i(x, 9))
			g.paint(Vector2i(x, 10))
			if big:      # and the same again upstairs
				g.paint(Vector2i(x, g.DECK_OFF + 9))
				g.paint(Vector2i(x, g.DECK_OFF + 10))
		g.tool = "wall"
		for x in range(1, 3):
			g.paint(Vector2i(x, 6))
			g.paint(Vector2i(x, 13))
		g.tool = ""
	for i in stewards:
		g.hire("steward")
	for i in cleaners:
		g.hire("cleaner")
	for i in engineers:
		g.hire("engineer")
	for i in officers:
		g.hire("officer")
	for a in args:
		if a.begins_with("--worn="):      # every room that wears starts this worn: --worn=95 for breakdowns on day one
			for r in g.rooms:
				if Engineering.wears(r.type):
					r.wear = clampf(float(a.get_slice("=", 1)), 0.0, Engineering.BROKEN - 1.0)
	if args.has("--pool=broken"):
		for r in g.rooms:
			if r.type == "pool":
				r.wear = Engineering.BROKEN
	if g.autotest:
		print("SHIP: %d beds, %d stewards, %d cleaners, money $%d" % [g.total_beds(), stewards, cleaners, int(g.money)])
		if g.count_rooms("suite") > 0:
			print("SHIP: %d Suites, %d of the beds" % [g.count_rooms("suite"), g.suite_beds()])
		if g.wear_on or engineers > 0:
			print("SHIP: wear %s, %d engineers" % ["on" if g.wear_on else "off", engineers])
		if g.sick_on or g.count_rooms("sickbay") > 0:
			print("SHIP: lurgy %s, %d Sick Bay" % ["on" if g.sick_on else "off", g.count_rooms("sickbay")])
		if g.rowdy_on or officers > 0:
			print("SHIP: rowdiness %s, %d %s" % ["on" if g.rowdy_on else "off", officers, "Master-at-Arms" if officers == 1 else "Masters-at-Arms"])
		if not starter and not big:      # the input test clicks on the default ship's empty deck: on this one there is a Buffet there
			var tests = SelfTests.new()
			tests.setup(g)
			tests.input_self_test()



func captain() -> void:
	# Between cruises the --autotest captain can learn from the last one.
	# --latebay: builds a Sick Bay (and hires its nurse) after the first cruise with an outbreak.
	# --hireat=N: before cruise N, takes on an engineer, a Master-at-Arms and one more cleaner.
	var args := OS.get_cmdline_user_args()
	if args.has("--latebay") and g.count_rooms("sickbay") == 0 and g.v_ill >= Sickbay.OUTBREAK:
		if g.place_room("sickbay", Vector2i(6, 4), 0) != null:
			g.hire("steward")
			print("   LATE BAY: a Sick Bay and a nurse, before cruise %d" % (g.voyage + 1))
	for a in args:
		if a.begins_with("--hireat=") and int(a.get_slice("=", 1)) == g.voyage + 1:
			for role in ["engineer", "officer", "cleaner"]:
				g.hire(role)
			print("   LATE CREW: an engineer, a Master-at-Arms and a cleaner, before cruise %d" % (g.voyage + 1))


const BIG_STAIRS := [Vector2i(8, 6), Vector2i(20, 12), Vector2i(26, 6), Vector2i(14, 12), Vector2i(32, 12)]


func big_plan() -> Array:
	# --bigship: the ship a player ends up with. 200 beds in 50 Cabin Blocks over two decks of the full hull, with
	# 6 Buffets, 14 Toilets, 2 Theatres, 2 Pools, 4 Bars, a Casino and 2 Shops, 3 flights of stairs and 2 lifts, and
	# Lifeboats bought up to match. Both decks keep the corridor down the middle; the cabins line the rails, with
	# six more blocks inboard upstairs. Use with --autotest or --perf.
	var up: int = g.DECK_OFF
	var plan: Array = [
		["checkin", Vector2i(3, 7), 1], ["checkin", Vector2i(3, 11), 1],
		["buffet", Vector2i(10, 6), 0], ["buffet", Vector2i(4, 3), 0], ["buffet", Vector2i(12, 14), 2],
		["toilet", Vector2i(15, 7), 0], ["toilet", Vector2i(18, 7), 0], ["toilet", Vector2i(24, 7), 0],
		["toilet", Vector2i(10, 11), 2], ["toilet", Vector2i(12, 11), 2], ["toilet", Vector2i(16, 11), 2], ["toilet", Vector2i(18, 11), 2],
		["bar", Vector2i(21, 7), 0], ["bar", Vector2i(22, 14), 2], ["theatre", Vector2i(28, 5), 0],
		["shop", Vector2i(22, 11), 2], ["pool", Vector2i(27, 11), 2], ["casino", Vector2i(5, 14), 2],
		["mess", Vector2i(22, 3), 0], ["desk", Vector2i(15, 4), 0],
		["buffet", Vector2i(10, up + 6), 0], ["buffet", Vector2i(4, up + 3), 0], ["buffet", Vector2i(5, up + 14), 2],
		["toilet", Vector2i(15, up + 7), 0], ["toilet", Vector2i(18, up + 7), 0], ["toilet", Vector2i(24, up + 7), 0],
		["toilet", Vector2i(10, up + 11), 2], ["toilet", Vector2i(12, up + 11), 2], ["toilet", Vector2i(16, up + 11), 2], ["toilet", Vector2i(18, up + 11), 2],
		["bar", Vector2i(21, up + 7), 0], ["bar", Vector2i(22, up + 11), 2], ["theatre", Vector2i(28, up + 5), 0],
		["shop", Vector2i(22, up + 14), 2], ["pool", Vector2i(27, up + 11), 2], ["mess", Vector2i(22, up + 3), 0],
	]
	for i in 11:      # along both rails of both decks
		for deck in [0, up]:
			plan.append(["cabins", Vector2i(2 + i * 3, deck), 0])
			plan.append(["cabins", Vector2i(2 + i * 3, deck + 18), 2])
	for i in 3:      # and six blocks inboard, upstairs
		plan.append(["cabins", Vector2i(10 + i * 3, up + 3), 0])
		plan.append(["cabins", Vector2i(12 + i * 3, up + 15), 2])
	return plan


func beds_planned(plan: Array) -> int:
	var n := 0
	for item in plan:
		if item[0] == "cabins":
			n += int(g.DEFS["cabins"]["cap"])
		elif item[0] == "suite":
			n += Suites.BEDS
	return n
