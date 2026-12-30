extends RefCounted
# Cruise Shipulator - follies: five things a maxed ship can waste money on.
#
# They are the second page of the Dry Dock (scripts/follies_panel.gd) and each is drawn on
# the ship (scripts/follies_view.gd). Two of them wait for the Shipping Gazette's stars
# (scripts/stars.gd). The game (game.gd) asks this file what each one does: the prices, the
# gates, the numbers and the words live here. A ship that owns none plays exactly as she
# did, dice and all. Under --autotest nobody can buy one: --follies=all (or a list of ids)
# gives them to the test ship, and --fireworks throws the switch.

const Engineering = preload("res://scripts/engineering.gd")
const Suites = preload("res://scripts/suites.gd")
const FolliesPanel = preload("res://scripts/follies_panel.gd")
const FolliesView = preload("res://scripts/follies_view.gd")

const BARGE := "barge"
const TAPS := "taps"
const HELIPAD := "helipad"
const ORCHESTRA := "orchestra"
const FUNNEL := "funnel"

const FIREWORKS_FEE := 1200.0   # each cruise the fireworks are lit
const FIREWORKS_MOOD := 6.0     # what everybody aboard gets out of them
const FIREWORKS_AT := 0.7       # share of the last day gone when they go up: after dinner, before the packing
const SHOW_SECS := 9.0          # how long the display lasts on screen, in real seconds
const TAPS_DIRT := 0.75         # Toilets with gold taps get dirty this much as fast
const ORCHESTRA_DAY := 150.0    # the orchestra's wages, a day
const ORCHESTRA_MORE := 1.2     # a Theatre with an orchestra keeps this many times as many amused: the seats turn over quicker
const ORCHESTRA_PULL := 2.0     # and people set off for a show this much sooner than boredom would send them,
const ORCHESTRA_NEAR := 2.0     # and will walk this many tiles further for it than for a Bar. The three together sell a fifth more tickets, at 72 and at 200
const TAPS_JOY := 2.0           # points of mood a visit to a gold tap is worth, to anybody
const HELI_CALLOUT := 150.0     # the shipyard's call-out, when the fitter can fly
const STORM_LINE := "Fireworks off the starboard bow, and shortly afterwards off the port one. It is blowing a bit. Passengers still upright are asked to say 'ooh'."

# In the order the page shows them. `stars` is what the Gazette must have given her before the yard will fit it.
const LIST := [
	{"id": BARGE, "name": "Fireworks Barge", "cost": 20000.0, "stars": 0,
		"blurb": "Towed alongside at a distance the insurers chose. The man who lights them has most of his eyebrows.",
		"does": "Lit, everybody aboard is 6 points happier on the last evening. $1,200 each cruise it is lit: the switch is on the Cruise shelf."},
	{"id": TAPS, "name": "Gold Taps", "cost": 30000.0, "stars": 0,
		"blurb": "Nobody likes to make a mess of a room that plainly cost more than they did.",
		"does": "Toilets get dirty 25% slower, and every visit is worth 2 points of mood to whoever turned the tap."},
	{"id": HELIPAD, "name": "Helipad", "cost": 40000.0, "stars": 4,
		"blurb": "For guests who find a gangway a little too much like walking.",
		"does": "Suite guests skip the gangway, both ways. The shipyard's call-out costs $150, not $350: the fitter flies."},
	{"id": ORCHESTRA, "name": "Ship's Orchestra", "cost": 25000.0, "stars": 0,
		"blurb": "Fourteen players, eleven of them sober, and a conductor who counts in guineas.",
		"does": "Theatres sell a fifth more seats: the overture brings people in, and hurries them along. $150 a day in wages."},
	{"id": FUNNEL, "name": "Solid Gold Funnel", "cost": 100000.0, "stars": 5,
		"blurb": "It does nothing. It is gold.",
		"does": "Nothing whatsoever."},
]

var on := true                  # false under --autotest: nothing can be bought (what is already owned still works)
var owned := {}                 # folly id -> true
var lit := false                # the fireworks switch on the Cruise shelf
var fired := false              # they have gone up this cruise
var show_t := -1.0              # seconds into the display on screen, or -1 when the sky is empty
var page = null                 # the Dry Dock's second page
var view = null                 # the node that draws them on the ship


