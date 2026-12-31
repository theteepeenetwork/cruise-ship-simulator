extends RefCounted
# Cruise Shipulator - the --career test captain: a new player's ship, sailed as a player would sail her, by somebody who
# buys whatever the Purser advises (scripts/advice.gd) and nothing else. It is how the climb from 24 lifeboat seats to
# 200 is measured (README, "The way up"):
#
#     godot --headless --path . -- --career --seed=1
#
# Each time the ship is home he asks the Purser, buys it if the till can pay and still stock the hold, and asks again.
# Each cruise prints a CAREER line; the last CLIMB line says which cruise first sailed with 48, 80, 110, 150 and 200
# seats. He stops one cruise after the 200th seat, or after --cruises=N (40 unless told). With
# --carryon he sails the lot, and a LATE line before each cruise says how the stars, ranks, luxury and follies are coming.

const Advice = preload("res://scripts/advice.gd")
const Ports = preload("res://scripts/ports.gd")
const Seats = preload("res://scripts/seats.gd")
const Swap = preload("res://scripts/swap.gd")

const MARKS := [48, 80, 110, 150, 200]
const CRUISES := 40
const FLOAT := 100.0            # what he will not spend: the hold wants filling before the fares come in
const FLOAT_A_HEAD := 25.0
const STAIRS := [Vector2i(8, 6), Vector2i(20, 12), Vector2i(14, 12), Vector2i(26, 6), Vector2i(32, 12), Vector2i(5, 12), Vector2i(33, 13)]

var g
var plan: Array = []            # where the well-built ship of 200 keeps everything (scripts/test_ship.gd): he builds towards her
var reached := {}               # seats -> the first cruise sailed with them
var bad := {}                   # places that walled something in when he tried them
var spent := 0.0
var done := false


func setup(game, big_plan: Array) -> void:
	g = game
	plan = big_plan
	g.advice.spotter = spot
	g.advice.order = g.advice.order.filter(func(id): return id != "stores" and id != "command")      # he stocks the hold as he sails, whatever was on the shelves last time
	g.weather.captain = "round"      # he reads the forecast, and goes round a storm as it advises
	g.lux.open_all = false      # head office signs for a Spa when he has the rank, like anybody else
	var told := false
	for a in OS.get_cmdline_user_args():
		told = told or a.begins_with("--cruises=")
	if not told:
		g.test_cruises = CRUISES


func upstairs_open() -> bool:
	return g.upper_deck and not g.stairs.is_empty()


func spot(type: String) -> Array:
	# Where the big ship keeps one, if that is free and can be reached; failing that, wherever there is deck.
	for it in plan:
		var c: Vector2i = it[1]
		if str(it[0]) != type or bad.has(c) or (c.y >= g.DECK_OFF and not upstairs_open()):
			continue
		if g.can_place(type, c, int(it[2])):
			return [c, int(it[2])]
	return Advice.scan(g, type, bad)


func all_reached() -> bool:
	# Every door aboard can still be walked to from the gangway.
	var from: Vector2i = g.GANGWAY + Vector2i(1, 0)
	for r in g.rooms:
		if g.find_path(from, r.entry).is_empty():
			return false
	return true


func build(type: String) -> bool:
	for attempt in 12:
		var s: Array = spot(type)
		if s.is_empty():
			return false
		var r = g.place_room(type, s[0], int(s[1]))
		if r == null:
			return false
		if all_reached():
			return true
		g.demolish(r)      # it walled something in: he has it out again, and the yard, unusually, gives all his money back
		g.money += float(g.DEFS[type]["cost"]) * 0.5
		bad[s[0]] = true
	return false


func stairs() -> bool:
	var before: int = g.stairs.size()
	for c in STAIRS:
		var hi: Vector2i = c + Vector2i(0, g.DECK_OFF)
		if g.stairs.has(c) or not g.walkable(c) or not g.walkable(hi) or g.reserved(c) or g.reserved(hi):
			continue
		g.tool = "stairs"
		g.paint(c)
		g.tool = ""
		break
	return g.stairs.size() > before


func carpet(squares: int) -> bool:
	# Where the well-built ship has hers: down the middle of both decks first, then along the cabin fronts and the ways across.
	var before: int = g.carpets.size()
	var where: Array = []
	for deck in ([0, g.DECK_OFF] if g.upper_deck else [0]):
		for x in range(2, 39):
			where.append_array([Vector2i(x, deck + 9), Vector2i(x, deck + 10)])
	for deck in ([0, g.DECK_OFF] if g.upper_deck else [0]):
		for x in range(2, 36):
			where.append_array([Vector2i(x, deck + 2), Vector2i(x, deck + 17)])
		for x in [9, 21, 26, 33]:
			for y in range(3, 17):
				where.append(Vector2i(x, deck + y))
	g.tool = "carpet"
	for c in where:
		if g.carpets.size() < before + squares:
			g.paint(c)
	g.tool = ""
	return g.carpets.size() > before


