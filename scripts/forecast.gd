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
				supply += float(d["cap"]) * float(d["gain"]) / float(d["time"]) * (manned if short_staffed and g.STAFFED.has(r.type) else 1.0) * (Engineering.lasting(r, menders) if g.wear_on else 1.0)
		out[need] = 9.0 if supply <= 0.0 else minf(9.0, n * float(g.DECAY[need]) / supply * (g.weather.loo_load(g) if need == "loo" else 1.0))
	return out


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
	return {"share": clampf(crowd + closed, 0.0, 0.9), "why": why}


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
	return Events.expected_count(plan.size()) * (at_sea * (1.0 - port_share) + in_port * port_share)


static func sums(g) -> Dictionary:
	# A rough guess at the coming cruise, so nobody sails into a loss by surprise.
	var days: int = Ports.plan_days(g.stops).size()
	if g.phase == g.PH_PORT:      # which ports are by tender is settled when she sails; until then it follows the route and the ship
		g.exc.tender = Ports.tender_stops(g.stops, g.ship_size(), Seats.reach(g))
	var n: int = g.expected_pax()
	var wages: float = g.wage_bill()
	var upkeep: float = 100.0 + g.fuel_per_bed() * g.total_beds()
	for r in g.rooms:
		upkeep += float(g.DEFS[r.type]["upkeep"])
	var spend: float = 28.0 * g.charters.spend_share(g)      # typical onboard spend a head a day, less what a commission has padlocked
	var income: float = n * g.quote_ticket() + n * days * spend      # fares plus typical onboard spend
	var fury: Dictionary = fury_guess(g, n)
	var refunds: float = float(fury["share"]) * n * g.quote_ticket() * 0.5
	var swells: int = mini(g.suite_bookings(), n) if g.phase == g.PH_PORT else g.v_suite_n
	if swells > 0:
		# Suite guests pay the fare several times over and spend twice as much. A furious one wants all of it back.
		income += Suites.extra_income(swells, g.quote_ticket(), days, spend)
		refunds += float(fury["share"]) * swells * (Suites.fare(g.quote_ticket()) * Suites.REFUND - g.quote_ticket() * 0.5)
	var surprises: float = event_allowance(g, n)
	# The two newer ways to lose g.money, and only the cases simple enough to call: g.rooms about to
	# give with no engineer aboard (the shipyard's bill), and a ship with no cleaner at all (the lurgy's refunds).
	var yard: float = Engineering.yard_guess(g.rooms, g.count_crew("engineer")) if g.wear_on else 0.0
	var lurgy: float = Sickbay.refund_guess(n, g.quote_ticket(), days, g.count_crew("cleaner"), g.count_rooms("sickbay") > 0) if g.sick_on else 0.0
	# And rough seas: what a chop or a storm costs besides the fuel for going round it (which is a running cost, below).
	# It comes in two parts: refunds on the cruise itself, set aside here, and the bookings after it, which are shown but not taken off this cruise.
	var fares: float = income - n * days * spend
	var toll: Dictionary = g.weather.toll_ahead(g, fares, refunds)
	var rough: float = float(toll["now"])
	# Wages run through boarding and going ashore as well (about 0.9 of a day); running costs are billed once a day.
	var costs: float = wages * (days + 0.9) + upkeep * days + Ports.itinerary_fees(g.stops, g.ship_size(), Seats.reach(g)) * g.refit.value("port_fee_mult") + n * days * 9.0 + g.weather.cost_ahead(g)
	# Beds needed to cover the costs that do not depend on passengers.
	var per_bed: float = g.fill() * (g.quote_ticket() + days * 19.0) - g.fuel_per_bed() * days
	var fixed: float = costs - n * days * 9.0 - g.fuel_per_bed() * g.total_beds() * days
	# income and costs are the running figures; refunds and events are the two things that used
	# to turn a forecast profit into a loss, so the net now sets g.money aside for both.
	return {"pax": n, "suite_pax": swells, "income": income, "costs": costs, "plain_net": income - costs,
		"refunds": refunds, "events": surprises, "furious": float(fury["share"]) * n, "why": str(fury["why"]),
		"yard": yard, "lurgy": lurgy, "tender": (Ports.itinerary_fees(g.stops, g.ship_size(), Seats.reach(g)) - Ports.itinerary_fees(g.stops)) * g.refit.value("port_fee_mult"), "weather": g.weather.cost_ahead(g), "rough": rough, "after": float(toll["after"]), "saved": g.weather.saving(g, fares, refunds),
		"net": income - costs - refunds - surprises - yard - lurgy - rough,
		"beds_needed": int(ceil(fixed / maxf(1.0, per_bed)))}


static func net(g) -> int:
	# Money in and g.money out are rounded first, then subtracted, so the figures shown add up.
	var fc: Dictionary = sums(g)
	return roundi(float(fc["income"])) - roundi(float(fc["costs"])) - roundi(float(fc["refunds"])) - roundi(float(fc["events"])) - roundi(float(fc["yard"])) - roundi(float(fc["lurgy"])) - roundi(float(fc["rough"]))


static func line(g, rounded: bool = true) -> String:
	# The test log keeps the old whole-dollar figures (rounded = false) so runs can be compared with earlier ones.
	if g.total_beds() == 0:
		return "Build a Check-in, some Cabin Blocks and hire a steward. Dry Dock has a longer hull and more lifeboats."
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
