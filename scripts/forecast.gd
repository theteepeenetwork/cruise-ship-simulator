extends RefCounted
# Cruise Shipulator - the forecast's sums: what the coming cruise should bring in, what it should cost and what
# to set aside. They were part of game.gd and still read the game's state, handed in as `g`; game.gd keeps
# forecast(), forecast_net() and forecast_line() as one-line doors to them, so nothing that asks has changed.

const Ports = preload("res://scripts/ports.gd")
const Events = preload("res://scripts/events.gd")
const Engineering = preload("res://scripts/engineering.gd")
const Sickbay = preload("res://scripts/sickbay.gd")
const Suites = preload("res://scripts/suites.gd")
const Seats = preload("res://scripts/seats.gd")
const Gangways = preload("res://scripts/gangways.gd")


static func service_load(g, n: int, short_staffed: bool = true) -> Dictionary:
	# How stretched each service would be with n passengers aboard: what they use up each
	# second against what the g.rooms can hand back. 1.0 means the g.rooms only just keep up.
	var staffed := 0
	for r in g.rooms:
		if g.STAFFED.has(r.type):
			staffed += 1
	var manned: float = 1.0 if staffed == 0 else clampf(float(g.count_crew("steward")) / staffed, 0.0, 1.0)
	var out := {"manned": manned}
	var menders: int = g.count_crew("engineer")
	for need in ["food", "loo", "fun"]:
		var supply := 0.0
		for r in g.rooms:
			var d: Dictionary = g.DEFS[r.type]
			if str(d["need"]) == need and float(d["time"]) > 0.0:
				supply += float(r.cap) * float(d["gain"]) / (float(d["time"]) * r.pace) * (manned if short_staffed and g.STAFFED.has(r.type) else 1.0) * (Engineering.lasting(r, menders) if g.wear_on else 1.0) * g.follies.amuse(r.type)
		out[need] = 9.0 if supply <= 0.0 else minf(9.0, n * float(g.DECAY[need]) / supply * (g.weather.loo_load(g) if need == "loo" else 1.0))
	return out


# ---- the furious on a big ship: nothing at all at 80 aboard or fewer (README, "The forecast on a big ship")
const BIG_FROM := 80.0          # past this many aboard the walk between one need and the next starts to tell
const BIG_SPAN := 120.0
const BIG_FURY := 0.08          # the well-built ship of 200 sends one in ten home furious where the sums said three in a hundred
const DESK_COPES := 110.0       # one Tour Desk sees to this many before the queue for it costs anybody their lunch
const DESK_SPAN := 90.0
const DESK_FURY := 0.22         # and one desk for 200 made 34 in 100 furious, against 12 with five or three


static func calls_anywhere(g) -> bool:
	for day in (g.schedule if g.phase != g.PH_PORT else Ports.plan_days(g.stops)):
		if str(day["type"]) == "port":
			return true
	return false


static func big_ship_fury(g, n: int) -> Dictionary:
	# What a crowd adds to the furious besides stretched rooms: {walk, desk}. Both nothing on a small ship.
	var out := {"walk": BIG_FURY * clampf((n - BIG_FROM) / BIG_SPAN, 0.0, 1.0), "desk": 0.0}
	var desks: float = g.rooms_worth("desk")
	if desks > 0 and n > DESK_COPES and calls_anywhere(g):
		out["desk"] = DESK_FURY * clampf((n / desks - DESK_COPES) / DESK_SPAN, 0.0, 1.0)
	return out


# ---- an overcrowded ship: nothing at all with 48 aboard or fewer, or with rooms enough for them (README, "The forecast on a big ship")
const PACKED_FROM := 48.0
const PACKED_SPAN := 10.0
const BOTH_FROM := 0.45         # when the Buffets and the Toilets are both this busy, whoever leaves one queue joins the other
const BOTH_FURY := 0.6
const FULL_FROM := 0.93         # and once the busiest rooms are full, more passengers do not mean more customers
const FULL_LESS := 0.30         # 132 aboard with Buffets for 80 spent a fifth to a quarter less each


