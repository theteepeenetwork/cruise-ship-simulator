extends RefCounted
# Cruise Shipulator - ports, excursions and itinerary maths.
# Pure data and static functions: no nodes, no randomness, no state.
# Use it with:  const Ports = preload("res://scripts/ports.gd")

const HOME := "port_sunburn"      # every itinerary starts and ends here
const MAX_DAYS := 10              # longest cruise the planner will allow
const NOWHERE_DAYS := 2           # an empty itinerary is a "cruise to nowhere"
const FAR_HOP := 0.55             # cross-region hops longer than this take 3 sea days
# Tenders (Dry Dock): a ship no more than her tenders' reach too big for a port anchors off it and ferries people in.
const TENDER_FEE := 2.0          # the berth fee is this many times the usual: the harbour charges for the anchorage and the boat traffic
const TENDER_SEATS := 0.75       # and each excursion has this share of its seats: the boats are small, and the coach will not wait

const REGION_NAMES := {
	"tropics": "The Lilo Isles",
	"ruins": "The Crumbling Coast",
	"fjords": "The Chilly Bits",
}

# pos is in a 0..1 normalised map space (x right, y down).
# Excursion keys: name, price (charged per passenger), cost (what it costs us per
# passenger), capacity (max passengers), appeal 1-10, risk 0..1 (chance it goes wrong
# or the coach is late back), duration (fraction of the port day it takes).
const PORTS := [
	# ------------------------------------------------ tropics (starter region)
	{"id": "port_sunburn", "name": "Port Sunburn", "region": "tropics", "pos": Vector2(0.16, 0.70),
		"fee": 150.0, "appeal": 4, "unlock": 0.0, "max_beds": 999,
		"desc": "Home. A car park with a sea view and a man selling inflatable flamingos.",
		"excursions": [
			{"name": "Car Park Heritage Walk", "price": 15.0, "cost": 4.0, "capacity": 30, "appeal": 2, "risk": 0.02, "duration": 0.3},
			{"name": "Flamingo Outlet Dash", "price": 25.0, "cost": 10.0, "capacity": 20, "appeal": 4, "risk": 0.05, "duration": 0.4},
		]},
	{"id": "flipflop_cay", "name": "Flip-Flop Cay", "region": "tropics", "pos": Vector2(0.28, 0.83),
		"fee": 250.0, "appeal": 5, "unlock": 0.0, "max_beds": 60,
		"desc": "One beach, one bar, eleven thousand sun loungers. Bring a towel and sharp elbows.",
		"excursions": [
			{"name": "Lounger Reservation Sprint", "price": 20.0, "cost": 6.0, "capacity": 24, "appeal": 4, "risk": 0.05, "duration": 0.3},
			{"name": "Banana Boat of Regret", "price": 40.0, "cost": 18.0, "capacity": 12, "appeal": 7, "risk": 0.20, "duration": 0.4},
			{"name": "Glass-ish Bottom Boat", "price": 35.0, "cost": 15.0, "capacity": 16, "appeal": 5, "risk": 0.10, "duration": 0.5},
		]},
	{"id": "sangria_sands", "name": "Sangria Sands", "region": "tropics", "pos": Vector2(0.30, 0.61),
		"fee": 350.0, "appeal": 6, "unlock": 0.0, "max_beds": 120,
		"desc": "The drinks come in buckets and so, by evening, do the passengers.",
		"excursions": [
			{"name": "Bottomless Bucket Brunch", "price": 45.0, "cost": 22.0, "capacity": 20, "appeal": 7, "risk": 0.25, "duration": 0.5},
			{"name": "Donkey Selfie Trek", "price": 30.0, "cost": 12.0, "capacity": 14, "appeal": 5, "risk": 0.10, "duration": 0.4},
			{"name": "Authentic Market (Fridge Magnets)", "price": 18.0, "cost": 5.0, "capacity": 30, "appeal": 3, "risk": 0.03, "duration": 0.3},
		]},
	{"id": "lilo_lagoon", "name": "Lilo Lagoon", "region": "tropics", "pos": Vector2(0.09, 0.86),
		"fee": 500.0, "appeal": 8, "unlock": 2500.0, "max_beds": 48,
		"desc": "Unspoilt paradise with a jetty the size of an ironing board. Small ships only.",
		"excursions": [
			{"name": "Swim With Indifferent Turtles", "price": 65.0, "cost": 30.0, "capacity": 12, "appeal": 9, "risk": 0.12, "duration": 0.6},
			{"name": "Drifting Out To Sea On A Lilo", "price": 30.0, "cost": 8.0, "capacity": 16, "appeal": 6, "risk": 0.30, "duration": 0.5},
			{"name": "Hammock Masterclass", "price": 25.0, "cost": 6.0, "capacity": 20, "appeal": 5, "risk": 0.02, "duration": 0.7},
		]},
	# ------------------------------------------------ ruins / old cities
	{"id": "scaffoldia", "name": "Scaffoldia", "region": "ruins", "pos": Vector2(0.68, 0.75),
		"fee": 400.0, "appeal": 5, "unlock": 3000.0, "max_beds": 100,
		"desc": "An ancient wonder, closed for restoration since 1974. The scaffolding is now listed.",
		"excursions": [
			{"name": "Hard Hat Tour of the Tarpaulin", "price": 35.0, "cost": 14.0, "capacity": 25, "appeal": 4, "risk": 0.08, "duration": 0.4},
			{"name": "Artist's Impression Museum", "price": 28.0, "cost": 10.0, "capacity": 30, "appeal": 5, "risk": 0.03, "duration": 0.5},
		]},
	{"id": "crumblios", "name": "Crumblios", "region": "ruins", "pos": Vector2(0.62, 0.50),
		"fee": 600.0, "appeal": 7, "unlock": 10000.0, "max_beds": 150,
		"desc": "Two thousand years of history, most of it now on the floor. Do not lean on anything.",
		"excursions": [
			{"name": "Guided Rubble Appreciation", "price": 50.0, "cost": 20.0, "capacity": 30, "appeal": 6, "risk": 0.08, "duration": 0.6},
			{"name": "Amphitheatre Shouting Workshop", "price": 40.0, "cost": 14.0, "capacity": 24, "appeal": 7, "risk": 0.05, "duration": 0.4},
			{"name": "Olive Oil Tasting (It Is Oil)", "price": 32.0, "cost": 15.0, "capacity": 18, "appeal": 5, "risk": 0.04, "duration": 0.3},
		]},
	{"id": "toga_major", "name": "Toga Major", "region": "ruins", "pos": Vector2(0.75, 0.62),
		"fee": 800.0, "appeal": 8, "unlock": 6000.0, "max_beds": 200,
		"desc": "Birthplace of democracy, drama, and the bedsheet as formal wear.",
		"excursions": [
			{"name": "Compulsory Toga Party", "price": 60.0, "cost": 26.0, "capacity": 30, "appeal": 8, "risk": 0.18, "duration": 0.5},
			{"name": "Philosophy Walk (Bring Questions)", "price": 38.0, "cost": 12.0, "capacity": 20, "appeal": 5, "risk": 0.04, "duration": 0.6},
			{"name": "Chariot Ride, Mostly Controlled", "price": 85.0, "cost": 45.0, "capacity": 10, "appeal": 9, "risk": 0.28, "duration": 0.4},
		]},
	{"id": "columnopolis", "name": "Columnopolis", "region": "ruins", "pos": Vector2(0.81, 0.43),
		"fee": 1200.0, "appeal": 10, "unlock": 9000.0, "max_beds": 400,
		"desc": "More pillars than people. Every single one has a gift shop behind it.",
		"excursions": [
			{"name": "The 400 Steps (No Lift)", "price": 55.0, "cost": 18.0, "capacity": 30, "appeal": 7, "risk": 0.15, "duration": 0.7},
			{"name": "Emperor's Leftovers Banquet", "price": 110.0, "cost": 60.0, "capacity": 16, "appeal": 10, "risk": 0.12, "duration": 0.6},
			{"name": "Gladiator School For Dads", "price": 75.0, "cost": 35.0, "capacity": 12, "appeal": 9, "risk": 0.25, "duration": 0.5},
		]},
	# ------------------------------------------------ cold fjords
	{"id": "longjohn_inlet", "name": "Longjohn Inlet", "region": "fjords", "pos": Vector2(0.16, 0.29),
		"fee": 450.0, "appeal": 6, "unlock": 3500.0, "max_beds": 60,
		"desc": "A cosy fishing village where the fish is fresh and so is everything else. Wrap up.",
		"excursions": [
			{"name": "Competitive Herring Pickling", "price": 35.0, "cost": 14.0, "capacity": 18, "appeal": 5, "risk": 0.06, "duration": 0.4},
			{"name": "Sauna, Then Screaming", "price": 55.0, "cost": 24.0, "capacity": 12, "appeal": 8, "risk": 0.15, "duration": 0.5},
		]},
	{"id": "nippy_haven", "name": "Nippy Haven", "region": "fjords", "pos": Vector2(0.30, 0.18),
		"fee": 650.0, "appeal": 7, "unlock": 5000.0, "max_beds": 150,
		"desc": "Colourful wooden houses and a wind that removes hats, wigs and small dogs.",
		"excursions": [
			{"name": "Troll Spotting (No Refunds)", "price": 45.0, "cost": 15.0, "capacity": 24, "appeal": 6, "risk": 0.10, "duration": 0.5},
			{"name": "Funicular To The Fog", "price": 50.0, "cost": 22.0, "capacity": 30, "appeal": 7, "risk": 0.08, "duration": 0.4},
			{"name": "Hat Retrieval Kayaking", "price": 60.0, "cost": 28.0, "capacity": 10, "appeal": 8, "risk": 0.22, "duration": 0.6},
		]},
	{"id": "shiverdal", "name": "Shiverdal", "region": "fjords", "pos": Vector2(0.45, 0.11),
		"fee": 900.0, "appeal": 9, "unlock": 8000.0, "max_beds": 80,
		"desc": "A fjord so narrow and dramatic the captain holds his breath. Waterfalls included.",
		"excursions": [
			{"name": "Waterfall Poncho Experience", "price": 55.0, "cost": 20.0, "capacity": 26, "appeal": 8, "risk": 0.10, "duration": 0.5},
			{"name": "Husky Sledding On Gravel", "price": 95.0, "cost": 50.0, "capacity": 10, "appeal": 9, "risk": 0.20, "duration": 0.6},
			{"name": "Extremely Scenic Railway", "price": 70.0, "cost": 34.0, "capacity": 30, "appeal": 8, "risk": 0.06, "duration": 0.8},
		]},
	{"id": "knitwear_sound", "name": "Knitwear Sound", "region": "fjords", "pos": Vector2(0.58, 0.21),
		"fee": 1300.0, "appeal": 10, "unlock": 12000.0, "max_beds": 400,
		"desc": "Glaciers, whales, and jumpers at prices that make the glaciers look reasonable.",
		"excursions": [
			{"name": "Whale Watching (Whale Optional)", "price": 90.0, "cost": 45.0, "capacity": 24, "appeal": 9, "risk": 0.25, "duration": 0.7},
			{"name": "Glacier Helicopter Flyby", "price": 120.0, "cost": 70.0, "capacity": 8, "appeal": 10, "risk": 0.18, "duration": 0.4},
			{"name": "Northern Lights Standby List", "price": 65.0, "cost": 20.0, "capacity": 30, "appeal": 7, "risk": 0.30, "duration": 0.5},
		]},
]


