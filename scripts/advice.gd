extends RefCounted
# Cruise Shipulator - the Purser's Advice: one line, on the cruise report and on the Cruise shelf, naming the single
# best thing to buy next, what it costs and why, and a click away from the panel that sells it.
#
# The Purser goes down a list (ORDER, below) and stops at the first thing the ship wants that the till can pay for.
# If the till can pay for none of them, the line names the first all the same and says "when funds allow". Nothing
# already owned, and nothing head office or the Gazette has locked, is ever named. The game (game.gd) owns the ship
# and the money; every rule and every word of the line live here. Off under plain --autotest, so the saved outputs
# hold; on in real play, with --advice, and for the --career test captain (scripts/career_captain.gd), who buys
# whatever it says.
#
# The order was measured, not guessed (README, "The way up"): a steward for a room that is shut, an engineer for
# rooms wearing out, and seats for beds that cannot be sold all pay for themselves inside a cruise; the rooms people
# queue for come before more beds, because beds bought first sail on a ship people already complain about.

const Hulls = preload("res://scripts/hulls.gd")
const Forecast = preload("res://scripts/forecast.gd")
const Ports = preload("res://scripts/ports.gd")
const Seats = preload("res://scripts/seats.gd")
const Suites = preload("res://scripts/suites.gd")
const Engineering = preload("res://scripts/engineering.gd")
const Order = preload("res://scripts/order.gd")
const Sickbay = preload("res://scripts/sickbay.gd")
const Provisions = preload("res://scripts/provisions.gd")
const Luxury = preload("res://scripts/luxury.gd")
const Gangways = preload("res://scripts/gangways.gd")
const Swap = preload("res://scripts/swap.gd")

const TITLE := "Purser's advice"
const LATER := ", when funds allow"
const NOTHING := "Purser's advice: nothing wants buying. He has checked twice, and is as surprised as you are."
const MINDED := "Purser's advice: nothing more to buy today. The Gazette minded %s most, %s. %s"
const WAIT_SEE := "Purser's advice: sail her as she is. The Gazette minded %s most last time, %s: see what today's purchases do for it."
const UNREAD := "Purser's advice: nothing more to buy today. Bring her home once more, and he will say what the Gazette minded most."
const CONTENT := "Purser's advice: nothing more to buy, and nothing the Gazette minded worth the ink. The next star is a matter of keeping it up."
const FULL_UP := "Purser's advice: nothing that will fit. She is short of %s, and there is no deck left. A Cabin Block fewer would make room."

# What the Purser looks at, first to last.
const ORDER := ["stores", "steward", "engineer", "relief", "stairs", "waters", "lifeboats", "port", "theatre", "wants", "checkin", "hold", "cleaner", "officer", "sickbay", "corridor", "weather", "gangway",
	"week", "bargain", "trade", "cabins", "rank", "refit", "star", "minded", "folly", "command"]

# What may be bought while the till saves up for something dearer further up the list: the cheap things a ship is short of.
# More beds, the luxuries and the yard's odds and ends wait their turn.
const JUMPS := ["stores", "steward", "engineer", "relief", "stairs", "waters", "theatre", "wants", "checkin", "hold", "cleaner", "officer", "sickbay", "corridor", "weather", "gangway", "week", "bargain", "trade"]

# What he does not save up for: named when the till can pay, passed over when it cannot, so that a shop never keeps beds waiting.
const OPTIONAL := ["gangway", "stores", "weather", "week", "bargain", "trade", "refit", "minded", "command"]

# Suggestions rather than wants: said on two homecomings running, and then not again for five, so that a captain who
# would rather not is not nagged, and hears what comes after them on the list.
const SUGGESTED := ["week", "suites", "command"]
const SAID_FOR := 2
const QUIET_FOR := 5

const RELIEF_FROM := 40          # seats: from here one spare steward for every ROOMS_A_SPARE staffed rooms, or every room shuts whenever its steward sleeps
const ROOMS_A_SPARE := 5         # six spares on a ship of 200 were worth seven points of rating (measured, README)
const THEATRE_FROM := 60         # aboard: the first Theatre, before any more Bars or Pools
const THEATRES_FROM := 140       # and the second: the two with the spares were worth eleven points
const WEEK_FROM := 150           # aboard: a well-run ship of 200 was rated twelve points higher on a week than on three days
const SHORT_TRIP := 5            # days: a route shorter than this is a short one
const WEEK := 7
const FULL := 0.9               # with nine beds in ten booked there is custom for more
const DESK_FROM := 25           # one Check-in for 40 cost five points of rating and $1,400 a cruise, and eight points for 72: a second from 25 aboard
const BEDS_A_CLEANER := 20.0    # the test ships that stay clean have a cleaner for every 18 to 20 beds
const BEDS_AN_ENGINEER := 70.0  # one engineer keeps up with about sixty beds, and falls behind past seventy
const BEDS_AT_MOST := 35.0        # and no ship wants more than one for this many, whatever comes home broken: the well-built 200 has six
const BROKEN_HOME := 2          # rooms still out of order when she came home that say the engineers are not keeping up
const BEDS_AN_OFFICER := 65.0   # one Master-at-Arms sees about ten people to bed in a cruise: the well-built 200 has three
const LEFT_SINGING := 8         # and this many left to it last cruise say that one more is wanted
const WORN_FOR_MORE := 3        # a second engineer is for a ship where the first has this many rooms rattling
const CARPET_FROM := 150         # no carpet cost a ship of 200 twelve points of rating, and ships of 40 and 72 nothing that could be measured
const CARPET_SHORT := 0.75      # fewer squares than this for each one she carries, and he asks for one a head
const GANG_SAVES := [0.2, 0.3, 0.3]      # days another gangway must take off the boarding before he names it
const LUXURY_FROM := 60         # a Spa does not come back on 40 beds and comes back in three cruises on 72
const HEADS_A_SHOP := 40       # a Gift Shop took $8.50 a head a day on a ship of 40: one for every 40 aboard, and the first from 40
const SHOP_FROM := 40
const DESK_TRADE_FROM := 80     # a Tour Desk took $2.30 a head a day: worth its steward from about 80 aboard
const BARS_OVER := 2            # no more Bars than this over her Pools, Theatres and Casinos together: a ship of Bars is a rowdy ship
const FINS_FROM := 80           # the second set of Stabilisers is $4,500: for a storm, and a ship with this many aboard to be ill in it
const BARE_SHELVES := 0.5         # half as many customers sent away from an empty shelf as there were people aboard: that is a cruise badly stocked
const STORES_SHORT := 20        # units; the tour calls a hold this close to the list stocked
const HOLD_SLACK := 1.1         # a hold a tenth short is a nuisance; shorter than that is hungry passengers
const BEDS_A_FLIGHT := 32.0     # a flight of stairs for every 32 beds upstairs, and one to begin with
const SMALL_CHANGE := 0.2       # the yard's odds and ends are named only when one costs no more than this share of the till: the rest is for beds
const PAYS_IN := 3.0            # a paint job or an engine overhaul is a bargain when it comes back in this many cruises
const LIVERY_STEP := 0.05       # what each level of Livery adds to demand and to fares
const FUN_ROOMS := ["bar", "pool", "theatre", "casino"]
const YARD := ["lifeboats", "hull", "engines", "hold", "livery", "quarters", "sanitation", "gangway", "stabilisers", "pilot", "tenders"]
const REFIT_LAST := ["sanitation", "gangway", "engines", "livery", "stabilisers", "quarters", "pilot"]      # what is left in the yard once she is built, cheapest good first
const FOLLY_WHY := {
	"barge": "Six points of mood for everybody on the last evening, at $1,200 a time.",
	"orchestra": "Theatres sell a fifth more seats. $150 a day in wages.",
	"taps": "Toilets get dirty a quarter slower, and every visit cheers somebody up by two points.",
	"helipad": "Suite guests skip the gangway, and the shipyard's fitter flies.",
	"funnel": "It does nothing. It is gold.",
}

