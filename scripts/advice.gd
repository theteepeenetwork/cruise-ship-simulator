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

const Forecast = preload("res://scripts/forecast.gd")
const Ports = preload("res://scripts/ports.gd")
const Seats = preload("res://scripts/seats.gd")
const Suites = preload("res://scripts/suites.gd")
const Engineering = preload("res://scripts/engineering.gd")
const Order = preload("res://scripts/order.gd")
const Sickbay = preload("res://scripts/sickbay.gd")
const Provisions = preload("res://scripts/provisions.gd")
const Luxury = preload("res://scripts/luxury.gd")

const TITLE := "Purser's advice"
const LATER := ", when funds allow"
const NOTHING := "Purser's advice: nothing wants buying. He has checked twice, and is as surprised as you are."

# What the Purser looks at, first to last.
const ORDER := ["steward", "engineer", "stairs", "lifeboats", "port", "wants", "checkin", "hold", "cleaner", "officer", "sickbay", "weather",
	"bargain", "trade", "cabins", "rank", "refit", "star", "folly"]

# What may be bought while the till saves up for something dearer further up the list: the cheap things a ship is short of.
# More beds, the luxuries and the yard's odds and ends wait their turn.
const JUMPS := ["steward", "engineer", "stairs", "wants", "checkin", "hold", "cleaner", "officer", "sickbay", "weather", "bargain", "trade"]

# What he does not save up for: named when the till can pay, passed over when it cannot, so that a shop never keeps beds waiting.
const OPTIONAL := ["weather", "bargain", "trade", "refit"]

const FULL := 0.9               # with nine beds in ten booked there is custom for more
const DESK_FROM := 25           # one Check-in for 40 cost five points of rating and $1,400 a cruise, and eight points for 72: a second from 25 aboard
const BEDS_A_CLEANER := 20.0    # the test ships that stay clean have a cleaner for every 18 to 20 beds
const BEDS_AN_ENGINEER := 70.0  # one engineer keeps up with about sixty beds, and falls behind past seventy
const WORN_FOR_MORE := 3        # a second engineer is for a ship where the first has this many rooms rattling
const LUXURY_FROM := 60         # a Spa does not come back on 40 beds and comes back in three cruises on 72
const HEADS_A_SHOP := 40       # a Gift Shop took $8.50 a head a day on a ship of 40: one for every 40 aboard, and the first from 40
const SHOP_FROM := 40
const DESK_TRADE_FROM := 80     # a Tour Desk took $2.30 a head a day: worth its steward from about 80 aboard
const BARS_OVER := 2            # no more Bars than this over her Pools, Theatres and Casinos together: a ship of Bars is a rowdy ship
const FINS_FROM := 80           # the second set of Stabilisers is $4,500: for a storm, and a ship with this many aboard to be ill in it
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
	"orchestra": "Each Theatre amuses a fifth more people. $150 a day in wages.",
	"taps": "Toilets get dirty a quarter slower. Nobody likes to make a mess of gold.",
	"helipad": "Suite guests skip the gangway, and the shipyard's fitter flies.",
	"funnel": "It does nothing. It is gold.",
}

var on := true                  # false under plain --autotest
var order: Array = ORDER
var bars_over := BARS_OVER
var spotter := Callable()       # where a room would go, [cell, door] or []: the test captain has his own ideas (scripts/career_captain.gd)
var cached := {}
var cached_at := -1.0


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
	return "$%s%s" % [commas(int(a["price"])), " a day" if a.get("daily", false) else ""]


static func say(a: Dictionary) -> String:
	# The whole line. "when funds allow" is said in so many words whenever the till cannot pay.
	if a.is_empty():
		return NOTHING
	return "%s%s: %s, %s. %s" % [TITLE, "" if a.get("afford", true) else LATER, str(a["name"]), price_text(a), str(a["why"])]


static func door_word(a: Dictionary) -> String:
	# Where a click on the line goes, in a word or two, for the end of the strip.
	var open: String = str(a.get("open", ""))
	if open.begins_with("build:"):
		return "Build"
	if open.begins_with("crew:"):
		return "Purser's Office"
	return {"dock": "Dry Dock", "follies": "Dry Dock", "view": "View", "voyage": "Voyage"}.get(open, "")