static func packed(n: int) -> float:
	return clampf((n - PACKED_FROM) / PACKED_SPAN, 0.0, 1.0)


static func queue_loss(g, n: int) -> float:
	# What is left of the usual onboard spend when everybody is queuing instead: 1 unless she is overcrowded.
	if packed(n) <= 0.0:
		return 1.0
	var load: Dictionary = service_load(g, n, false)
	return 1.0 - FULL_LESS * packed(n) * clampf(maxf(float(load["food"]), float(load["loo"])) - FULL_FROM, 0.0, 1.0)


static func fury_guess(g, n: int) -> Dictionary:
	# What share of n passengers will go home furious and claim half their fare back.
	# Fitted to some 250 test cruises: it climbs with how hard the busiest service is worked
	# (fun counts for less: bored people sulk, hungry people riot), and again for every
	# room that has no steward to open it.
	if n <= 0:
		return {"share": 0.0, "why": ""}
	var load: Dictionary = service_load(g, n, false)
	var worst := "food"
	var top := 0.0
	for need in ["food", "loo", "fun"]:
		var v: float = float(load[need]) * (0.6 if need == "fun" else 1.0)
		if v > top:
			top = v
			worst = need
	var crowd: float = clampf(top - 0.30, 0.03, 0.85)
	var closed: float = 0.8 * pow(1.0 - float(load["manned"]), 1.5)
	var why := ""
	if closed > 0.04 and closed >= crowd - 0.03:
		why = "Rooms without a steward stay shut"
	elif crowd > 0.08:
		why = {"food": "The buffets will be stretched", "loo": "The toilets will be stretched", "fun": "There is too little to do"}[worst]
		if g.wear_on and g.count_crew("engineer") == 0 and Engineering.count_shaky(g.rooms) > 0:
			why = "Rooms on their last legs will not see out the cruise"
	var big: Dictionary = big_ship_fury(g, n)
	if float(big["desk"]) > 0.08 and float(big["desk"]) >= crowd and float(big["desk"]) >= closed:
		why = "The queue for the Tour Desk will go round the funnel"
	var both: float = BOTH_FURY * packed(n) * maxf(0.0, minf(float(load["food"]), float(load["loo"])) - BOTH_FROM)
	return {"share": clampf(minf(0.85, crowd + both) + closed + float(big["walk"]) + float(big["desk"]), 0.0, 0.9), "why": why}


static func event_allowance(g, n: int) -> float:
	# Money to set aside for whatever the sea throws at us: how many events a cruise this
	# long usually has, times the price of buying our way out of one.
	if g.no_events or n <= 0:
		return 0.0
	var plan: Array = Ports.plan_days(g.stops)
	var types := {}
	for r in g.rooms:
		types[r.type] = true
	var region := str(Ports.get_port(Ports.HOME)["region"])
	var port_days := 0
	for d in plan:
		if d["type"] == "port":
			if port_days == 0:
				region = str(Ports.get_port(d["port"])["region"])
			port_days += 1
	var ctx := {"day_type": "sea", "region": region, "day": 1, "total_days": plan.size(), "avg_dirt": 20.0, "avg_happy": 60.0,
		"pax": n, "reputation": g.reputation, "money": g.money, "fired": [], "rooms": types.keys()}
	var at_sea: float = Events.typical_cost(ctx)
	ctx["day_type"] = "port"
	var in_port: float = Events.typical_cost(ctx)
	var port_share: float = float(port_days) / maxf(1.0, plan.size())
	return Events.expected_count(plan.size()) * (at_sea * (1.0 - port_share) + in_port * port_share) * lerpf(1.0, ALLOWANCE, small_share(n))