var on := true                  # false under plain --autotest
var listing := false            # --advice=list: every cruise's report is followed by everything on his list, not only the first
var order: Array = ORDER

var bars_over := BARS_OVER
var carpet_from := CARPET_FROM
var spotter := Callable()       # where a room would go, [cell, door] or []: the test captain has his own ideas (scripts/career_captain.gd)
var said := {}                  # SUGGESTED rule -> the voyage it was first named on
var swaps := {}                 # type -> what Swap.find() found, for the layout in swaps_for
var swaps_for := ""
var cached := {}
var cached_at := -1.0
var spots := {}                 # type -> what scan() found, for the layout in spots_for
var spots_for := ""


func setup(args: PackedStringArray, autotest: bool) -> void:
	on = not autotest or args.has("--advice") or args.has("--career")
	for a in args:
		if a.begins_with("--advice="):      # --advice=cabins,wants,...: another order, for measuring one against another
			on = true
			var named: Array = Array(a.get_slice("=", 1).split(",", false))      # and --advice=-trade leaves a rule out
			order = named.filter(func(id): return ORDER.has(id))
			for id in ORDER:
				if not order.has(id) and not named.has("-" + id):
					order.append(id)
			listing = listing or named.has("list")

		elif a.begins_with("--bars="):      # --bars=N: how many more Bars than other amusements before he stops advising Bars
			bars_over = int(a.get_slice("=", 1))


# ---------------------------------------------------------------- words
static func commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


static func price_text(a: Dictionary) -> String:
	if float(a["price"]) <= 0.0:
		return "nothing to pay"
	return "$%s%s" % [commas(int(a["price"])), " a day" if a.get("daily", false) else ""]


static func say(a: Dictionary) -> String:
	# The whole line. "when funds allow" is said in so many words whenever the till cannot pay.
	if a.is_empty():
		return NOTHING
	return "%s%s: %s, %s%s. %s" % [TITLE, "" if a.get("afford", true) else LATER, str(a["name"]), price_text(a), str(a.get("where", "")), str(a["why"])]


static func door_word(a: Dictionary) -> String:
	# Where a click on the line goes, in a word or two, for the end of the strip.
	var open: String = str(a.get("open", ""))
	if open.begins_with("build:"):
		return "Build"
	if open.begins_with("crew:"):
		return "Purser's Office"
	return {"dock": "Dry Dock", "follies": "Dry Dock", "command": "Dry Dock", "view": "View", "voyage": "Voyage", "stores": "Provisions", "swap": "Show me"}.get(open, "")


static func item(id: String, name: String, price: float, why: String, open: String, act: Array, daily: bool = false) -> Dictionary:
	return {"id": id, "name": name, "price": price, "why": why, "open": open, "do": act, "daily": daily, "afford": true}


static func outlay(a: Dictionary) -> float:
	# What the till must hold for it: the price, or for a swap the price less the refund.
	return float(a.get("net", a["price"]))


static func choose(found: Array, funds: float) -> Dictionary:
	# The first thing on the list if the till can pay for it. If not, the first cheap need further down that it can pay for
	# (JUMPS); and if there is none of those, the first all the same, marked as not yet affordable. `found` is in the Purser's order.
	# What is OPTIONAL is never the thing saved up for, unless there is nothing else.
	if found.is_empty():
		return {}
	var head = null
	for a in found:
		var can: bool = outlay(a) <= funds
		if can and (head == null or JUMPS.has(str(a["id"]))):
			a["afford"] = true
			return a
		if head == null and not OPTIONAL.has(str(a["id"])):
			head = a
	if head == null:
		head = found[0]
	head["afford"] = false
	return head


static func fun_room(short: int, amuses: Dictionary, costs: Dictionary, bars: int = 0, others: int = 0, over: int = BARS_OVER) -> String:
	# The cheapest room that amuses as many as are going without; when none does, the one that amuses most for the money.
	# Not another Bar when she has more Bars than everything else put together (BARS_OVER), unless a Bar is all there is.
	if bars > others + over and amuses.has("bar") and amuses.size() > 1:
		amuses = amuses.duplicate()
		amuses.erase("bar")
	var pick := ""
	for t in FUN_ROOMS:
		if amuses.has(t) and float(amuses[t]) >= short and (pick == "" or float(costs[t]) < float(costs[pick])):
			pick = t
	if pick != "":
		return pick
	for t in FUN_ROOMS:
		if amuses.has(t) and (pick == "" or float(amuses[t]) / float(costs[t]) > float(amuses[pick]) / float(costs[pick])):
			pick = t
	return pick


static func worth_naming(g) -> Array:
	# The rooms he would send her out for when they are bored: open to her, and as much fun on this hull as on another. A Pool
	# on an icebreaker is not: the same steward and nearly the same deck go a great deal further in a Theatre.
	return FUN_ROOMS.filter(func(t): return g.lux.may_build(g, t) and Hulls.fun(g, t) >= 1.0)


static func days_text(d: float) -> String:
	# "a day", "a day and a half", "3 days": to the nearest half, and never less than half of one.
	var halves: int = maxi(1, roundi(d * 2.0))
	if halves <= 3:
		return ["half a day", "a day", "a day and a half"][halves - 1]
	return "%d%s days" % [halves / 2, " and a half" if halves % 2 == 1 else ""]


