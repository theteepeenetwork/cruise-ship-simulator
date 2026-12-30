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
const CareerCaptain = preload("res://scripts/career_captain.gd")
const Sickbay = preload("res://scripts/sickbay.gd")
const Suites = preload("res://scripts/suites.gd")
const SeasonCaptain = preload("res://scripts/season_captain.gd")

var g
static var season_man = null      # --season=<card> --prepare (scripts/season_captain.gd)
static var career_man = null      # --career: the captain who buys what the Purser advises (scripts/career_captain.gd), kept from one cruise to the next


func setup(game) -> void:
	g = game


func build() -> void:
	# Test ships. Default: a comfortable 40-bed ship. --blocks=N changes the
	# cabin blocks per side (11 = an overcrowded 88 beds). --starter builds
	# what a new player can afford and pays for it properly.
	var args := OS.get_cmdline_user_args()
	var career: bool = args.has("--career")      # the starter ship as a new player has her: the short hull, the launch lifeboats, and a captain who takes advice
	var starter: bool = args.has("--starter") or career
	var careless: bool = (args.has("--bigship=careless") or args.has("--playtest=lategame")) and not starter      # the same 200 beds with too little of everything else
	var big: bool = (args.has("--bigship") or careless) and not starter      # 200 beds on two decks: big_plan() below
	var blocks := 5
	var stewards := 3 if starter else ((26 if careless else 37) if big else 6)
	var cleaners := 1 if starter else ((9 if careless else 11) if big else 2)
	var engineers := (3 if careless else 6) if big else 0
	var officers := (2 if careless else 3) if big else 0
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
		elif a.begins_with("--gangways="):      # one to four (scripts/gangways.gd); --boarding times them
			g.refit.set_level("gangway", clampi(int(a.get_slice("=", 1)) - 1, 0, g.refit.max_level("gangway")))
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
		elif a.begins_with("--rep="):      # the ship's name before the first cruise: --rep=85 fills every bed
			g.reputation = clampf(float(a.get_slice("=", 1)), 0.0, 100.0)
			g.demand = clampf(0.2 + g.reputation / 100.0, 0.2, 1.0)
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
			["bar", Vector2i(22, 8), 1], (["mess", Vector2i(16, 13), 2] if career else ["mess", Vector2i(22, 3), 0]),      # the short hull has no deck where the mess was
		]
		var sc := 4
		for a in args:
			if a.begins_with("--cabins="):
				sc = int(a.get_slice("=", 1))
		for i in sc:
			plan.append(["cabins", Vector2i(2 + i * 3, 0), 0])
	elif big:
		plan = big_plan(careless)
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
			if big:      # the big ship has no rail left: her inboard Cabin Blocks upstairs become Suites, up to six of them
				var turned := 0
				for item in plan:
					if item[0] == "cabins" and (item[1].y == g.DECK_OFF + 3 or item[1].y == g.DECK_OFF + 15) and turned < clampi(int(a.get_slice("=", 1)), 0, 6):
						item[0] = "suite"
						turned += 1
				continue
			var first: int = blocks
			for item in plan:
				if item[0] == "cabins" and item[1].y == 0:
					first = maxi(first, (item[1].x - 2) / 3 + 1)
			for i in clampi(int(a.get_slice("=", 1)), 0, 12):
				plan.append(["suite", Vector2i(2 + (first + i / 2) * 3, 0 if i % 2 == 0 else 18), 0 if i % 2 == 0 else 2])
	# Test ships get the full hull and enough lifeboats, so layouts and old balance runs still hold.
	if not career:
		g.refit.set_level("hull", g.refit.max_level("hull"))
	while not career and beds_planned(plan) > int(g.refit.value("pax_limit")) and not g.refit.is_maxed("lifeboats"):
		g.refit.set_level("lifeboats", g.refit.level("lifeboats") + 1)
	if args.has("--fewboats") or args.has("--playtest=advice"):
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
	for a in args:      # --spa=N and --table=N: the two late-game rooms (scripts/luxury.gd), each with a steward of its own
		if a.begins_with("--spa=") or a.begins_with("--table="):
			stewards += luxury_rooms(plan, a.begins_with("--spa="), clampi(int(a.get_slice("=", 1)), 0, 2), big, careless)
	if big and args.has("--nodutyfree"):      # the big ship without her Duty Free, which is what a Captain's Table stands in place of: for telling the two apart
		for item in plan.duplicate():
			if item[0] == "boutique":
				plan.erase(item)
	var roomy: bool = args.has("--roomy")      # a ship provisioned for its headcount: a second Buffet and two more Toilets, and another of each upstairs
	if roomy and not starter and not big:
		plan.append(["buffet", Vector2i(9, 4), 0])
		plan.append(["toilet", Vector2i(20, 5), 0])
		plan.append(["toilet", Vector2i(25, 13), 2])
		stewards += 1
	if big:
		g.upper_deck = true
		var feet: Array = BIG_STAIRS + ([] if careless else BIG_MORE_STAIRS)
		for i in feet.size():      # three flights of stairs, then two lifts, then (on the sensible ship) two more flights
			g.stairs[feet[i]] = feet[i] + Vector2i(0, g.DECK_OFF)
			g.stairs[feet[i] + Vector2i(0, g.DECK_OFF)] = feet[i]
			if i == 3 or i == 4:
				g.lifts[feet[i]] = g.new_lift()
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
	for a in args:      # --less=buffet:1,toilet:2 takes rooms out of the plan, the last of each kind first: for seeing what a ship short of something is like
		if a.begins_with("--less="):
			for bit in a.get_slice("=", 1).split(","):
				for i in maxi(1, int(bit.get_slice(":", 1))):
					for j in range(plan.size() - 1, -1, -1):
						if plan[j][0] == bit.get_slice(":", 0):
							plan.remove_at(j)
							break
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
		if big and not careless:
			# The sensible ship carpets the cabin fronts and the ways across as well, and runs the spine on into the bow.
			g.money += 6000.0
			for deck in [0, g.DECK_OFF]:
				for x in range(2, 39):
					for y in ([2, 17] if x < 36 else [9, 10]):
						g.paint(Vector2i(x, deck + y))
				for x in [9, 21, 26, 33]:
					for y in range(3, 17):
						g.paint(Vector2i(x, deck + y))
		g.tool = "wall"
		for x in range(1, 3):
			g.paint(Vector2i(x, 6))
			g.paint(Vector2i(x, 13))
		g.tool = ""
	for a in args:      # --more=buffet:1,toilet:2 finds deck for more rooms, with a steward for each that wants one
		if a.begins_with("--more="):
			for bit in a.get_slice("=", 1).split(","):
				for i in maxi(1, int(bit.get_slice(":", 1))):
					if add_room(bit.get_slice(":", 0)) and g.STAFFED.has(bit.get_slice(":", 0)):
						stewards += 1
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
	if args.has("--map"):
		print_map()
	charter_prep()      # --charters --prepare: the first letter comes to the gangway, and the captain reads it
	season_man = SeasonCaptain.new()
	season_man.setup(g)
	season_man.ready_for_sea()
	if g.autotest:
		print("SHIP: %d beds, %d stewards, %d cleaners, money $%d" % [g.total_beds(), stewards, cleaners, int(g.money)])
		if g.count_rooms("suite") > 0:
			print("SHIP: %d Suites, %d of the beds" % [g.count_rooms("suite"), g.suite_beds()])
		if g.wear_on or engineers > 0:
			print("SHIP: wear %s, %d engineers" % ["on" if g.wear_on else "off", engineers])
		if g.sick_on or g.count_rooms("sickbay") > 0:
			print("SHIP: lurgy %s, %d Sick Bay" % ["on" if g.sick_on else "off", g.count_rooms("sickbay")])
		if g.lux.aboard(g):
			print("SHIP: %d Spa, %d Captain's Table" % [g.lux.spas, g.lux.tables])
		if g.rowdy_on or officers > 0:
			print("SHIP: rowdiness %s, %d %s" % ["on" if g.rowdy_on else "off", officers, "Master-at-Arms" if officers == 1 else "Masters-at-Arms"])
		if g.gazette.on:
			print("SHIP: the Shipping Gazette is printing: %s" % g.gazette.name_of(g.gazette.stars))
		if g.follies.count() > 0 or g.follies.lit:
			print("SHIP: " + g.follies.summary())
		if not starter and not big and g.lux.spas < 2:      # the input test clicks on the default ship's empty deck: on the big one there is a Buffet there, and --spa=2 puts the second Spa on it (the test bulldozed it)
			var tests = SelfTests.new()
			tests.setup(g)
			tests.input_self_test()
	if career:      # and he goes shopping before the maiden voyage, as anybody would
		career_man = CareerCaptain.new()
		career_man.setup(g, big_plan(false))
		career_man.home()



