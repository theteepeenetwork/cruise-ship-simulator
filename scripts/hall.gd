extends RefCounted
# Cruise Shipulator - the Hall of Ships, and the handover that puts a ship in it (The Next Ship).
#
# With four stars (three, for any ship after the first) and PRICE in the till, the Dry Dock's third page (scripts/command_panel.gd) offers a new command: the
# ship retires to the Hall (scripts/hall_panel.gd), and the captain starts again on a hull of another kind
# (scripts/hulls.gd). One ship at a time, always. hand_over() is the only way it happens, and it does three things in this
# order: a copy of the save is written to a file of its own and read back; if that did not work it stops there and nothing
# has changed; and only then is the new ship built, as a save of her own that the game loads like any other.

const Hulls = preload("res://scripts/hulls.gd")
const Ports = preload("res://scripts/ports.gd")
const SaveGame = preload("res://scripts/savegame.gd")
const CommandPanel = preload("res://scripts/command_panel.gd")
const HallPanel = preload("res://scripts/hall_panel.gd")

const PRICE := 750000.0      # what a new command wants in the till. A career ship earns about $115,000 a late cruise, and passes $400,000 at cruise 24 to 28: that was no saving up at all
const STARS := 4             # and what the Gazette must be giving her on the day, the first time
const STARS_AFTER := 3       # and any other time: a captain with a ship in the Hall has shown what he can do, and an awkward hull is no place to be stuck
const START := 20000.0       # what comes along, of all that was in the till
const HANDS := 3             # and how many of the crew
const NAME_HELPS := 5.0      # what a five-star ship in the Hall adds to the next one's name, once
const MOST := 200            # entries kept

const COMES := ["Your rank, your goals and every anchor", "Your pennants", "Berthing rights, wherever you bought them", "Three of the crew, your pick, with their stripes and wages", "$20,000"]
const STAYS := ["The ship, every room in her and every refit", "The rest of the till, all of it", "Her stars, her follies and her good name", "The rest of the crew", "What is in the hold, and anything booked or signed"]

var on := true
var ships: Array = []        # retired, in order: {hull, rating, stars, cruises, seats, pennants, copy, no}
var best := -1.0             # the best rating of the ship in hand
var most := 1                # and the most stars she has been given
var gift := false            # a five-star ship has already given the next one her five points
var had: Array = []          # pennants won before this ship: the rest are hers
var page                     # the Dry Dock's third page
var panel                    # and the Hall itself
var log_row                  # and the retired ships' line in the Ship's Log


func setup(args: PackedStringArray, autotest: bool) -> void:
	on = not autotest
	for a in args:
		if a == "--hall" or a.begins_with("--hull=") or a.begins_with("--hall="):
			on = true


func attach(g, refit_panel, layer: CanvasLayer) -> void:
	page = CommandPanel.new()
	page.setup(g)
	refit_panel.add_page("New command", page)
	panel = HallPanel.new()
	panel.setup(g)
	layer.add_child(panel)


func shelve(g, menu: Panel) -> void:
	# The retired ships' line in the Ship's Log. The Hall goes over the log, so it is brought to the front here.
	log_row = HallPanel.Shelf.new()
	log_row.build(g, menu)
	panel.get_parent().move_child(panel, -1)


# ---------------------------------------------------------------- the ship in hand
func record(g) -> void:
	# The end of a cruise: her best so far.
	best = maxf(best, g.rating)
	most = maxi(most, g.gazette.stars)


func hers(g) -> Array:
	return g.season.pennants.filter(func(id): return not had.has(id))


func entry(g, copy: int = 0) -> Dictionary:
	# How she will be remembered.
	var top: float = best
	if top < 0.0 and ships.is_empty():      # a save from before there was a Hall: the career has been keeping the record, and she is the only ship it has known
		top = float(g.career.best.get("rating", g.rating))
	return {"hull": g.hull, "rating": clampf(top, 0.0, 100.0), "stars": maxi(most, g.gazette.stars), "cruises": g.voyage, "seats": g.pax_limit(), "pennants": hers(g).duplicate(), "copy": copy}


func stats(g) -> Dictionary:
	# For the goals (scripts/career.gd).
	if not on:
		return {}
	var kinds := {}
	for s in ships + [{"hull": g.hull}]:
		if str(s["hull"]) != Hulls.FIRST:
			kinds[str(s["hull"])] = true
	return {"most_seats": int(g.refit.value_at("lifeboats", g.refit.max_level("lifeboats"))), "ships_retired": ships.size(), "here": g.voyage, "hulls_sailed": kinds.size(), "odd_stars": g.gazette.stars if g.hull != Hulls.FIRST else 0}