static func pays_back(cost: float, gain_a_cruise: float) -> float:
	# Cruises until something has paid for itself: a long time, when it gains nothing.
	return 999.0 if gain_a_cruise <= 0.0 else cost / gain_a_cruise


# ---------------------------------------------------------------- the ship, as the Purser reads her
static func aboard(g) -> int:
	# Who will sail next, as the ship and her name stand now.
	return g.bookings()


static func wanted(g) -> int:
	# The tickets that would sell if there were a seat for each: the beds demand fills, lifeboats or no lifeboats.
	return int(round(g.cabin_beds() * g.fill())) + (Suites.booked(g.suite_beds(), g.reputation) if g.suite_beds() > 0 else 0)


static func spare_gangway(g) -> bool:
	# Would a third or a fourth gangway stand idle? They only hurry a crowd along.
	var have: int = g.refit.level("gangway")
	return have > 0 and have < GANG_SAVES.size() and gangway_saves(g, g.ship_size()) < float(GANG_SAVES[have])


static func gangway_saves(g, n: int) -> float:
	# The days of boarding one more gangway would save, with n to come aboard.
	return Gangways.board_days(g, n) - Gangways.board_days(g, n, 1)


static func next_gangway(g, id: String, n: int) -> Dictionary:
	return item(id, Gangways.next_name(g), g.refit.next_cost("gangway"), "%d people take %.1f days to come aboard. With %s it is %.1f." % [n, Gangways.board_days(g, n), "another" if g.refit.level("gangway") > 0 else "two", Gangways.board_days(g, n, 1)], "dock", ["refit", "gangway"])


static func yard_empty(g) -> bool:
	# Nothing left that she has a use for on the Dry Dock's first page: the stars and the follies are what is left to want.
	# Tenders and a Harbour Pilot are for ports: a ship that gets into all of hers without them does not wait for them.
	for up in YARD:
		var idle: bool = (up == "gangway" and spare_gangway(g)) or (up == "tenders" and Ports.misfit(g.stops, g.ship_size(), Seats.reach(g)) == "") or (up == "pilot" and not (Forecast.calls_anywhere(g) and Hulls.pays_berths(g)))
		if not g.refit.is_maxed(up) and not idle:
			return false
	return true


static func came_home_broken(g) -> int:
	# Rooms out of order at the end of the last cruise, from the Gazette's file: the shipyard has mended them since.
	return int(g.gazette.history[-1]["b"]) if g.gazette.on and not g.gazette.history.is_empty() else 0


static func new_hand(g, role: String) -> bool:
	# Somebody of this trade has been taken on since the last cruise: see how they do before asking for one more.
	for c in g.crew:
		if c.role == role and c.trips == 0:
			return true
	return false


static func shop_stop(g) -> String:
	# The first port of call on the route, where Provisions can be opened again. "" on a route that calls nowhere.
	for d in Ports.plan_days(g.stops):
		if str(d["type"]) == "port":
			return str(Ports.get_port(str(d["port"]))["name"])
	return ""


static func staffed_rooms(g) -> int:
	var n := 0
	for r in g.rooms:
		if g.STAFFED.has(r.type):
			n += 1
	return n


static func upper_beds(g) -> int:
	var n := 0
	for r in g.rooms:
		if g.BERTHS.has(r.type) and r.rect.position.y >= g.DECK_OFF:
			n += Seats.beds_of(g, r.type)
	return n


static func reaches(g, type: String, c: Vector2i, d: int) -> bool:
	# Can the door of a room put here be walked to from the gangway?
	return not g.find_path(g.GANGWAY + Vector2i(1, 0), g.entry_for(Rect2i(c, g.DEFS[type]["size"]), d)[0]).is_empty()


static func scan(g, type: String, skip: Dictionary = {}) -> Array:
	# A place for one more room of this kind: [cell, door], or [] when there is no deck left for it. Cabins and Suites
	# go along the rails; anything else wants a clear tile all round, so that it walls nothing in.
	if not g.DEFS.has(type):
		return []
	var size: Vector2i = g.DEFS[type]["size"]
	var decks: Array = [0, g.DECK_OFF] if g.upper_deck and not g.stairs.is_empty() else [0]
	if g.BERTHS.has(type):
		for deck in decks:
			for packed in [true, false]:      # end to end from the stern, as most people lay them; then any gap along the rail that takes one
				for x in range(1, g.hull_w):
					if packed and x % 3 != 2:
						continue
					for side in [[0, 0], [g.GH - size.y, 2]]:
						var c := Vector2i(x, deck + int(side[0]))
						if not skip.has(c) and g.can_place(type, c, int(side[1])) and reaches(g, type, c, int(side[1])):
							return [c, int(side[1])]
	for deck in decks:
		for d in [0, 2]:
			for x in range(3, g.hull_w):
				for y in range(3, g.GH - 3 - size.y):
					var c := Vector2i(x, deck + y)
					if skip.has(c) or not g.can_place(type, c, d):
						continue
					var clear := true
					for yy in range(c.y - 1, c.y + size.y + 1):
						for xx in range(c.x - 1, c.x + size.x + 1):
							var t := Vector2i(xx, yy)
							clear = clear and g.walkable(t) and not g.reserved(t) and not g.walls.has(t)
					if clear and reaches(g, type, c, d):
						return [c, d]
	return []


func spot(g, type: String) -> Array:
	if spotter.is_valid():
		return spotter.call(type)
	# Looking over every square of a full ship of 200 takes long enough to drop frames, and the shelf asks twice a second: once for each layout will do.
	var key := "%d|%d|%s" % [g.layout_rev, g.hull_w, g.upper_deck]
	if key != spots_for:
		spots_for = key
		spots.clear()
	if not spots.has(type):
		spots[type] = scan(g, type)
	return spots[type]


func room(g, id: String, type: String, why: String) -> Dictionary:
	# One more room of this kind, or, when there is no deck left to put it on, the deck.
	if not g.lux.may_build(g, type):
		return {}
	var d: Dictionary = g.DEFS[type]
	if not spot(g, type).is_empty():
		var name: String = str(d["name"])
		return item(id, ("%s %s" % ["an" if name.substr(0, 1) in "AEIOU" else "a", name]) if not name.ends_with("s") else name, float(d["cost"]), why, "build:" + type, ["build", type])
	return more_deck(g, id, str(d["name"]))