static func item(id: String, name: String, price: float, why: String, open: String, act: Array, daily: bool = false) -> Dictionary:
	return {"id": id, "name": name, "price": price, "why": why, "open": open, "do": act, "daily": daily, "afford": true}


static func choose(found: Array, funds: float) -> Dictionary:
	# The first thing on the list if the till can pay for it. If not, the first cheap need further down that it can pay for
	# (JUMPS); and if there is none of those, the first all the same, marked as not yet affordable. `found` is in the Purser's order.
	# What is OPTIONAL is never the thing saved up for, unless there is nothing else.
	if found.is_empty():
		return {}
	var head = null
	for a in found:
		var can: bool = float(a["price"]) <= funds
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


static func yard_empty(g) -> bool:
	# Nothing left to buy on the Dry Dock's first page: the stars and the follies are what is left to want.
	for up in YARD:
		if not g.refit.is_maxed(up):
			return false
	return true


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


static func scan(g, type: String, skip: Dictionary = {}) -> Array:
	# A place for one more room of this kind: [cell, door], or [] when there is no deck left for it. Cabins and Suites
	# go along the rails; anything else wants a clear tile all round, so that it walls nothing in.
	if not g.DEFS.has(type):
		return []
	var size: Vector2i = g.DEFS[type]["size"]
	var decks: Array = [0, g.DECK_OFF] if g.upper_deck and not g.stairs.is_empty() else [0]
	if g.BERTHS.has(type):
		for deck in decks:
			for i in 14:
				for side in [[0, 0], [g.GH - size.y, 2]]:
					var c := Vector2i(2 + i * 3, deck + int(side[0]))
					if not skip.has(c) and g.can_place(type, c, int(side[1])):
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
					if clear:
						return [c, d]
	return []


func spot(g, type: String) -> Array:
	return spotter.call(type) if spotter.is_valid() else scan(g, type)


func room(g, id: String, type: String, why: String) -> Dictionary:
	# One more room of this kind, or, when there is no deck left to put it on, the deck.
	if not g.lux.may_build(g, type):
		return {}
	var d: Dictionary = g.DEFS[type]
	if not spot(g, type).is_empty():
		var name: String = str(d["name"])
		return item(id, ("%s %s" % ["an" if name.substr(0, 1) in "AEIOU" else "a", name]) if not name.ends_with("s") else name, float(d["cost"]), why, "build:" + type, ["build", type])
	return more_deck(g, id, str(d["name"]))