# All port ids in table order.
static func ids() -> Array:
	var out: Array = []
	for p in PORTS:
		var d: Dictionary = p
		out.append(d["id"])
	return out


# Ids of the ports that cost nothing to unlock (home plus the starter ports).
static func free_ports() -> Array:
	var out: Array = []
	for p in PORTS:
		var d: Dictionary = p
		var cost: float = d["unlock"]
		if cost <= 0.0:
			out.append(d["id"])
	return out


# The port dictionary for an id, or {} if there is no such port.
static func get_port(id: String) -> Dictionary:
	for p in PORTS:
		var d: Dictionary = p
		if d["id"] == id:
			return d
	return {}


# Straight-line distance between two ports in normalised map units (0 if either is unknown).
static func distance(a_id: String, b_id: String) -> float:
	var a := get_port(a_id)
	var b := get_port(b_id)
	if a.is_empty() or b.is_empty():
		return 0.0
	var pa: Vector2 = a["pos"]
	var pb: Vector2 = b["pos"]
	return pa.distance_to(pb)


# Sea days needed to sail from a to b: 1 inside a region, 2 across regions, 3 for a long crossing.
static func sea_days_between(a_id: String, b_id: String) -> int:
	var a := get_port(a_id)
	var b := get_port(b_id)
	if a.is_empty() or b.is_empty():
		return 1
	if a["region"] == b["region"]:
		return 1
	return 3 if distance(a_id, b_id) > FAR_HOP else 2