func swap(g, id: String, type: String, why: String) -> Dictionary:
	# No deck, and none to be had: what could be pulled down for one (scripts/swap.gd). In port only.
	if g.phase != g.PH_PORT and g.phase != g.PH_REPORT:
		return {}
	var key := "%d|%d|%s|%s" % [g.layout_rev, g.hull_w, g.upper_deck, g.rooms.size()]
	if key != swaps_for:
		swaps_for = key
		swaps.clear()
	if not swaps.has(type):
		swaps[type] = Swap.find(g, type)
	var s: Dictionary = swaps[type]
	if s.is_empty():
		return {}
	var a: Dictionary = item(id, "a " + str(g.DEFS[type]["name"]), float(s["cost"]), why, "swap", ["swap", s])
	a["where"] = ", where %s stands" % Swap.whereabouts(g, s["room"])
	a["net"] = Swap.to_pay(s)      # what the till must find: the old one's refund goes towards it
	return a


func room_or_swap(g, id: String, type: String, why: String) -> Dictionary:
	var a: Dictionary = room(g, id, type, why)
	return a if not a.is_empty() else swap(g, id, type, why)


func more_deck(g, id: String, what_for: String) -> Dictionary:
	# No deck left: a longer hull first (no stairs to climb), then a second deck, then the last of the hull.
	var why: String = "There is no clear deck left for %s %s." % ["another" if what_for != "Toilets" else "more", what_for]
	if g.refit.level("hull") == 0:
		return item(id, "a Hull Extension", g.refit.next_cost("hull"), why + " Seven more squares of it.", "dock", ["refit", "hull"])
	if not g.upper_deck and Hulls.can(g, "second_deck"):
		return item(id, "an upper deck", g.UPPER_COST, why + " A second deck doubles it, and wants stairs.", "view", ["deck"])
	if g.upper_deck and g.stairs.is_empty():
		return item(id, "Stairs", g.STAIR_COST, "The upper deck has no way up.", "build:stairs", ["stairs"])
	if not g.refit.is_maxed("hull"):
		return item(id, "a Hull Extension", g.refit.next_cost("hull"), why + " The yard has one more length of hull.", "dock", ["refit", "hull"])
	return {}


func tenders_for(g, size: int, why: String) -> Dictionary:
	# If a ship carrying `size` could not get into a port on the route, and Tenders would get her in: the Tenders.
	var id: String = Ports.misfit(g.stops, size, Seats.reach(g))
	if id == "" or g.refit.is_maxed("tenders"):
		return {}
	var port: Dictionary = Ports.get_port(id)
	if size - int(port["max_beds"]) > int(g.refit.value_at("tenders", g.refit.max_level("tenders"))):
		return {}      # no boat the yard sells would do it: the route wants changing, which is not a purchase
	return item("port", "Tenders", g.refit.next_cost("tenders"), why % [str(port["name"]), int(port["max_beds"])], "dock", ["refit", "tenders"])