func setup(args: PackedStringArray, autotest: bool) -> void:
	on = not autotest or args.has("--follies")
	for a in args:
		if a.begins_with("--follies="):      # --follies=all, or --follies=barge,taps: the test ship has them already
			for id in (ids() if a == "--follies=all" else Array(a.get_slice("=", 1).split(","))):
				if not get_folly(str(id)).is_empty():
					owned[str(id)] = true
				else:
					print("Unknown folly in --follies: ", id)
	lit = args.has("--fireworks")


func attach(g, refit_panel) -> void:
	# The page in the Dry Dock and the drawing on the ship. Called once, when the HUD is built.
	page = FolliesPanel.new()
	page.setup(g)
	refit_panel.add_page("Follies", page)
	view = FolliesView.new()
	view.setup(g)
	g.view.add_child(view)


# ---------------------------------------------------------------- the catalogue
func ids() -> Array:
	return LIST.map(func(f): return f["id"])


func get_folly(id: String) -> Dictionary:
	for f in LIST:
		if f["id"] == id:
			return f
	return {}


func has(id: String) -> bool:
	return owned.has(id)


func count() -> int:
	return owned.size()


func spent() -> float:
	var sum := 0.0
	for f in LIST:
		if owned.has(f["id"]):
			sum += float(f["cost"])
	return sum


func block_reason(g, id: String) -> String:
	# Why the yard will not fit this one: "" when it will.
	var f: Dictionary = get_folly(id)
	if f.is_empty():
		return "No such thing"
	if owned.has(id):
		return "Fitted"
	if g.gazette.stars < int(f["stars"]):
		return "Needs %s" % g.gazette.name_of(int(f["stars"]))
	if g.money < float(f["cost"]):
		return "Can't afford"
	return ""


func buy(g, id: String) -> bool:
	if not on or g.phase != g.PH_PORT or block_reason(g, id) != "":
		return false
	var f: Dictionary = get_folly(id)
	g.money -= float(f["cost"])
	owned[id] = true
	if id == BARGE:
		lit = true      # nobody buys a fireworks barge to look at
	g.sfx("spend")
	g.announce_text(delivered(id) + (" There is no Theatre for them to play in; they will be paid all the same." if id == ORCHESTRA and g.count_rooms("theatre") == 0 else ""))
	g.career_check()      # after the yard has had its say: a goal met is the better news
	return true


func delivered(id: String) -> String:
	match id:
		BARGE:
			return "The Fireworks Barge is tied on. The fireworks are lit for the last evening of each cruise, at $1,200 a time, unless you switch them off on the Cruise shelf."
		TAPS:
			return "Gold Taps are fitted in every Toilets. The plumber has asked to be searched on his way out, to save time."
		HELIPAD:
			return "The Helipad is bolted on. Suite guests will arrive from above from now on, looking down on everybody, as usual."
		ORCHESTRA:
			return "The Ship's Orchestra has come aboard and is tuning up. This is as good as it gets, we are told."
		FUNNEL:
			return "The Solid Gold Funnel is in place. It does nothing. It is gold. The ship sits four inches lower in the water."
	return ""


# ---------------------------------------------------------------- what each one does
func dirt(type: String) -> float:
	return TAPS_DIRT if type == "toilet" and owned.has(TAPS) else 1.0


func theatre_time() -> float:
	return 1.0 / ORCHESTRA_MORE if owned.has(ORCHESTRA) else 1.0


func theatre_pull() -> float:
	return ORCHESTRA_PULL if owned.has(ORCHESTRA) else 0.0


func theatre_near() -> float:
	return ORCHESTRA_NEAR if owned.has(ORCHESTRA) else 0.0


func joy(type: String) -> float:
	# Mood from the fittings themselves: a gold tap is a gold tap, however clean the ship is.
	return TAPS_JOY if type == "toilet" and owned.has(TAPS) else 0.0


func amuse(type: String) -> float:
	# How much more of a crowd a room of this kind sees to: for the forecast.
	return ORCHESTRA_MORE if type == "theatre" and owned.has(ORCHESTRA) else 1.0


func daily() -> float:
	return ORCHESTRA_DAY if owned.has(ORCHESTRA) else 0.0


func callout_fee() -> float:
	return HELI_CALLOUT if owned.has(HELIPAD) else Engineering.CALLOUT_FEE


func cruise_cost() -> float:
	# What the coming cruise will cost in fireworks: for the forecast.
	return FIREWORKS_FEE if owned.has(BARGE) and lit and not fired else 0.0