# ---- what a small ship takes at the till, and what the sea really charges her: measured over the cruises of tests/forecast_check.sh
# and the same ships with a room taken away or added (README, "The forecast on a small ship"). All of it fades out between 40 aboard and 80.
const SPEND := 28.0             # what a head spends a day on a ship with a Buffet and a Bar and nothing else to spend it on
const SHOP_MORE := 0.14         # a Gift Shop is worth $8 a head a day: the same ship without hers took $27.80 where she took $36.30
const THEATRE_MORE := 0.07      # a Theatre about $3.60
const DESK_MORE := 0.05         # and a Tour Desk, on a route that calls anywhere, $2.30 in excursions
const SHUT_LESS := 0.45         # with stewards for two rooms in three, a head spent 13% less: rooms that are shut take nothing
const SMALL_TO := 40.0          # up to this many aboard she is a small ship
const SMALL_SPAN := 40.0        # and by 80 she is not one at all
const ALLOWANCE := 0.75         # the dearest answer to every event is what to set aside for a big ship; a small one's surprises cost three quarters of it


static func small_share(n: int) -> float:
	# How much of a small ship she still is: 1 at 40 aboard and under, 0 at 80 and over.
	return clampf((SMALL_TO + SMALL_SPAN - n) / SMALL_SPAN, 0.0, 1.0)


static func spend_lift(g, n: int) -> float:
	# What a head spends a day on this ship, as a multiple of SPEND: more for each kind of thing there is to spend it on,
	# less for the rooms nobody is there to open. Exactly 1 from 80 aboard, where the big ship's own sums take over.
	var share: float = small_share(n)
	if share <= 0.0:
		return 1.0
	var more := 0.0
	var shops := 0
	for r in g.rooms:
		if str(g.DEFS[r.type]["need"]) == "shop":
			shops += 1
	if shops > 0:
		more += SHOP_MORE
	if g.count_rooms("theatre") > 0:
		more += THEATRE_MORE
	if g.count_rooms("desk") > 0 and calls_anywhere(g):
		more += DESK_MORE
	var shut: float = SHUT_LESS * (1.0 - float(service_load(g, n)["manned"]))
	return lerpf(1.0, (1.0 + more) * (1.0 - shut), share)


# ---- what a big ship does that a small one does not: measured on the 200-bed test ships (README, "The forecast on a big ship")
const GANGWAY_SMALL := 40       # up to this many aboard, boarding and going ashore add about 0.9 of a day to the wage bill
const GANGWAY_EACH := 1.45      # seconds each passenger past that adds at the gangway
const EARLY_SPEND := 0.66       # and the share of that wait the average passenger is already aboard and spending: 200 aboard spent 1.9 days' worth before she sailed
const CASINO_TAKE := 900.0      # what a Casino takes in a day, when there are people enough to fill it
const CASINO_A_HEAD := 9.0      # and what a head loses there a day when there are not
const DUTY_FREE_TAKE := 280.0   # a Duty Free: little and seldom, but it is new money
const DUTY_FREE_A_HEAD := 1.4


static func gangway_days(g, n: int) -> float:
	# The extra days a big ship spends getting everybody aboard, over and above the 0.9 the wage sum already allows.
	# More gangways (scripts/gangways.gd) take back most of it.
	return maxf(0.0, GANGWAY_EACH * maxf(0.0, n - GANGWAY_SMALL) - Gangways.seconds_saved(g, n)) / g.DAY_LEN


static func spend_days(g, n: int, days: int) -> float:
	# Days of onboard spending in a cruise: the first aboard are at the Bar while the last are still on the quay.
	return days + EARLY_SPEND * gangway_days(g, n)


static func big_rooms(g, n: int) -> float:
	# What the Casinos and the Duty Free add a day to the usual onboard spend: nothing on a ship with neither.
	var casinos: float = 0.0 if g.charters.shuts("casino") else g.rooms_worth("casino")      # the Temperance Society has the key
	var duty: float = 0.0 if g.charters.shuts("boutique") else g.rooms_worth("boutique")
	if n <= 0 or casinos + duty <= 0.0:
		return 0.0
	return (minf(casinos * CASINO_TAKE, n * CASINO_A_HEAD) + minf(duty * DUTY_FREE_TAKE, n * DUTY_FREE_A_HEAD)) * float(service_load(g, n)["manned"])