# ---------------------------------------------------------------- the rules: each answers {} or one thing to buy
func rule(g, id: String) -> Dictionary:
	match id:
		"steward":
			var rooms: int = staffed_rooms(g)
			var have: int = g.count_crew("steward")
			if have < rooms:
				return item(id, "a steward", float(g.WAGE["steward"]), "%d rooms want one and there %s %d: the rest stay shut." % [rooms, "is" if have == 1 else "are", have], "crew:steward", ["hire", "steward"], true)
		"relief":
			var rooms: int = staffed_rooms(g)
			var have: int = g.count_crew("steward")
			var spares: int = int(rooms / float(ROOMS_A_SPARE))
			if g.ship_size() >= RELIEF_FROM and have >= rooms and have < rooms + spares:
				return item(id, "a relief steward", float(g.WAGE["steward"]), "%d rooms, %d stewards, and all of them sleep. She wants %d to spare, or a room shuts every time one lies down." % [rooms, have, spares], "crew:steward", ["hire", "steward"], true)
		"engineer":
			if not g.wear_on:
				return {}
			var worn: int = Engineering.count_worn(g.rooms)
			var have: int = g.count_crew("engineer")
			if have == 0 and worn > 0:
				return item(id, "an engineer", float(g.WAGE["engineer"]), "%s wearing out and nobody aboard can mend %s. The shipyard charges $%d a room." % ["One room is" if worn == 1 else "%d rooms are" % worn, "it" if worn == 1 else "them", int(Engineering.YARD_FEE)], "crew:engineer", ["hire", "engineer"], true)
			if have > 0 and worn >= WORN_FOR_MORE * have and have < ceili(g.ship_size() / Hulls.engineer_beds(g, BEDS_AN_ENGINEER)):
				return item(id, "another engineer", float(g.WAGE["engineer"]), "%d rooms are rattling and %d cannot keep up with a ship of %d." % [worn, have, g.ship_size()], "crew:engineer", ["hire", "engineer"], true)
			var broken: int = came_home_broken(g)
			if have > 0 and broken >= BROKEN_HOME and not new_hand(g, "engineer") and have < ceili(g.ship_size() / Hulls.engineer_beds(g, BEDS_AT_MOST)):
				return item(id, "another engineer", float(g.WAGE["engineer"]), "%d rooms came home out of order last cruise. %s." % [broken, "One engineer cannot be everywhere" if have == 1 else "%d engineers cannot be everywhere" % have], "crew:engineer", ["hire", "engineer"], true)
		"stairs":
			if not g.upper_deck:
				return {}
			var flights: int = g.stairs.size() / 2
			if flights == 0:
				return item(id, "Stairs", g.STAIR_COST, "The upper deck has no way up.", "build:stairs", ["stairs"])
			if flights < 1 + int(upper_beds(g) / BEDS_A_FLIGHT):
				return item(id, "more Stairs", g.STAIR_COST, "%d beds upstairs and %s: the queue for it is a complaint." % [upper_beds(g), "one way up" if flights == 1 else "%d ways up" % flights], "build:stairs", ["stairs"])
		"lifeboats":
			var beds: int = g.total_beds()
			var seats: int = g.pax_limit()
			if beds > seats and not g.refit.is_maxed("lifeboats") and wanted(g) > seats:
				var next: int = int(g.refit.value_at("lifeboats", g.refit.level("lifeboats") + 1))
				var ahead: Dictionary = tenders_for(g, mini(beds, next), "With seats for all her beds she is too big for %s, which takes %d alongside.")
				if not ahead.is_empty():
					return ahead
				var empty: int = mini(beds, wanted(g)) - seats
				return item(id, "Lifeboats", g.refit.next_cost("lifeboats"), "%d beds and %d lifeboat seats: there is custom for %d, and %s turned away." % [beds, seats, seats + empty, "one is" if empty == 1 else "%d are" % empty], "dock", ["refit", "lifeboats"])
		"port":
			return tenders_for(g, g.ship_size(), "%s takes ships carrying up to %d, and she will not sail the route as planned.")
		"stores":
			# The shelves ran out last cruise, the shopping list has learned from it (tune_recommendation() in game.gd), and the hold is not yet filled to match.
			if g.last_missed < maxi(5, int(BARE_SHELVES * maxi(1, g.v_n))) or (g.phase != g.PH_PORT and g.phase != g.PH_REPORT):
				return {}
			var days: int = Ports.plan_days(g.stops).size()
			var want_in: int = int(Provisions.recommended(aboard(g), days)["total"])
			if want_in > g.prov.capacity * HOLD_SLACK:      # it is the hold that is short, not the shopping: a bigger one, or two trips to the shops
				if not g.refit.is_maxed("hold"):
					return rule(g, "hold")
				var ashore: String = shop_stop(g)
				if ashore == "" or g.phase != g.PH_REPORT:      # said on the report, and then the strip goes on to what money can mend
					return {}
				return item(id, "a second trip to the shops", float(g.prov.autofill_plan(aboard(g), days, "decent", Ports.HOME, 1e9)["cost"]), "%d customers found the shelves bare. The hold takes %s and she wants %s: fill it now, and again at %s." % [g.last_missed, commas(g.prov.capacity), commas(want_in), ashore], "stores", ["stores"])
			var plan: Dictionary = g.prov.autofill_plan(aboard(g), days, "decent", Ports.HOME, 1e9)
			if int(plan["total"]) > STORES_SHORT:
				return item(id, "stores for the hold", float(plan["cost"]), "%d customers found the shelves bare last cruise. The shopping list has been put right since." % g.last_missed, "stores", ["stores"])
		"theatre":
			var n: int = aboard(g)
			var houses: int = g.count_rooms("theatre")
			if n >= THEATRE_FROM and houses < (2 if n >= THEATRES_FROM else 1):
				return room_or_swap(g, id, "theatre", "%d aboard and %s. It amuses more people than any four Bars, and quietly." % [n, "no Theatre" if houses == 0 else "one Theatre"])
		"wants":
			return want(g)
		"checkin":
			var n: int = aboard(g)
			if n >= DESK_FROM and g.count_rooms("checkin") < 2:
				return room(g, id, "checkin", "One desk for %d: that is %s of queueing, and they are cross when they get there." % [n, days_text(n * float(g.DEFS["checkin"]["time"]) * g.refit.value("board_gap_mult") / g.DAY_LEN)])
		"hold":
			var days: int = Ports.plan_days(g.stops).size()
			var need: int = int(Provisions.recommended(aboard(g), days)["total"])
			if need > g.prov.capacity * HOLD_SLACK and not g.refit.is_maxed("hold"):
				return item(id, "a Bigger Hold", g.refit.next_cost("hold"), "%d aboard want %s units laid in for %d days, and the hold takes %s." % [aboard(g), commas(need), days, commas(g.prov.capacity)], "dock", ["refit", "hold"])
		"cleaner":
			var have: int = g.count_crew("cleaner")
			if have < ceili(g.ship_size() / BEDS_A_CLEANER):
				return item(id, "a cleaner" if have == 0 else "another cleaner", float(g.WAGE["cleaner"]), "%s for a ship of %d. The Toilets will tell on you." % ["No cleaner" if have == 0 else ("One cleaner" if have == 1 else "%d cleaners" % have), g.ship_size()], "crew:cleaner", ["hire", "cleaner"], true)
		"officer":
			if g.rowdy_on and g.count_crew("officer") == 0 and g.last_rowdy > 0:
				return item(id, "a Master-at-Arms", float(g.WAGE["officer"]), "%s turned rowdy last cruise, and nobody saw them to bed." % ["One passenger" if g.last_rowdy == 1 else "%d passengers" % g.last_rowdy], "crew:officer", ["hire", "officer"], true)
			var officers: int = g.count_crew("officer")
			if g.rowdy_on and officers > 0 and g.v_rowdy - g.v_escorted >= LEFT_SINGING and not new_hand(g, "officer") and officers < ceili(g.ship_size() / BEDS_AN_OFFICER):
				return item(id, "another Master-at-Arms", float(g.WAGE["officer"]), "%d passengers turned rowdy last cruise, and %d were seen to bed. The rest sang." % [g.v_rowdy, g.v_escorted], "crew:officer", ["hire", "officer"], true)
		"sickbay":
			if g.sick_on and g.count_rooms("sickbay") == 0 and g.v_ill >= Sickbay.OUTBREAK:
				return room(g, id, "sickbay", "%d were taken ill last cruise, and went to bed with it for want of a nurse." % g.v_ill)
		"corridor":
			var size: int = g.ship_size()
			var laid: int = g.carpets.size()
			if size >= carpet_from and laid < int(CARPET_SHORT * size):
				return item(id, "Corridors", (size - laid) * g.CARPET_COST, "%s of carpet on a ship of %d. People walk a third faster on it, and arrive less cross." % ["Not a square" if laid == 0 else "One square" if laid == 1 else "%d squares" % laid, size], "build:carpet", ["carpet", size - laid])
		"weather":
			# Rough water on the board for the coming cruise, and fins to be had: a queasy cruise costs most in the bookings after it.
			var w = g.weather
			var first: bool = g.refit.level("stabilisers") == 0
			if g.phase == g.PH_PORT and not Hulls.sea_legs(g) and w.posted(g) and w.outlook(g) > w.CALM and not g.refit.is_maxed("stabilisers") and (first or (w.outlook(g) == w.STORM and aboard(g) >= FINS_FROM)):
				return item(id, "Stabilisers", g.refit.next_cost("stabilisers"), "%s is forecast for the coming cruise. %s." % ["A storm" if w.outlook(g) == w.STORM else "A chop", g.refit.text_at("stabilisers", g.refit.level("stabilisers") + 1)], "dock", ["refit", "stabilisers"])
		"gangway":
			# A crowd comes aboard no faster than the gangways let it, however many Check-ins there are (scripts/gangways.gd).
			# The second pays for itself. A third and a fourth buy time and no money, so they wait with the yard's odds and ends.
			var n: int = aboard(g)
			if g.refit.level("gangway") == 0 and gangway_saves(g, n) >= float(GANG_SAVES[0]):
				return next_gangway(g, id, n)
		"week":
			return week(g)
		"waters":
			return waters(g)
		"command":
			# The last thing there is to want, and nobody has to want it.
			if not g.hall.ready(g) or not yard_empty(g):
				return {}
			return item(id, "a new command", g.hall.PRICE, "Optional: she retires to the Hall, and everything aboard and all but $20,000 stays with her.", "command", ["command"])
		"minded":
			return minded(g)
		"bargain":
			# The two Dry Dock upgrades whose worth is a sum: they are named as soon as they would come back in three cruises.
			var n: int = aboard(g)
			var days: int = Ports.plan_days(g.stops).size()
			if not g.refit.is_maxed("livery"):
				var gain: float = LIVERY_STEP * n * g.quote_ticket()
				if pays_back(g.refit.next_cost("livery"), gain) <= PAYS_IN:
					return item(id, "Livery & Brochure", g.refit.next_cost("livery"), "5%% on demand and on every fare: about $%s a cruise with %d aboard." % [commas(int(gain)), n], "dock", ["refit", "livery"])
			if not g.refit.is_maxed("engines"):
				var now: float = g.refit.value("fuel_mult")
				var saved: float = g.FUEL_PER_BED * Hulls.num(g, "fuel") * (Engineering.fuel_mult(g.count_crew("engineer")) if g.wear_on else 1.0) * g.total_beds() * days * (now - g.refit.value_at("engines", g.refit.level("engines") + 1))
				if pays_back(g.refit.next_cost("engines"), saved) <= PAYS_IN:
					return item(id, "an Engine Overhaul", g.refit.next_cost("engines"), "About $%s a cruise off the fuel for %d beds." % [commas(int(saved)), g.total_beds()], "dock", ["refit", "engines"])
		"trade":
			# Rooms nobody queues for and nobody misses, which take money all the same: the forecast does not call a ship short of them.
			var n: int = aboard(g)
			var shops: int = int(Forecast.ship_has(g)["shop"])
			if n >= SHOP_FROM and shops < int(n / HEADS_A_SHOP):
				var a: Dictionary = room(g, id, "shop", ("%d aboard and nowhere to buy a fridge magnet. A shop takes about $8 a head a day." % n) if shops == 0 else ("%d aboard and %s. A shop takes about $8 a head a day." % [n, "one shop" if shops == 1 else "%d shops" % shops]))
				if not a.is_empty():
					return a
			if n >= DESK_TRADE_FROM and g.count_rooms("desk") == 0 and Forecast.calls_anywhere(g):
				return room(g, id, "desk", "%d aboard, a port on the route and nobody selling trips ashore." % n)
		"cabins":
			var beds: int = g.total_beds()
			var seats: int = g.pax_limit()
			if beds > seats or (beds >= seats and g.refit.is_maxed("lifeboats")) or g.cabin_beds() == 0:
				return {}      # beds nobody may sell already: more would be a kindness to the mice
			if g.fill() < FULL:
				return {}
			var more: int = Seats.beds_of(g, "cabins")
			if beds + more > seats:      # every seat is spoken for: the seats first, or the new beds sail empty
				if g.refit.is_maxed("lifeboats"):
					return {}
				var next: int = int(g.refit.value_at("lifeboats", g.refit.level("lifeboats") + 1))
				var first: Dictionary = tenders_for(g, mini(beds + more, next), "More seats and more beds and she is too big for %s, which takes %d alongside.")
				return first if not first.is_empty() else item("lifeboats", "Lifeboats", g.refit.next_cost("lifeboats"), "%d beds, %d lifeboat seats, and custom for more of both. Seats first: a bed without one sails empty." % [beds, seats], "dock", ["refit", "lifeboats"])
			var ahead: Dictionary = tenders_for(g, beds + more, "Four more beds and she is too big for %s, which takes %d alongside.")
			if not ahead.is_empty():
				return ahead
			var sold: int = wanted(g)
			return room(g, id, "cabins", ("Every one of her %d beds is booked. There is custom for more." % beds) if sold >= beds else ("%d of her %d beds are booked. There is custom for more." % [sold, beds]))
		"rank":
			if mini(g.ship_size(), aboard(g)) < LUXURY_FROM:      # big enough, and with people in her
				return {}
			for type in Luxury.TYPES:
				if Luxury.RANK.has(type) and g.lux.may_build(g, type) and g.count_rooms(type) == 0:
					var why: String = "A %s may have one. On a ship of %d it %s." % [g.career.rank_name_at(int(Luxury.RANK[type])), g.ship_size(), "calms the cross and comes back in a few cruises" if type == Luxury.SPA else "takes $1,500 a cruise, and more with Suites aboard"]
					var a: Dictionary = room(g, id, type, why)
					if not a.is_empty():
						return a
		"refit":
			var odds: Array = REFIT_LAST.duplicate()
			if g.refit.level("gangway") > 0:      # the dear ones last
				odds.erase("gangway")
				odds.append("gangway")
			for up in odds:
				if g.refit.is_maxed(up) or (up == "gangway" and spare_gangway(g)) or (up == "pilot" and not (Forecast.calls_anywhere(g) and Hulls.pays_berths(g))) or (g.refit.next_cost(up) > SMALL_CHANGE * g.money and not g.refit.is_maxed("lifeboats")):      # once she has every seat there is nothing dearer to save for
					continue
				if up == "gangway" and g.ship_size() > Gangways.SMALL:
					return next_gangway(g, id, g.ship_size())
				return item(id, Gangways.next_name(g) if up == "gangway" else str(g.refit.get_upgrade(up)["name"]), g.refit.next_cost(up), "%s." % g.refit.text_at(up, g.refit.level(up) + 1), "dock", ["refit", up])
		"star":
			if not g.gazette.on or g.gazette.stars >= g.gazette.TOP or not yard_empty(g):
				return {}
			var level: int = g.gazette.stars + 1
			var nth: String = str(g.gazette.NTH[level])
			var spa: bool = g.count_rooms("spa") > 0
			var table: bool = g.count_rooms("table") > 0
			var types: Array = []
			if level == 4 and not spa and not table:
				types = ["spa", "table"]
			elif level == g.gazette.TOP:
				types = (["spa"] if not spa else []) + (["table"] if not table else []) + (["suite"] if g.count_rooms("suite") == 0 else [])
			for type in types:
				# A Suite sooner than this did not pay for itself (README). No deck for it: something may make way, or a Cabin Block could.
				# On a hull that takes no second deck the same goes for a Spa or a Captain's Table.
				var why: String = "The Gazette's %s star wants one%s." % [nth, ", and its guests pay two and a half fares" if type == "suite" else ""]
				var a: Dictionary = room_or_swap(g, id, type, why) if type == "suite" or not Hulls.can(g, "second_deck") else room(g, id, type, why)
				if a.is_empty() and type == "suite" and not hushed(g, "suites"):
					a = by_hand(g)
				if not a.is_empty():
					return a
		"folly":
			if not g.follies.on or not yard_empty(g):
				return {}
			var best := {}
			for f in g.follies.LIST:
				var fid: String = str(f["id"])
				if g.follies.has(fid) or g.gazette.stars < int(f["stars"]):
					continue      # fitted, or the Gazette has not given her the stars for it
				if fid == "orchestra" and g.count_rooms("theatre") == 0:
					continue
				if fid == "helipad" and g.count_rooms("suite") == 0:
					continue
				if best.is_empty() or float(f["cost"]) < float(best["cost"]):
					best = f
			if not best.is_empty():
				return item(id, ("a %s" % str(best["name"])) if not str(best["name"]).ends_with("s") else str(best["name"]), float(best["cost"]), str(FOLLY_WHY.get(str(best["id"]), "")), "follies", ["folly", str(best["id"])])
	return {}