func fly_in(g, p) -> void:
	# A Suite guest comes aboard by helicopter: no gangway, no Check-in, straight to their own door.
	if not owned.has(HELIPAD) or not Suites.is_guest(p.type) or p.cabin == null:
		return
	p.checked_in = true
	p.pos = g.centre(p.cabin.entry) + p.offset


func fly_out(g) -> void:
	# And goes home the same way, while everybody else is finding their shoes.
	if not owned.has(HELIPAD):
		return
	for p in g.pax:
		if p.state != g.ST_GONE and Suites.is_guest(p.type):
			g.leave_ship(p)


func sail(_g) -> void:
	fired = false
	show_t = -1.0


func home() -> void:
	# Back in port with the report read: last night's display is over, and the switch is for the next one.
	fired = false
	show_t = -1.0


func tick(g) -> void:
	# The last evening: if the switch is on, up they go, and the invoice with them.
	if fired or not lit or not owned.has(BARGE) or g.day != g.schedule.size() or g.day_t < FIREWORKS_AT * g.DAY_LEN:
		return
	fired = true
	g.money -= FIREWORKS_FEE
	g.v_upkeep += FIREWORKS_FEE
	for p in g.pax:
		if p.state != g.ST_GONE:
			p.happy = clampf(p.happy + FIREWORKS_MOOD, 0.0, 100.0)
			if g.ledger_on:
				g.led("fireworks", FIREWORKS_MOOD)
	show_t = 0.0
	g.sfx("fireworks")
	g.announce_text(STORM_LINE if g.weather.today == g.weather.STORM else "Fireworks off the starboard bow. Passengers are asked to say 'ooh' and 'aah' in an orderly fashion.")


func showing() -> bool:
	return show_t >= 0.0


# ---------------------------------------------------------------- the switch on the Cruise shelf
func toggle(g) -> void:
	if owned.has(BARGE) and not fired:
		lit = not lit
		g.sfx("click")


func shelf_sub() -> String:
	if not owned.has(BARGE):
		return "No barge yet"
	if fired:
		return "Gone up"
	return "Lit: $1,200" if lit else "Not lit"


func shelf_lock(g) -> String:
	# Why the switch cannot be thrown, or "".
	if not owned.has(BARGE):
		return "Needs a Fireworks Barge: Dry Dock, the Follies page, $20,000."
	if fired:
		return "They have gone up. There is another box for the next cruise."
	if g.phase == g.PH_DISEMBARK or g.phase == g.PH_REPORT:
		return "Everybody is going home. Light them next time."
	return ""


func shelf_tip() -> String:
	return "Fireworks on the last evening: everybody aboard is 6 points happier. $1,200 each cruise they are lit, paid as they go up. Click to switch them %s." % ("off" if lit else "on")


# ---------------------------------------------------------------- words and sums for everybody else
func rows(_g) -> Array:
	# For the forecast panel: [label, text] for what the follies will cost the coming cruise.
	var out: Array = []
	if cruise_cost() > 0.0:
		out.append(["Fireworks", "$1,200 on the last evening, in Money out"])
	return out


func cost_note() -> String:
	# Beside "Running costs" on the cruise report, which is where the fireworks were paid for: the sheet has no room for a line of their own.
	return "  (fireworks $1,200)" if fired else ""


func stats() -> Dictionary:
	return {"follies": owned.size()}


func summary() -> String:
	# For the test log.
	var names: Array = []
	for f in LIST:
		if owned.has(f["id"]):
			names.append(str(f["id"]))
	return "FOLLIES: %s; fireworks %s" % ["none" if names.is_empty() else ", ".join(PackedStringArray(names)), "went up" if fired else ("lit" if lit else "not lit")]


# ---------------------------------------------------------------- save / load
func save_state() -> Dictionary:
	var list: Array = []
	for f in LIST:
		if owned.has(f["id"]):
			list.append(f["id"])
	return {"owned": list, "lit": lit}


func load_state(d: Dictionary) -> void:
	# A save from before there were follies has none, and nothing lit.
	owned = {}
	lit = false
	fired = false
	show_t = -1.0
	var list = d.get("owned")
	if list is Array:
		for id in list:
			if not get_folly(str(id)).is_empty():
				owned[str(id)] = true
	lit = d.get("lit") is bool and bool(d.get("lit")) and owned.has(BARGE)