static func sums(g) -> Dictionary:
	# A rough guess at the coming cruise, so nobody sails into a loss by surprise.
	var days: int = Ports.plan_days(g.stops).size()
	if g.phase == g.PH_PORT:      # which ports are by tender is settled when she sails; until then it follows the route and the ship
		g.exc.fit(Ports.tender_stops(g.stops, g.ship_size(), Seats.reach(g)), g.ship_size())
	var n: int = g.expected_pax()
	var wages: float = g.wage_bill()
	var upkeep: float = 100.0 + g.fuel_per_bed() * g.total_beds() + g.follies.daily()      # and the orchestra's wages, if she has one
	for r in g.rooms:
		upkeep += r.upkeep
	var spend: float = SPEND * spend_lift(g, n) * queue_loss(g, n) * g.charters.spend_share(g)      # typical onboard spend a head a day on this ship, less what a commission has padlocked
	var aboard: float = spend_days(g, n, days)
	var onboard: float = n * aboard * spend + big_rooms(g, n) * aboard + n * Gangways.fee(g, n)      # typical onboard spend, and what a Casino and a Duty Free add to it
	var income: float = n * g.quote_ticket() + onboard      # fares plus onboard spend
	var fury: Dictionary = fury_guess(g, n)
	var refunds: float = float(fury["share"]) * n * g.quote_ticket() * 0.5
	var swells: int = mini(g.suite_bookings(), n) if g.phase == g.PH_PORT else g.v_suite_n
	if swells > 0:
		# Suite guests pay the fare several times over and spend twice as much. A furious one wants all of it back.
		income += Suites.extra_income(swells, g.quote_ticket(), days, spend)
		refunds += float(fury["share"]) * swells * (Suites.fare(g.quote_ticket()) * Suites.REFUND - g.quote_ticket() * 0.5)
	var lux: Dictionary = g.lux.takings_guess(g, n, days, swells)      # the Spa and the Captain's Table, on a ship that has them
	if float(lux["total"]) > 0.0:
		income += float(lux["total"])
	var surprises: float = event_allowance(g, n)
	# The two newer ways to lose g.money, and only the cases simple enough to call: g.rooms about to
	# give with no engineer aboard (the shipyard's bill), and a ship with no cleaner at all (the lurgy's refunds).
	var yard: float = Engineering.yard_guess(g.rooms, g.count_crew("engineer")) if g.wear_on else 0.0
	var lurgy: float = Sickbay.refund_guess(n, g.quote_ticket(), days, g.count_crew("cleaner"), g.count_rooms("sickbay") > 0) if g.sick_on else 0.0
	# And rough seas: what a chop or a storm costs besides the fuel for going round it (which is a running cost, below).
	# It comes in two parts: refunds on the cruise itself, set aside here, and the bookings after it, which are shown but not taken off this cruise.
	var fares: float = income - onboard - float(lux["total"])
	var toll: Dictionary = g.weather.toll_ahead(g, fares, refunds)
	var rough: float = float(toll["now"])
	# Wages run through boarding and going ashore as well (about 0.9 of a day, and longer with a crowd at the gangway); running costs are billed once a day.
	var costs: float = wages * (days + 0.9 + gangway_days(g, n)) + upkeep * days + Ports.itinerary_fees(g.stops, g.ship_size(), Seats.reach(g)) * g.refit.value("port_fee_mult") + n * days * 9.0 + g.weather.cost_ahead(g) + g.follies.cruise_cost()      # and the fireworks, if they are lit
	# Beds needed to cover the costs that do not depend on passengers.
	var per_bed: float = g.fill() * (g.quote_ticket() + days * (spend - 9.0)) - g.fuel_per_bed() * days
	var fixed: float = costs - n * days * 9.0 - g.fuel_per_bed() * g.total_beds() * days
	# income and costs are the running figures; refunds and events are the two things that used
	# to turn a forecast profit into a loss, so the net now sets g.money aside for both.
	return {"pax": n, "suite_pax": swells, "income": income, "costs": costs, "plain_net": income - costs,
		"refunds": refunds, "events": surprises, "furious": float(fury["share"]) * n, "why": str(fury["why"]),
		"yard": yard, "lurgy": lurgy, "tender": (Ports.itinerary_fees(g.stops, g.ship_size(), Seats.reach(g)) - Ports.itinerary_fees(g.stops)) * g.refit.value("port_fee_mult"), "weather": g.weather.cost_ahead(g), "rough": rough, "after": float(toll["after"]), "saved": g.weather.saving(g, fares, refunds), "luxury": float(lux["total"]), "spa": float(lux["spa"]), "table": float(lux["table"]),
		"net": income - costs - refunds - surprises - yard - lurgy - rough,
		"beds_needed": int(ceil(fixed / maxf(1.0, per_bed)))}


