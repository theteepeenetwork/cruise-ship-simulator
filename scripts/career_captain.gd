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
const Berths = preload("res://scripts/berths.gd")

const MARKS := [48, 80, 110, 150, 200]
const CRUISES := 40
const FLOAT := 100.0            # what he will not spend: the hold wants filling before the fares come in
const FLOAT_A_HEAD := 25.0

var g
var reached := {}               # seats -> the first cruise sailed with them
var bad := {}                   # places that walled something in when he tried them
var spent := 0.0
var done := false
var design := false             # --design: he furnishes his rooms himself


func setup(game) -> void:
	g = game
	g.advice.spotter = spot
	g.advice.order = g.advice.order.filter(func(id): return id != "stores")      # he stocks the hold as he sails, whatever was on the shelves last time
	g.weather.captain = "round"      # he reads the forecast, and goes round a storm as it advises
	g.lux.open_all = false      # head office signs for a Spa when he has the rank, like anybody else
	design = OS.get_cmdline_user_args().has("--design")
	var told := false
	for a in OS.get_cmdline_user_args():
		told = told or a.begins_with("--cruises=")
	if not told:
		g.test_cruises = CRUISES


func spot(type: String) -> Array:
	# Where a sensible captain keeps one (scripts/berths.gd); failing that, wherever there is deck.
	var s: Array = Berths.slot(g, type, bad)
	return s if not s.is_empty() else Advice.scan(g, type, bad)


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
			if design:
				pack(r)
			return true
		g.demolish(r)      # it walled something in: he has it out again, and the yard, unusually, gives all his money back
		g.money += float(g.DEFS[type]["cost"]) * 0.5
		bad[s[0]] = true
	return false


func pack(r) -> void:
	# --design: a captain who furnishes his own rooms, as full as they will go while the money lasts.
	g.draft.open_room(r)
	g.draft.fill()
	if g.draft.cost() > 0.0 and g.draft.cost() < g.money - FLOAT - FLOAT_A_HEAD * g.bookings():
		g.draft.finish()
	g.draft.cancel()
	g.selected = null


func carpet(squares: int) -> bool:
	# Down the middle of every deck first, then along the cabin fronts and the ways across.
	var before: int = g.carpets.size()
	var where: Array = []
	for d in g.decks:
		for x in range(2, 39):
			where.append_array([Vector2i(x, d * g.DECK_OFF + 9), Vector2i(x, d * g.DECK_OFF + 10)])
	for d in g.decks:
		for x in range(2, 36):
			where.append_array([Vector2i(x, d * g.DECK_OFF + 2), Vector2i(x, d * g.DECK_OFF + 17)])
		for x in Berths.ACROSS:
			for y in range(3, 17):
				where.append(Vector2i(x, d * g.DECK_OFF + y))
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
			ok = true
		"stairs":
			ok = Berths.climb(g, "stairs", int(what[1]))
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
		g.count_crew("steward"), g.count_crew("cleaner"), g.count_crew("engineer"), g.count_crew("officer"), g.hull_w, "%d deck%s" % [g.decks, "" if g.decks == 1 else "s"], int(g.money),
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