func act(a: Dictionary) -> bool:
	var what: Array = a["do"]
	var purse: float = g.money
	var ok := false
	match str(what[0]):
		"refit":
			var was: int = g.refit.level(str(what[1]))
			g._on_refit_buy(str(what[1]))
			ok = g.refit.level(str(what[1])) > was
		"build":
			ok = build(str(what[1]))
		"hire":
			g.hire(str(what[1]))
			ok = true
		"deck":
			g.deck_ask = true
			g.deck_button()
			g.view_deck = 0
			ok = g.upper_deck
		"stairs":
			ok = stairs()
		"carpet":
			ok = carpet(int(what[1]))
		"folly":
			ok = g.follies.buy(g, str(what[1]))
		"swap":
			ok = Swap.carry_out(g, what[1])
		"route":      # the berthing rights if she has not got them, and the week it makes
			if not g.unlocked.has(str(what[1])):
				g._on_unlock(str(what[1]), a["price"])
			if g.unlocked.has(str(what[1])):
				g.stops = [str(what[1])]
				ok = true
		"pull":
			ok = pull(str(what[1]))
	spent += purse - g.money
	return ok


func pull(type: String) -> bool:
	# "Which Cabin Block comes down he leaves to you": the last one that was built.
	for i in range(g.rooms.size() - 1, -1, -1):
		var r = g.rooms[i]
		if r.type == "cabins":
			g.demolish(r)
			return g.place_room(type, r.rect.position, r.door) != null
	return false


func route() -> void:
	# A ship that has outgrown her route and cannot yet pay for Tenders sails somewhere that will have her.
	if Ports.validate(g.stops, g.unlocked, g.ship_size(), Seats.reach(g)) == "":
		return
	for id in ["sangria_sands", "flipflop_cay"]:
		if Ports.validate([id], g.unlocked, g.ship_size(), Seats.reach(g)) == "":
			g.stops = [id]
			print("   CAREER ROUTE: to %s" % str(Ports.get_port(id)["name"]))
			return
	g.stops = []
	print("   CAREER ROUTE: nowhere will have her: three days at sea")


func home() -> void:
	# In port, before the next cruise: ask, buy, ask again.
	if done:
		return
	var bought: Array = []
	var last := ""
	for i in 60:
		var keep: float = FLOAT + FLOAT_A_HEAD * g.bookings()
		var a: Dictionary = g.advice.best(g, g.money - keep)
		last = g.advice.words(g, a)
		if a.is_empty() or not a["afford"]:
			break
		if not act(a):
			print("   CAREER: could not do as advised: %s" % last)
			break
		bought.append(str(a["name"]))
	route()
	for m in MARKS:
		if g.pax_limit() >= m and not reached.has(m):
			reached[m] = g.voyage + 1
	print("   CAREER before cruise %d: %d seats, %d beds, carries %d, %d rooms, crew %d/%d/%d/%d, hull %d, %s, $%d. Bought: %s. Then: %s" % [g.voyage + 1, g.pax_limit(), g.total_beds(), g.ship_size(), g.rooms.size(),
		g.count_crew("steward"), g.count_crew("cleaner"), g.count_crew("engineer"), g.count_crew("officer"), g.hull_w, "two decks" if g.upper_deck else "one deck", int(g.money),
		"nothing" if bought.is_empty() else ", ".join(PackedStringArray(bought)), last])
	print("   CLIMB: %s" % ", ".join(PackedStringArray(MARKS.map(func(m): return "%d seats %s" % [m, ("cruise %d" % int(reached[m])) if reached.has(m) else "not yet"]))))
	if not OS.get_cmdline_user_args().has("--carryon"):
		stop_there()
	else:
		print("   LATE before cruise %d: %d stars, %s, %d Suites, %d Spas, %d Captain's Tables, follies %s, %d gangways, $%d" % [g.voyage + 1, g.gazette.stars, g.career.rank_name(), g.count_rooms("suite"), g.count_rooms("spa"), g.count_rooms("table"), str(g.follies.owned), 1 + g.refit.level("gangway"), int(g.money)])


func stop_there() -> void:
	if reached.has(MARKS[-1]) and g.test_cruises > g.voyage + 1:
		g.test_cruises = g.voyage + 1      # one cruise with all 200 seats, and that will do
		done = true