func want(g, only: String = "") -> Dictionary:
	# What the forecast says she is short of for her headcount, first to last; or of one thing only.
	# Short of several, the one that cost most mood last cruise comes first, so that this and what the Gazette minded agree.
	var w: Dictionary = Forecast.wants(g, aboard(g))
	var short: Array = w["short"].duplicate()
	short.sort_custom(func(a, b): return [-g.minded.points_for(str(a[0])), w["short"].find(a)] < [-g.minded.points_for(str(b[0])), w["short"].find(b)])
	for s in short:
		var key: String = str(s[0])
		if only != "" and key != only:
			continue
		var why: String = "%s %d of %d for %d aboard." % [str(Forecast.WANT_NAMES[key][1]).substr(0, 1).to_upper() + str(Forecast.WANT_NAMES[key][1]).substr(1), int(s[1]), int(s[2]), int(w["n"])]
		var type: String = key
		if key == "fun":
			var amuses := {}
			var costs := {}
			for t in worth_naming(g):
				amuses[t] = Forecast.amuses(g, t)
				costs[t] = float(g.DEFS[t]["cost"])
			type = fun_room(int(s[2]) - int(s[1]), amuses, costs, g.count_rooms("bar"), g.count_rooms("pool") + g.count_rooms("theatre") + g.count_rooms("casino"), bars_over)
			why = "There is enough to do for %d of the %d aboard. Bored passengers write letters." % [int(s[1]), int(w["n"])]
		var a: Dictionary = room(g, "wants", type, why)
		if a.is_empty() and key == "fun":      # no deck for that one: whatever amuses somebody and does fit
			for t in FUN_ROOMS:
				if a.is_empty() and t != type and g.lux.may_build(g, t):
					a = room(g, "wants", t, why)
		if not a.is_empty():
			return a
	return {}