# Day-by-day schedule for visiting `stops` in order (home excluded from the list).
# Returns e.g. [{"type":"sea"}, {"type":"port","port":"flipflop_cay"}, {"type":"sea"}].
# The last entries are the sea days home; arriving home is not a port day.
static func plan_days(stops: Array) -> Array:
	var days: Array = []
	if stops.is_empty():
		for i in NOWHERE_DAYS:
			days.append({"type": "sea"})
		return days
	var prev: String = HOME
	for s in stops:
		var id: String = s
		for i in sea_days_between(prev, id):
			days.append({"type": "sea"})
		days.append({"type": "port", "port": id})
		prev = id
	for i in sea_days_between(prev, HOME):
		days.append({"type": "sea"})
	return days


# How a ship carrying `size` people gets into a port: "berth" alongside, "tender" at anchor with the boats running
# (she is too big, but by no more than `reach`), or "" not at all. `size` is people, not beds: see scripts/seats.gd.
static func access(port_id: String, size: int, reach: int = 0) -> String:
	var p := get_port(port_id)
	if p.is_empty():
		return ""
	var most: int = p["max_beds"]
	if size <= most:
		return "berth"
	return "tender" if size - most <= reach else ""


# The stops reached only by tender, as a set: port id -> true.
static func tender_stops(stops: Array, size: int, reach: int) -> Dictionary:
	var out := {}
	for s in stops:
		if access(str(s), size, reach) == "tender":
			out[str(s)] = true
	return out