static func net(g) -> int:
	# Money in and g.money out are rounded first, then subtracted, so the figures shown add up.
	var fc: Dictionary = sums(g)
	return roundi(float(fc["income"])) - roundi(float(fc["costs"])) - roundi(float(fc["refunds"])) - roundi(float(fc["events"])) - roundi(float(fc["yard"])) - roundi(float(fc["lurgy"])) - roundi(float(fc["rough"]))


static func line(g, rounded: bool = true) -> String:
	# The test log keeps the old whole-dollar figures (rounded = false) so runs can be compared with earlier ones.
	if g.total_beds() == 0:
		return "Build a Check-in, some Cabin Blocks and hire a steward. Dry Dock has more lifeboats, and View another deck."
	var fc: Dictionary = sums(g)
	var t := "Forecast: %d passengers, about $%d in, $%d out" % [int(fc["pax"]), roundi(float(fc["income"])) if rounded else int(fc["income"]), roundi(float(fc["costs"])) if rounded else int(fc["costs"])]
	var extra: int = roundi(float(fc["refunds"])) + roundi(float(fc["events"])) + roundi(float(fc["yard"])) + roundi(float(fc["lurgy"])) + roundi(float(fc["rough"]))
	if rounded and extra > 0:
		t += ", $%d set aside" % extra
	if float(fc["plain_net"]) < 0.0:
		if int(fc["beds_needed"]) > g.pax_limit():
			t += " = LOSS. More beds will not fix it: check wages, fares and route."
		else:
			t += " = LOSS. Needs ~%d beds to break even." % int(fc["beds_needed"])
	elif rounded and net(g) < 0:
		t += " = LOSS once refunds and surprises are counted."
	else:
		t += " = +$%d." % (net(g) if rounded else int(fc["plain_net"]))
	return t + Seats.forecast_tail(g)      # beds past the lifeboat seats: more in Dry Dock, or none bigger to be had


# ---------------------------------------------------------------- "The ship wants"
# What a headcount wants of the rooms that people queue for, so that nobody stands in one queue while another need goes
# critical: that, more than anything, is what makes a big ship miserable. Each line was set where the rating was measured
# to suffer on test ships of 16, 40, 72 and 200 with a room taken away or added (README, "The ship wants"): a Buffet for
# every 25 and Toilets for every 15; things to do for everybody, where a room amuses as many as use up 45% of the fun it can
# hand out (a Bar 11, a Pool 18, a Casino 20, a Theatre 74: without the Theatre a ship of 40 lost twelve points); and a Tour
# Desk (on a route that calls anywhere) and a shop for every 80, once she has one at all. One desk for 200 is a queue that
# cost twenty points, and two shops for 200 one that cost no points but made seven more in 100 furious and $18,000 a cruise,
# while a ship with no desk or no shop lost nothing but the trade: nobody queues for what is not there.
const WANT_PER := {"buffet": 25.0, "toilet": 15.0, "desk": 80.0, "shop": 80.0}
const FUN_LOAD := 0.45
const WANT_ORDER := ["buffet", "toilet", "fun", "desk", "shop"]
const ONLY_IF_ANY := ["desk", "shop"]
const WANT_NAMES := {"buffet": ["Buffet", "Buffets"], "toilet": ["Toilets", "Toilets"], "fun": ["things to do for", "things to do for"], "desk": ["Tour Desk", "Tour Desks"], "shop": ["shop", "shops"]}