static func most_seats(g) -> int:
	# The seats she would have with every lifeboat the yard will hang on this hull.
	return int(g.refit.value_at("lifeboats", g.refit.max_level("lifeboats")))


func waters(g) -> Dictionary:
	# A hull that does not sell in the waters she is planned for (scripts/hulls.gd): the cheapest port that suits her better,
	# where her berths are free if there is a choice. Never said of a hull that sells the same everywhere.
	if g.phase != g.PH_PORT and g.phase != g.PH_REPORT or Hulls.draw(g) >= 1.0:
		return {}
	var cool: String = Hulls.text(g, "cool_region")
	var pick := {}
	for p in Ports.PORTS:
		var pid: String = str(p["id"])
		if pid == Ports.HOME or str(p["region"]) == cool or Ports.validate([pid], g.unlocked + [pid], g.ship_size(), Seats.reach(g)) != "":
			continue
		var cost: float = 0.0 if g.unlocked.has(pid) else float(p["unlock"])
		var score: float = cost + 5.0 * Ports.berth_fee(pid, g.ship_size(), Seats.reach(g), Hulls.text(g, "free_region"))
		if pick.is_empty() or score < float(pick["score"]):
			pick = {"id": pid, "name": str(p["name"]), "cost": cost, "score": score, "days": Ports.plan_days([pid]).size()}
	if pick.is_empty() or g.money < float(pick["cost"]) + float(g.prov.autofill_plan(aboard(g), int(pick["days"]), "decent", Ports.HOME, 1e9)["cost"]):
		return {}
	return item("waters", "%s to %s" % ["berthing rights" if float(pick["cost"]) > 0.0 else "a cruise", str(pick["name"])], float(pick["cost"]), "The %s draws up to a quarter fewer bookings for the %s. %s suits her." % [Hulls.title(g.hull), cool, str(pick["name"])], "voyage", ["route", str(pick["id"])])


func week(g) -> Dictionary:
	# The cheapest port that takes her and makes a week of it, berthing rights included. Named once the ship is fit for a week
	# (a long cruise on a ship short of stewards is only a longer complaint), and only when the till can lay in the stores too.
	if g.phase != g.PH_PORT and g.phase != g.PH_REPORT:
		return {}
	var n: int = aboard(g)
	var most: int = most_seats(g)      # a hull that stops at 110 seats is as big as she will ever be at 110
	if n < mini(WEEK_FROM, int(0.9 * most)) or Ports.plan_days(g.stops).size() >= SHORT_TRIP or g.count_rooms("theatre") < (2 if most >= THEATRES_FROM else 1) or g.count_crew("steward") < staffed_rooms(g) + int(staffed_rooms(g) / float(ROOMS_A_SPARE)):
		return {}
	var pick := {}
	for p in Ports.PORTS:
		var pid: String = str(p["id"])
		if pid == Ports.HOME or Hulls.draw_of(g.hull, [pid]) < 1.0:
			continue
		var cost: float = 0.0 if g.unlocked.has(pid) else float(p["unlock"])
		if (pick.is_empty() or cost < float(pick["cost"])) and Ports.plan_days([pid]).size() >= WEEK and Ports.validate([pid], g.unlocked + [pid], g.ship_size(), Seats.reach(g)) == "":
			pick = {"id": pid, "name": str(p["name"]), "cost": cost, "days": Ports.plan_days([pid]).size()}
	if pick.is_empty() or g.money < float(pick["cost"]) + float(g.prov.autofill_plan(n, int(pick["days"]), "decent", Ports.HOME, 1e9)["cost"]):
		return {}
	return item("week", "%s to %s" % ["berthing rights" if float(pick["cost"]) > 0.0 else "a week", str(pick["name"])], float(pick["cost"]), "%d days there and back, where her route now is %d. A ship this well run is worth a longer holiday." % [int(pick["days"]), Ports.plan_days(g.stops).size()], "voyage", ["route", str(pick["id"])])


func by_hand(g) -> Dictionary:
	# The rails are full of Cabins. Which of them comes down is the captain's to say, and he only says that it would do.
	if (g.phase != g.PH_PORT and g.phase != g.PH_REPORT) or g.count_rooms("cabins") < 2 or g.DEFS["suite"]["size"] != g.DEFS["cabins"]["size"]:
		return {}
	return item("suites", "a Suite", float(g.DEFS["suite"]["cost"]), "It fits where a Cabin Block stands, and there is nowhere else. Which one comes down he leaves to you.", "build:bulldoze", ["pull", "suite"])