# The first stop the ship cannot get into at all, or "".
static func misfit(stops: Array, size: int, reach: int = 0) -> String:
	for s in stops:
		if not get_port(str(s)).is_empty() and str(s) != HOME and access(str(s), size, reach) == "":
			return str(s)
	return ""


# One port's berth fee for this ship: doubled where she lies at anchor and sends the tenders in, and nothing at all in
# the region where her hull is let in free, if there is one (scripts/hulls.gd).
static func berth_fee(port_id: String, size: int = 0, reach: int = 0, free: String = "") -> float:
	var p := get_port(port_id)
	if p.is_empty() or (free != "" and str(p["region"]) == free):
		return 0.0
	var fee: float = p["fee"]
	return fee * (TENDER_FEE if access(port_id, size, reach) == "tender" else 1.0)


# Total berth fees for every port call on the itinerary (the home port is free to return to).
# With the ship's size and her tenders' reach, ports entered by tender count double.
static func itinerary_fees(stops: Array, size: int = 0, reach: int = 0, free: String = "") -> float:
	var total := 0.0
	for s in stops:
		total += berth_fee(str(s), size, reach, free)
	return total


# How exciting the brochure sounds, roughly 0..100.
#   + average port appeal (a repeat visit to the same port only counts 40%)
#   + variety: each extra region and each different port
#   - every sea day beyond two in a row (passengers get cabin fever)
static func itinerary_appeal(stops: Array) -> float:
	if stops.is_empty():
		return 10.0      # a cruise to nowhere: it is, at least, a boat
	var seen := {}
	var regions := {}
	var appeal_sum := 0.0
	var visits := 0
	for s in stops:
		var id: String = str(s)
		var p := get_port(id)
		if p.is_empty():
			continue
		var a: float = float(p["appeal"])
		if seen.has(id):
			a *= 0.4
		seen[id] = true
		regions[p["region"]] = true
		appeal_sum += a
		visits += 1
	if visits == 0:
		return 10.0
	var score := appeal_sum / float(visits) * 6.0            # 0..60
	score += float(mini(seen.size(), 5)) * 4.0                # up to 20 for different ports
	score += float(regions.size() - 1) * 10.0                 # up to 20 for different regions
	# Cabin fever: find runs of consecutive sea days and punish the long ones.
	var run := 0
	for d in plan_days(stops):
		var day: Dictionary = d
		if day["type"] == "sea":
			run += 1
			if run > 2:
				score -= 6.0
		else:
			run = 0
	return clampf(score, 0.0, 100.0)


# What to multiply the normal ticket price by for this itinerary: 0.8 (dull) to 1.6 (dream trip).
# Better appeal and longer cruises both push it up.
static func suggested_ticket_multiplier(stops: Array) -> float:
	var days := plan_days(stops).size()
	var m := 0.7 + itinerary_appeal(stops) / 100.0 * 0.9
	return clampf(m, 0.8, 1.6)


# "" if the itinerary can be sailed, otherwise a short reason to show the player.
# `unlocked` is an Array of port ids the player owns berthing rights for; `beds` is ship size: the people she
# can carry (the smaller of her beds and her lifeboat seats), not beds nobody may sell. `reach` is how much
# too big for a port she may be and still call, by tender.
static func validate(stops: Array, unlocked: Array, beds: int, reach: int = 0) -> String:
	for s in stops:
		var id: String = str(s)
		var p := get_port(id)
		if p.is_empty():
			return "Nobody can find '%s' on the chart. Not even the captain." % id
		var pname: String = p["name"]
		if id == HOME:
			return "%s is where you live. That is not a holiday." % pname
		if not unlocked.has(id):
			return "%s will not let you in yet. Buy berthing rights first." % pname
		var max_beds: int = p["max_beds"]
		if access(id, beds, reach) == "":
			return "Your ship carries %d and will not fit in %s (max %d). The harbour master laughed." % [beds, pname, max_beds]
	var days := plan_days(stops).size()
	if days > MAX_DAYS:
		return "%d days is too long. Passengers have jobs, allegedly. Maximum %d." % [days, MAX_DAYS]
	return ""