func add_room(type: String) -> bool:
	# --more: the first stretch of open deck that takes the room with a clear tile all round it, so that it walls nothing in.
	if not g.DEFS.has(type):
		print("Unknown room in --more: ", type)
		return false
	var size: Vector2i = g.DEFS[type]["size"]
	for deck in ([0, g.DECK_OFF] if g.upper_deck else [0]):
		for d in [0, 2]:
			for x in range(3, 40):
				for y in range(3, 17 - size.y):
					var c := Vector2i(x, deck + y)
					if not g.can_place(type, c, d):
						continue
					var clear := true
					for yy in range(c.y - 1, c.y + size.y + 1):
						for xx in range(c.x - 1, c.x + size.x + 1):
							var t := Vector2i(xx, yy)
							clear = clear and g.walkable(t) and not g.reserved(t) and not g.carpets.has(t) and not g.walls.has(t)
					if clear and g.place_room(type, c, d, true) != null:
						return true
	print("DEMO: no deck left for a ", type)
	return false


func luxury_rooms(plan: Array, spa: bool, n: int, big: bool, careless: bool) -> int:
	# Adds up to two Spas or Captain's Tables to a plan, and says how many went in. The ordinary test ship has deck to spare
	# aft of the Theatre and the Pool. The big ship has none, so hers stand where something else did: the Spa takes the place
	# of the third Pool on the main deck, the first Captain's Table that of the Duty Free and the second that of the Sick Bay
	# upstairs. There is room for one Spa only.
	var up: int = g.DECK_OFF
	var spots: Array = [["spa", Vector2i(33, 4), 0], ["spa", Vector2i(11, 13), 2]] if spa else [["table", Vector2i(32, 13), 2], ["table", Vector2i(3, 14), 2]]
	var gone: Array = []
	if big:
		spots = [["spa", Vector2i(34, 13), 3]] if spa else [["table", Vector2i(34, 4), 0], ["table", Vector2i(34, up + 4), 0]]
		gone = [["pool", Vector2i(34, 13)]] if spa else [["boutique", Vector2i(34, 5)], ["sickbay", Vector2i(34, up + 5)]]
	var added := 0
	for i in mini(n, spots.size()):
		if big and not careless:
			for item in plan.duplicate():
				if item[0] == gone[i][0] and item[1] == gone[i][1]:
					plan.erase(item)
		plan.append(spots[i])
		added += 1
	return added