func more_deck(g, id: String, what_for: String) -> Dictionary:
	# No deck left: a longer hull first (no stairs to climb), then a second deck, then the last of the hull.
	var why: String = "There is no deck left for %s %s." % ["another" if what_for != "Toilets" else "more", what_for]
	if g.refit.level("hull") == 0:
		return item(id, "a Hull Extension", g.refit.next_cost("hull"), why + " Seven more squares of it.", "dock", ["refit", "hull"])
	if not g.upper_deck:
		return item(id, "an upper deck", g.UPPER_COST, why + " A second deck doubles it, and wants stairs.", "view", ["deck"])
	if g.stairs.is_empty():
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
		"engineer":
			if not g.wear_on:
				return {}
			var worn: int = Engineering.count_worn(g.rooms)
			var have: int = g.count_crew("engineer")
			if have == 0 and worn > 0:
				return item(id, "an engineer", float(g.WAGE["engineer"]), "%s wearing out and nobody aboard can mend %s. The shipyard charges $%d a room." % ["One room is" if worn == 1 else "%d rooms are" % worn, "it" if worn == 1 else "them", int(Engineering.YARD_FEE)], "crew:engineer", ["hire", "engineer"], true)
			if have > 0 and worn >= WORN_FOR_MORE * have and have < ceili(g.ship_size() / BEDS_AN_ENGINEER):
				return item(id, "another engineer", float(g.WAGE["engineer"]), "%d rooms are rattling and %d cannot keep up with a ship of %d." % [worn, have, g.ship_size()], "crew:engineer", ["hire", "engineer"], true)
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
				return item(id, "Lifeboats", g.refit.next_cost("lifeboats"), "%d beds and %d lifeboat seats: %s sold and cannot be." % [beds, seats, "one bed would have" if empty == 1 else "%d beds would have" % empty], "dock", ["refit", "lifeboats"])
		"port":
			return tenders_for(g, g.ship_size(), "%s takes ships carrying up to %d, and she will not sail the route as planned.")
		"wants":
			var w: Dictionary = Forecast.wants(g, aboard(g))
			for s in w["short"]:
				var key: String = str(s[0])
				var why: String = "%s %d of %d for %d aboard." % [str(Forecast.WANT_NAMES[key][1]).substr(0, 1).to_upper() + str(Forecast.WANT_NAMES[key][1]).substr(1), int(s[1]), int(s[2]), int(w["n"])]
				var type: String = key
				if key == "fun":
					var amuses := {}
					var costs := {}
					for t in FUN_ROOMS:
						if g.lux.may_build(g, t):
							amuses[t] = Forecast.amuses(g, t)
							costs[t] = float(g.DEFS[t]["cost"])
					type = fun_room(int(s[2]) - int(s[1]), amuses, costs, g.count_rooms("bar"), g.count_rooms("pool") + g.count_rooms("theatre") + g.count_rooms("casino"), bars_over)
					why = "There is enough to do for %d of the %d aboard. Bored passengers write letters." % [int(s[1]), int(w["n"])]
				var a: Dictionary = room(g, id, type, why)
				if not a.is_empty():
					return a
		"checkin":
			var n: int = aboard(g)
			if n >= DESK_FROM and g.count_rooms("checkin") < 2:
				return room(g, id, "checkin", "One desk for %d: they are a day getting aboard, and cross when they get there." % n)
		"hold":
			var days: int = Ports.plan_days(g.stops).size()
			var need: int = int(Provisions.recommended(aboard(g), days)["total"])
			if need > g.prov.capacity * HOLD_SLACK and not g.refit.is_maxed("hold"):
				return item(id, "a Bigger Hold", g.refit.next_cost("hold"), "%d aboard get through %s units in %d days and the hold takes %s." % [aboard(g), commas(need), days, commas(g.prov.capacity)], "dock", ["refit", "hold"])
		"cleaner":
			var have: int = g.count_crew("cleaner")
			if have < ceili(g.ship_size() / BEDS_A_CLEANER):
				return item(id, "a cleaner" if have == 0 else "another cleaner", float(g.WAGE["cleaner"]), "%s for %d aboard. The Toilets will tell on you." % ["No cleaner" if have == 0 else ("One cleaner" if have == 1 else "%d cleaners" % have), g.ship_size()], "crew:cleaner", ["hire", "cleaner"], true)
		"officer":
			if g.rowdy_on and g.count_crew("officer") == 0 and g.last_rowdy > 0:
				return item(id, "a Master-at-Arms", float(g.WAGE["officer"]), "%s turned rowdy last cruise, and nobody saw them to bed." % ["One passenger" if g.last_rowdy == 1 else "%d passengers" % g.last_rowdy], "crew:officer", ["hire", "officer"], true)
		"sickbay":
			if g.sick_on and g.count_rooms("sickbay") == 0 and g.v_ill >= Sickbay.OUTBREAK:
				return room(g, id, "sickbay", "%d were taken ill last cruise, and went to bed with it for want of a nurse." % g.v_ill)
		"weather":
			# Rough water on the board for the coming cruise, and fins to be had: a queasy cruise costs most in the bookings after it.
			var w = g.weather
			var first: bool = g.refit.level("stabilisers") == 0
			if g.phase == g.PH_PORT and w.posted(g) and w.outlook(g) > w.CALM and not g.refit.is_maxed("stabilisers") and (first or (w.outlook(g) == w.STORM and aboard(g) >= FINS_FROM)):
				return item(id, "Stabilisers", g.refit.next_cost("stabilisers"), "%s is forecast for the coming cruise. %s." % ["A storm" if w.outlook(g) == w.STORM else "A chop", g.refit.text_at("stabilisers", g.refit.level("stabilisers") + 1)], "dock", ["refit", "stabilisers"])
		"bargain":
			# The two Dry Dock upgrades whose worth is a sum: they are named as soon as they would come back in three cruises.
			var n: int = aboard(g)
			var days: int = Ports.plan_days(g.stops).size()
			if not g.refit.is_maxed("livery"):
				var gain: float = LIVERY_STEP * n * g.quote_ticket()
				if pays_back(g.refit.next_cost("livery"), gain) <= PAYS_IN:
					return item(id, "Livery & Brochure", g.refit.next_cost("livery"), "5%% on demand and on every fare: about $%s a cruise on a ship of %d." % [commas(int(gain)), n], "dock", ["refit", "livery"])
			if not g.refit.is_maxed("engines"):
				var now: float = g.refit.value("fuel_mult")
				var saved: float = g.FUEL_PER_BED * g.total_beds() * days * (now - g.refit.value_at("engines", g.refit.level("engines") + 1))
				if pays_back(g.refit.next_cost("engines"), saved) <= PAYS_IN:
					return item(id, "an Engine Overhaul", g.refit.next_cost("engines"), "About $%s a cruise off the fuel for %d beds." % [commas(int(saved)), g.total_beds()], "dock", ["refit", "engines"])
		"trade":
			# Rooms nobody queues for and nobody misses, which take money all the same: the forecast does not call a ship short of them.
			var n: int = aboard(g)
			var shops: int = int(Forecast.ship_has(g)["shop"])
			if n >= SHOP_FROM and shops < ceili(n / float(HEADS_A_SHOP)):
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
			if g.ship_size() < LUXURY_FROM:
				return {}
			for type in Luxury.TYPES:
				if Luxury.RANK.has(type) and g.lux.may_build(g, type) and g.count_rooms(type) == 0:
					var why: String = "A %s may have one. On a ship of %d it %s." % [g.career.rank_name_at(int(Luxury.RANK[type])), g.ship_size(), "calms the cross and comes back in a few cruises" if type == Luxury.SPA else "takes $1,500 a cruise, and more with Suites aboard"]
					var a: Dictionary = room(g, id, type, why)
					if not a.is_empty():
						return a
		"refit":
			for up in REFIT_LAST:
				if g.refit.is_maxed(up) or (up == "pilot" and not Forecast.calls_anywhere(g)) or (g.refit.next_cost(up) > SMALL_CHANGE * g.money and not g.refit.is_maxed("lifeboats")):      # once she has every seat there is nothing dearer to save for
					continue
				return item(id, str(g.refit.get_upgrade(up)["name"]), g.refit.next_cost(up), "%s." % g.refit.text_at(up, g.refit.level(up) + 1), "dock", ["refit", up])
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
				var a: Dictionary = room(g, id, type, "The Gazette's %s star wants one." % nth)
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