func start_rep(hull: String) -> float:
	# The name a new ship starts with. A five-star ship in the Hall is worth five points to the next one, once.
	return minf(100.0, float(Hulls.find(hull)["rep"]) + (NAME_HELPS if owed() else 0.0))


func owed() -> bool:
	return not gift and ships.any(func(s): return int(s["stars"]) >= 5)


func owed_after(g) -> bool:
	return not gift and (owed() or int(entry(g)["stars"]) >= 5)


# ---------------------------------------------------------------- the offer
func offers(g) -> Array:
	# The hulls the yard has: any but the one she is.
	return Hulls.FOR_SALE.filter(func(id): return id != g.hull)


func stars_wanted() -> int:
	return STARS if ships.is_empty() else STARS_AFTER


func ready(g) -> bool:
	return on and g.phase == g.PH_PORT and g.gazette.stars >= stars_wanted() and g.money >= PRICE


func block_reason(g) -> String:
	# Why there is no new command today: "" when there is.
	if g.phase != g.PH_PORT:
		return "Only in port"
	if g.gazette.stars < stars_wanted():
		return "Needs %s" % g.gazette.name_of(stars_wanted())
	if g.money < PRICE:
		return "%s short" % money(PRICE - g.money)
	return "" if on else "Not today"


static func money(v: float) -> String:
	var s := str(int(ceilf(absf(v))))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-$" if v < 0.0 else "$") + s + out


func hands_wanted(g) -> int:
	return mini(HANDS, g.crew.size())


func comes(g) -> Array:
	# COMES, for a ship with fewer than three aboard.
	var n: int = hands_wanted(g)
	if n == HANDS:
		return COMES
	var out: Array = COMES.duplicate()
	out[3] = ["Nobody: she has no crew to bring", "The one crew member she has, stripes, wages and all", "Both of the crew, with their stripes and wages"][n]
	return out


func also_stays(g) -> String:
	# Things she is in the middle of, which end with her.
	var bits: Array = []
	if g.season.on and g.season.card != "":
		bits.append("a Season")
	if g.charters.on and g.charters.taken:
		bits.append("a commission you accepted")
	return "" if bits.is_empty() else "She is in the middle of %s. %s stays unfinished, and nobody pays for half." % [" and ".join(PackedStringArray(bits)), "That" if bits.size() == 1 else "All of it"]


# ---------------------------------------------------------------- the handover
func hand_over(g, hull: String, crew: Array) -> String:
	# Retire her and take command of the next. "" when it is done; otherwise what went wrong, with nothing changed.
	if block_reason(g) != "":
		return "Not today: %s." % block_reason(g).to_lower()
	if not offers(g).has(hull):
		return "The yard has no such ship."
	var hands: Array = []
	for c in crew:
		if g.crew.has(c) and not hands.has(c):
			hands.append(c)
	if hands.size() != hands_wanted(g):
		return "Pick %d of the crew to bring." % hands_wanted(g)
	var data: Dictionary = g.save_data()
	var copy: int = SaveGame.write_kept(data, ships.reduce(func(top, s): return maxi(top, int(s["copy"])), 0))
	if copy < 0:
		return "The copy of your save could not be written, so nothing has been handed over. She is still yours, exactly as she was. Is the disk full?"
	var old: Dictionary = entry(g, copy)
	var name: String = Hulls.title(g.hull)
	g.load_data(fresh(g, hull, hands, data, old))
	var logged: bool = g.autotest or g.shot_mode or SaveGame.write(0, g.save_data())      # the autosave is the new ship's from here; the old one has her copy
	g.career_check()
	g.announce_text("%s has gone to the Hall of Ships, with a copy in the Ship's Log. This is the %s. She has %s." % [name, Hulls.title(hull), "a gangway, two lifts, and nothing on either floor" if bool(Hulls.find(hull)["fitted"]) else "a gangway, and that is about all"])
	if not logged:
		g.announce_text("The autosave could not be written. Save the new ship in a slot before you close the game.")
	return ""