func minded(g) -> Dictionary:
	# Nothing left on his own list, and not yet five stars: the first of the three things the Gazette minded that money would mend.
	# One purchase, then sail her and see.
	var m = g.minded
	if not g.gazette.on or g.gazette.stars >= g.gazette.TOP or m.heads == 0 or m.rooms_then != g.rooms.size() or m.crew_then != g.crew.size():
		return {}
	for i in mini(m.NAMED, m.tops.size()):
		var a: Dictionary = m.cure(g, m.tops[i][0])
		if not a.is_empty() and not ["steward", "relief", "wants", "theatre"].has(str(a["id"])):
			a = a.duplicate()
			a["id"] = "minded"
			a["why"] = "The Gazette minded %s: %s." % [m.THE[m.tops[i][0]], m.points_text(m.tops[i][1])]
			return a
	return {}


func hushed(g, id: String) -> bool:
	# A suggestion that has been made on two homecomings, and not taken, rests for five.
	if not SUGGESTED.has(id) or not said.has(id):
		return false
	var since: int = g.voyage - int(said[id])
	if since >= SAID_FOR + QUIET_FOR or since < 0:
		said.erase(id)
		return false
	return since >= SAID_FOR


func order_for(g) -> Array:
	# The order he goes down for this hull. One that takes no second deck fills up with cabins and stays full, so there the
	# Spa and the Captain's Table have their places before any more beds do: they are what a fourth star wants, and careers
	# that left them until afterwards never found the room.
	if Hulls.can(g, "second_deck") or not order.has("rank") or not order.has("cabins"):
		return order
	var out: Array = order.duplicate()
	out.erase("rank")
	out.insert(out.find("cabins"), "rank")
	return out


func candidates(g) -> Array:
	var found: Array = []
	for id in order_for(g):
		var a: Dictionary = {} if hushed(g, id) else rule(g, id)
		if not a.is_empty() and not found.any(func(b): return b["id"] == a["id"] and b["name"] == a["name"]):
			found.append(a)
	return found


func best(g, funds: float = -1e9) -> Dictionary:
	# The one thing to buy next, or {} when nothing wants buying. `funds` is what there is to spend: the till, unless the caller keeps some back.
	if not on or g.total_beds() == 0:
		return {}
	if funds <= -1e9:
		funds = g.money
	# choose() takes the first thing that can be paid for, so when that is the first thing on the list there is no need for the rest.
	for id in order_for(g):
		var a: Dictionary = {} if hushed(g, id) else rule(g, id)
		if not a.is_empty():
			if outlay(a) <= funds:
				return named(g, choose([a], funds))
			break
	return named(g, choose(candidates(g), funds))


func named(g, a: Dictionary) -> Dictionary:
	if not a.is_empty() and a["afford"] and SUGGESTED.has(str(a["id"])) and not said.has(str(a["id"])):
		said[str(a["id"])] = g.voyage
	return a


func words(g, a: Dictionary) -> String:
	# The line for `a`, and what he says with nothing to name: nothing at all, or that what she is short of has nowhere to go.
	if a.is_empty():
		var short: Array = Forecast.wants(g, aboard(g))["short"]
		if not short.is_empty():
			return FULL_UP % str(Forecast.WANT_NAMES[str(short[0][0])][1]).trim_suffix(" for")
		if g.gazette.on and g.gazette.stars < g.gazette.TOP:      # below five stars there is always something
			var m = g.minded
			if m.heads == 0:
				return UNREAD
			if m.tops.is_empty():
				return CONTENT
			var top: Array = m.tops[0]
			if m.rooms_then != g.rooms.size() or m.crew_then != g.crew.size():
				return WAIT_SEE % [m.THE[top[0]], m.points_text(top[1])]
			return MINDED % [m.THE[top[0]], m.points_text(top[1]), m.remedy(g, top[0])["text"]]
	return say(a)


func line(g) -> String:
	# For the report and the Cruise shelf. "" when the Purser is not aboard, or there is no ship to advise on yet.
	if not on or g.total_beds() == 0:
		return ""
	return words(g, best(g))


func list(g) -> String:
	# Everything he would name, in his order: for the test log.
	var out := ""
	for a in candidates(g):
		a["afford"] = outlay(a) <= g.money
		out += "   ADVICE %-10s %s%s [%s]\n" % [str(a["id"]), say(a).trim_prefix(TITLE).trim_prefix(LATER).trim_prefix(": "), "" if a["afford"] else " (not yet)", str(a["open"])]
	return out + "   ADVICE LINE %s" % line(g)


func current(g, now: float) -> Dictionary:
	# The same, looked up no more than twice a second: the shelf asks every frame.
	if cached_at < 0.0 or absf(now - cached_at) > 0.5:
		cached_at = now
		var a: Dictionary = best(g)
		cached = {"a": a, "text": words(g, a) if on and g.total_beds() > 0 else ""}
	return cached


# ---------------------------------------------------------------- the click
func go(g, a: Dictionary) -> void:
	# Opens whatever sells it. From the report that means going back to port first.
	if a.is_empty():
		return
	if g.phase == g.PH_REPORT:
		if g.game_over:
			return
		g.next_cruise()
		if g.modal_open():      # the post has brought a commission, and it has opened itself: one thing at a time
			return
	var open: String = str(a.get("open", ""))
	g.menu.set_open("")
	g.office.visible = false
	if SUGGESTED.has(str(a.get("id", ""))):
		said[str(a["id"])] = g.voyage - SAID_FOR      # he has made his point: taken or not, he says no more about it for a while
	if open == "swap":
		g.swap_panel.show_swap(a["do"][1])
	elif open == "dock" or open == "follies" or open == "command":
		g.open_refit()
		if g.refit_panel.visible:
			g.refit_panel.show_page(["dock", "follies", "command"].find(open))
	elif open.begins_with("build:"):
		g.menu.set_open("build")
		g.tool = ""
		if g.DEFS.has(open.substr(6)):      # the deck with room for it comes into view first
			var where: Array = scan(g, open.substr(6))
			if not where.is_empty():
				g.show_deck(g.deck_of(where[0]))
		g.select_tool(open.substr(6))
	elif open.begins_with("crew:"):
		g.office.job = open.substr(5)
		g.office.tab = "hire"
		g.office.toggle()
	elif open == "view":
		g.menu.set_open("view")
	elif open == "stores":
		g.open_provisions()
	elif open == "voyage":
		g.open_planner()
		if str(a["do"][0]) == "route":
			g.planner.select_port(str(a["do"][1]))
	cached_at = -1.0