func captain() -> void:
	# Between cruises the --autotest captain can learn from the last one.
	# --latebay: builds a Sick Bay (and hires its nurse) after the first cruise with an outbreak.
	# --hireat=N: before cruise N, takes on an engineer, a Master-at-Arms and one more cleaner.
	var args := OS.get_cmdline_user_args()
	if career_man != null and args.has("--career"):      # --career: he buys what the Purser advises, and nothing else
		career_man.g = g
		season_man.put_back()      # with --season as well: what was done for a card is undone, he goes shopping, and it is done again
		career_man.home()
		season_man.ready_for_sea()
		return
	if args.has("--latebay") and g.count_rooms("sickbay") == 0 and g.v_ill >= Sickbay.OUTBREAK:
		if g.place_room("sickbay", Vector2i(6, 4), 0) != null:
			g.hire("steward")
			print("   LATE BAY: a Sick Bay and a nurse, before cruise %d" % (g.voyage + 1))
	for a in args:
		if a.begins_with("--hireat=") and int(a.get_slice("=", 1)) == g.voyage + 1:
			for role in ["engineer", "officer", "cleaner"]:
				g.hire(role)
			print("   LATE CREW: an engineer, a Master-at-Arms and a cleaner, before cruise %d" % (g.voyage + 1))
	charter_prep()
	season_man.ready_for_sea()