func fresh(g, hull: String, hands: Array, data: Dictionary, old: Dictionary) -> Dictionary:
	# The new ship, written as a save: what comes along, and an empty deck. Everything not in here starts as it does in a new game.
	var h: Dictionary = Hulls.find(hull)
	var rows: Array = ships.duplicate(true)
	rows.append(old)
	var bonus: bool = owed_after(g)
	var rep: float = minf(100.0, float(h["rep"]) + (NAME_HELPS if bonus else 0.0))
	var who: Array = []
	for i in g.crew.size():
		if hands.has(g.crew[i]):
			who.append(data["crew"][i])
	var post: Dictionary = data["charters"]
	var out := {"money": START, "voyage": 0, "reputation": rep, "demand": clampf(0.2 + rep / 100.0, 0.2, 1.0), "rating": -1.0,
		"unlocked": data["unlocked"], "stops": ["sangria_sands"], "rooms": [], "walls": [], "carpets": [],
		"crew": who, "pay": data["pay"], "newcomer_serial": data["newcomer_serial"], "stewards": 0, "cleaners": 0, "engineers": 0, "officers": 0,
		"upper_deck": bool(h["fitted"]), "stairs": [], "lifts": SaveGame.cells_to(h["lifts"]),
		"career": data["career"], "season": {"begun": data["season"]["begun"], "pennants": data["season"]["pennants"], "last": data["season"]["last"], "sailed": data["season"]["sailed"]},
		"charters": {"won": post["won"], "lost": post["lost"], "earned": post["earned"], "last": post["last"]},
		"hull": hull, "hall": {"ships": rows, "best": -1.0, "most": 1, "gift": gift or bonus, "had": data["season"]["pennants"]}}
	return JSON.parse_string(JSON.stringify(out))      # as it would come back from a file, and sharing nothing with the ship she follows


# ---------------------------------------------------------------- saving
func save_state() -> Dictionary:
	return {"ships": ships, "best": best, "most": most, "gift": gift, "had": had}


func load_state(d: Dictionary) -> void:
	# A save from before there was a Hall has an empty one.
	ships = []
	for s in (d["ships"] if d.get("ships") is Array else []):
		if s is Dictionary and ships.size() < MOST:
			var pens = s.get("pennants")
			ships.append({"hull": Hulls.known(s.get("hull")), "rating": clampf(num(s, "rating"), 0.0, 100.0), "stars": clampi(int(num(s, "stars")), 1, 5), "cruises": maxi(0, int(num(s, "cruises"))),
				"seats": clampi(int(num(s, "seats")), 0, 200), "pennants": (pens as Array).filter(func(p): return p is String) if pens is Array else [], "copy": maxi(0, int(num(s, "copy")))})
	best = clampf(num(d, "best", -1.0), -1.0, 100.0)
	most = clampi(int(num(d, "most", 1.0)), 1, 5)
	gift = d.get("gift") is bool and bool(d.get("gift"))
	had = (d["had"] as Array).filter(func(p): return p is String) if d.get("had") is Array else []


static func num(d: Dictionary, key: String, fallback: float = 0.0) -> float:
	var v = d.get(key)
	return float(v) if v is float or v is int else fallback


# ---------------------------------------------------------------- for tests and pictures
func stage(g, hull: String) -> void:
	# --hull=<id>: the ship as somebody who has just taken command of her finds her, with the rank that got them there and
	# the berthing rights of a captain who has sailed a week or two. "first" is the first ship on the same terms, to compare with.
	if hull != "first" and not Hulls.TABLE.has(hull):
		print("Unknown hull in --hull: ", hull)
		return
	for goal in g.career.GOALS:
		if not ["five_star", "because_we_could"].has(str(goal["id"])) and str(goal["tier"]) != "captaincy":
			g.career.done[str(goal["id"])] = true
	g.hull = Hulls.known(hull)
	g.reputation = start_rep(g.hull)
	g.demand = clampf(0.2 + g.reputation / 100.0, 0.2, 1.0)
	Hulls.fit(g.refit, g.hull)
	fit_out(g)
	if not g.unlocked.has("toga_major"):      # every career measured has bought it by the time it could retire a ship
		g.unlocked.append("toga_major")
	ships = [{"hull": Hulls.FIRST, "rating": 84.0, "stars": 4, "cruises": 34, "seats": 200, "pennants": [], "copy": 0}]


func shot(g) -> void:
	# For a picture of the Hall: a captain with a past.
	ships = [{"hull": "", "rating": 91.0, "stars": 5, "cruises": 41, "seats": 200, "pennants": ["tour", "people", "shipshape"], "copy": SaveGame.KEPT},
		{"hull": "duchess", "rating": 88.0, "stars": 4, "cruises": 29, "seats": 110, "pennants": ["quiet"], "copy": SaveGame.KEPT + 1},
		{"hull": "grimsby", "rating": 79.0, "stars": 3, "cruises": 12, "seats": 150, "pennants": [], "copy": SaveGame.KEPT + 2}]
	g.hull = "reluctant"
	g.voyage = 3
	best = 74.0


static func fit_out(g) -> void:
	# The deck and the lifts that come with her, for a ship that was not loaded from a save.
	var h: Dictionary = Hulls.find(g.hull)
	if not bool(h["fitted"]):
		return
	g.upper_deck = true
	for c in h["lifts"]:
		var top: Vector2i = c + Vector2i(0, g.DECK_OFF)
		g.stairs[c] = top
		g.stairs[top] = c
		g.lifts[c] = g.new_lift()
	g.rebuild_nav()