func candidates(g) -> Array:
	var found: Array = []
	for id in order:
		var a: Dictionary = rule(g, id)
		if not a.is_empty():
			found.append(a)
	return found


func best(g, funds: float = -1e9) -> Dictionary:
	# The one thing to buy next, or {} when nothing wants buying. `funds` is what there is to spend: the till, unless the caller keeps some back.
	if not on or g.total_beds() == 0:
		return {}
	return choose(candidates(g), g.money if funds <= -1e9 else funds)


func line(g) -> String:
	# For the report and the Cruise shelf. "" when the Purser is not aboard, or there is no ship to advise on yet.
	if not on or g.total_beds() == 0:
		return ""
	return say(best(g))


func current(g, now: float) -> Dictionary:
	# The same, looked up no more than twice a second: the shelf asks every frame.
	if cached_at < 0.0 or absf(now - cached_at) > 0.5:
		cached_at = now
		cached = {"a": best(g), "text": line(g)}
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
	if open == "dock" or open == "follies":
		g.open_refit()
		if g.refit_panel.visible:
			g.refit_panel.show_page(1 if open == "follies" else 0)
	elif open.begins_with("build:"):
		g.menu.set_open("build")
		g.tool = ""
		g.select_tool(open.substr(6))
	elif open.begins_with("crew:"):
		g.office.job = open.substr(5)
		g.office.tab = "hire"
		g.office.toggle()
	elif open == "view":
		g.menu.set_open("view")
	elif open == "voyage":
		g.open_planner()
	cached_at = -1.0