func crew_to(role: String, n: int) -> int:
	var hired := 0
	while g.count_crew(role) < n and hired < 20:
		g.hire(role)
		hired += 1
	return hired


func charter_prep() -> void:
	# --charters --prepare: a captain who reads the letter and gets the ship ready for it, where plain --charters
	# accepts everything and changes nothing. What he changes for one commission he puts back before the next:
	# the route, the ticket price and how he meets a storm. Anybody he hires, he keeps.
	var ch = g.charters
	if not (g.autotest and ch.on and ch.auto and ch.prepare):
		return
	if ch.undo.has("stops"):
		g.stops = ch.undo["stops"]
	if ch.undo.has("fare"):
		g.prices.set_level("fare", int(ch.undo["fare"]))
	if ch.undo.has("captain"):
		g.weather.captain = str(ch.undo["captain"])
	ch.undo = {}
	ch.first_post(g)
	ch.larder(g)
	var did: Array = []
	var beds: int = g.total_beds()
	match str(ch.offer):
		"temperance":
			did.append("no drink ordered")
		"thrift":
			ch.undo["fare"] = g.prices.level("fare")
			g.prices.set_level("fare", 1)
			did.append("tickets at Cheap")
		"duchess":      # every singer is to be seen to bed: a Master-at-Arms for every 40 beds, and one over
			var more: int = crew_to("officer", int(ceil(beds / 40.0)) + 1)
			if more > 0:
				did.append("%d more Masters-at-Arms" % more)
		"cartographers":
			for route in [["toga_major"], ["columnopolis"], ["scaffoldia", "crumblios"]]:
				if take_route(route, 7):
					did.append("a route of %d days" % Ports.plan_days(g.stops).size())
					break
		"antiquarians":
			var ruins: Array = []
			for p in Ports.PORTS:
				if str(p["region"]) == "ruins" and Ports.access(str(p["id"]), g.ship_size(), int(g.refit.value("tender_beds"))) != "" and ruins.size() < 2:
					ruins.append(str(p["id"]))
			if ruins.size() == 2 and take_route(ruins, 0):
				did.append("a route by %s and %s" % [Ports.get_port(ruins[0])["name"], Ports.get_port(ruins[1])["name"]])
		"storm":
			ch.undo["captain"] = g.weather.captain
			g.weather.captain = ""
			did.append("straight through the storm")
			if not g.refit.is_maxed("stabilisers"):
				g.refit.set_level("stabilisers", g.refit.max_level("stabilisers"))
				g.apply_refit()
				did.append("Stabilisers fitted")
		"inspectors":
			var eng: int = crew_to("engineer", int(ceil(beds / 30.0)) + 1)
			var cl: int = crew_to("cleaner", int(ceil(beds / 12.0)))
			if eng + cl > 0:
				did.append("%d more engineers and %d more cleaners" % [eng, cl])
	print("   CHARTER PREP before cruise %d: %s: %s" % [g.voyage + 1, ch.offer if ch.offer != "" else "no letter", ", ".join(PackedStringArray(did)) if not did.is_empty() else "nothing to change"])


func take_route(route: Array, least_days: int) -> bool:
	# Plan this route if the ship can sail it, buying nothing: the test captain is handed the berthing rights.
	var rights: Array = g.unlocked.duplicate()
	for s in route:
		if not rights.has(s):
			rights.append(s)
	if Ports.validate(route, rights, g.ship_size(), int(g.refit.value("tender_beds"))) != "" or Ports.plan_days(route).size() < least_days:
		return false
	g.charters.undo["stops"] = g.stops.duplicate()
	g.unlocked = rights
	g.stops = route.duplicate()
	return true


const BIG_STAIRS := [Vector2i(8, 6), Vector2i(20, 12), Vector2i(26, 6), Vector2i(14, 12), Vector2i(32, 12)]
const BIG_MORE_STAIRS := [Vector2i(5, 12), Vector2i(33, 13)]