static func wants_for(n: int, has_port: bool) -> Dictionary:
	# How many of each a ship carrying n wants; `fun` is how many people want amusing, which is all of them.
	if n <= 0:
		return {"buffet": 0, "toilet": 0, "fun": 0, "desk": 0, "shop": 0}
	return {"buffet": ceili(n / float(WANT_PER["buffet"])), "toilet": ceili(n / float(WANT_PER["toilet"])), "fun": n,
		"desk": ceili(n / float(WANT_PER["desk"])) if has_port else 0, "shop": ceili(n / float(WANT_PER["shop"]))}


static func amuses(g, type: String) -> float:
	# How many passengers one room of this kind keeps from boredom: what it hands out a second against what they use up.
	var d: Dictionary = g.DEFS[type]
	if str(d["need"]) != "fun" or float(d["time"]) <= 0.0:
		return 0.0
	return float(d["cap"]) * float(d["gain"]) / float(d["time"]) * FUN_LOAD / float(g.DECAY["fun"]) * g.follies.amuse(type)      # an orchestra hurries a Theatre along (scripts/follies.gd)


static func ship_has(g) -> Dictionary:
	# What she has of each; `fun` is how many people her Bars, Pools, Casinos and Theatres amuse between them.
	var have := {"buffet": 0, "toilet": 0, "fun": 0, "desk": 0, "shop": 0}
	var amused := 0.0
	var work := {}      # a room of the player's own design counts by what it serves, and never for nothing
	for r in g.rooms:
		if r.type == "buffet" or r.type == "toilet" or r.type == "desk":
			work[r.type] = float(work.get(r.type, 0.0)) + g.share_of(r)
		elif str(g.DEFS[r.type]["need"]) == "shop":
			work["shop"] = float(work.get("shop", 0.0)) + g.share_of(r)
		else:
			amused += amuses(g, r.type) * g.share_of(r)
	for k in work:
		have[k] = maxi(1, floori(work[k] + 0.001))
	have["fun"] = int(floor(amused))
	return have


static func wants(g, n: int) -> Dictionary:
	# For the forecast: {n, short: [[key, have, want], ...], text, ok}. `text` names what is short, each against what the headcount wants.
	var want: Dictionary = wants_for(n, calls_anywhere(g))
	var have: Dictionary = ship_has(g)
	var short: Array = []
	var bits: Array = []
	for k in WANT_ORDER:
		if int(have[k]) < int(want[k]) and not (ONLY_IF_ANY.has(k) and int(have[k]) == 0):      # no Tour Desk, or no shop, is no queue: trade lost, and nobody the crosser
			short.append([k, int(have[k]), int(want[k])])
			var word: String = str(WANT_NAMES[k][1])
			bits.append("%s %d of %d" % [word.substr(0, 1).to_upper() + word.substr(1) if bits.is_empty() else word, int(have[k]), int(want[k])])
	var text: String = "Nothing more for %d aboard" % n
	if not bits.is_empty():
		text = "%s, for %d aboard" % [", ".join(PackedStringArray(bits)), n]
	return {"n": n, "short": short, "text": text, "ok": short.is_empty(), "have": have, "want": want}