func big_plan(careless: bool = false) -> Array:
	# --bigship: the ship a player ends up with. 200 beds in 50 Cabin Blocks over two decks of the full hull, with
	# Lifeboats and the Hold bought up to match. Both decks keep the corridor down the middle; the cabins line the
	# rails, with six more blocks inboard upstairs. Use with --autotest or --perf.
	# --bigship=careless is what 200 beds get from a captain who only ever built cabins: 6 Buffets, 14 Toilets,
	# 2 Theatres, 2 Pools, 4 Bars, a Casino, 2 Gift Shops and one Tour Desk, 3 flights of stairs and 2 lifts.
	# --bigship is the same ship built for her headcount: 9 Buffets, 20 Toilets, 6 Bars, 3 Pools, 2 Casinos, 8 Gift Shops and a
	# Duty Free, 5 Tour Desks, 2 Sick Bays and 2 more flights of stairs (BIG_MORE below), in the space the first left empty.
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
	if not careless:
		plan.append_array(BIG_MORE.map(func(it): return [it[0], Vector2i(it[1].x, it[1].y + (up if it[3] == 1 else 0)), it[2]]))
	return plan


# What the sensible big ship has that the careless one has not: [type, cell, door, deck].
const BIG_MORE := [
	["shop", Vector2i(10, 3), 0, 0], ["desk", Vector2i(18, 3), 0, 0], ["shop", Vector2i(26, 3), 0, 0], ["shop", Vector2i(30, 3), 3, 0],
	["boutique", Vector2i(34, 5), 0, 0], ["bar", Vector2i(34, 11), 2, 0], ["pool", Vector2i(34, 13), 3, 0],
	["sickbay", Vector2i(17, 14), 2, 0], ["desk", Vector2i(28, 15), 3, 0], ["desk", Vector2i(10, 15), 2, 0], ["buffet", Vector2i(1, 14), 2, 0],
	["casino", Vector2i(1, 6), 0, 1], ["desk", Vector2i(6, 11), 2, 1], ["shop", Vector2i(26, 3), 0, 1], ["shop", Vector2i(30, 3), 3, 1],
	["sickbay", Vector2i(34, 5), 0, 1], ["bar", Vector2i(34, 11), 2, 1], ["shop", Vector2i(34, 14), 2, 1], ["buffet", Vector2i(1, 14), 2, 1],
	["toilet", Vector2i(38, 7), 0, 0], ["toilet", Vector2i(38, 11), 2, 0], ["toilet", Vector2i(31, 15), 2, 0],
	["toilet", Vector2i(38, 7), 0, 1], ["toilet", Vector2i(31, 15), 2, 1], ["toilet", Vector2i(28, 15), 1, 1], ["buffet", Vector2i(37, 11), 2, 1],
]


func print_map() -> void:
	# --map: the decks as letters, for laying out a test ship. A room is the first letter of its type (its door's
	# square is a small letter), = is carpet, ^ stairs, L a lift, + a wall, . open deck and a space is not deck at all.
	var letter := {"checkin": "K", "cabins": "C", "suite": "U", "buffet": "B", "toilet": "T", "bar": "R", "theatre": "H", "shop": "G", "pool": "P",
		"mess": "M", "desk": "D", "boutique": "F", "casino": "N", "sickbay": "S", "spa": "A", "table": "X"}
	for y in g.GT:
		if y == g.GH or y == g.GH + 1:
			continue
		var row := "%2d " % (y % g.DECK_OFF)
		for x in g.GW:
			var c := Vector2i(x, y)
			var ch := " "
			if g.is_deck(c):
				ch = "."
				if g.grid_room.has(c):
					ch = str(letter.get(g.grid_room[c].type, "?"))
				elif g.is_lift(c):
					ch = "L"
				elif g.stairs.has(c):
					ch = "^"
				elif g.walls.has(c):
					ch = "+"
				elif g.entries.has(c):
					for r in g.rooms:
						if r.entry == c:
							ch = str(letter.get(r.type, "?")).to_lower()
				elif g.carpets.has(c):
					ch = "="
			row += ch
		print("MAP ", row)
		if y == g.GH - 1:
			print("MAP")


func beds_planned(plan: Array) -> int:
	var n := 0
	for item in plan:
		if item[0] == "cabins":
			n += int(g.DEFS["cabins"]["cap"])
		elif item[0] == "suite":
			n += Suites.BEDS
	return n
