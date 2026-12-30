extends RefCounted
# Cruise Shipulator - the captain who sails for a Season (scripts/season.gd): --season=<card> --prepare.
#
# Before each cruise he does what a player holding that card would do, with the rights and the crew it takes, and when the
# Season is over he puts the route, the fares, the course and the crew back as he found them. It is how the cards are tuned:
# --season=<card> takes the same card every five cruises and prints a SEASON line for each.

const Ports = preload("res://scripts/ports.gd")

var g
var before := {}


func setup(game) -> void:
	g = game


func ready_for_sea() -> void:
	var s = g.season
	if not (g.autotest and s.on and s.auto != "" and s.prepare):
		return
	if s.card == "":
		put_back()
		s.home(g)
	if s.card == "":
		return
	if before.is_empty():
		before = {"stops": g.stops.duplicate(), "fare": g.prices.level("fare"), "course": g.weather.captain, "crew": {}}
		for role in g.WAGE:
			before["crew"][role] = g.count_crew(role)
	g.stops = before["stops"].duplicate()
	var did: Array = []
	var n: int = s.log.size()
	match s.card:
		"tour":
			var region: String = ["fjords", "tropics", "ruins"][n % 3] if s.total("regions", s.log) < 3 else ""
			did.append(route_to(region))
		"cold":
			did.append(route_to("fjords" if s.total("fjords", s.log) < s.need_of(s.current(), s.current()["conds"][0], s.size) else ""))
		"dry":
			if s.total("dry", s.log) < s.need_of(s.current(), s.current()["conds"][0], s.size):
				g.stops = []
				did.append("nowhere at all")
		"skeleton":
			did.append(cut_to(s.hands_allowed(g.bookings())))
		"people":
			g.prices.set_level("fare", s.CHEAP)
			did.append("tickets at Cheap")
		"quiet":
			hire_to("officer", ceili(g.total_beds() / 40.0) + 1)
		"shipshape":
			hire_to("engineer", ceili(g.total_beds() / 25.0) + 1)
		"net":
			g.weather.captain = ""
			g.refit.set_level("stabilisers", g.refit.max_level("stabilisers"))
			did.append("straight through")
	print("   SEASON PREP before cruise %d: %s, %s, crew %d" % [g.voyage + 1, s.card, ", ".join(PackedStringArray(did)), g.crew.size()])


func put_back() -> void:
	if before.is_empty():
		return
	g.stops = before["stops"]
	g.prices.set_level("fare", int(before["fare"]))
	g.weather.captain = before["course"]
	for role in before["crew"]:
		while g.count_crew(role) > int(before["crew"][role]):
			let_go(role)
		hire_to(role, int(before["crew"][role]))
	before = {}


func route_to(region: String) -> String:
	# The port of this region she fits best alongside, or by tender. "" is the route she had.
	if region == "":
		return "the usual route"
	var pick := ""
	var how := ""
	for p in Ports.PORTS:
		var id: String = str(p["id"])
		var way: String = Ports.access(id, g.ship_size(), int(g.refit.value_at("tenders", g.refit.max_level("tenders"))))
		if str(p["region"]) == region and id != Ports.HOME and way != "" and (pick == "" or (way == "berth" and how == "tender") or (way == how and float(p["appeal"]) > float(Ports.get_port(pick)["appeal"]))):
			pick = id
			how = way
	if pick == "":
		return "nowhere in the %s takes her" % region
	if how == "tender":
		g.refit.set_level("tenders", g.refit.max_level("tenders"))
	if not g.unlocked.has(pick):
		g.unlocked.append(pick)
	g.stops = [pick]
	return "to %s" % str(Ports.get_port(pick)["name"])


func hire_to(role: String, n: int) -> void:
	while g.count_crew(role) < n:
		g.hire(role)


func let_go(role: String) -> void:
	for i in range(g.crew.size() - 1, -1, -1):
		if g.crew[i].role == role:
			g.dismiss(g.crew[i])
			return


func cut_to(n: int) -> String:
	# Skeleton Crew: enough engineers and cleaners to keep her in one piece, a Master-at-Arms for every eighty, and stewards for
	# as many rooms as the rest will open. Letting the engineers go instead costs far more than a Gift Shop with nobody in it.
	var size: float = g.ship_size()
	var keep := {"engineer": roundi(size / 35.0), "cleaner": roundi(size / 26.0), "officer": ceili(size / 80.0)}
	keep["steward"] = maxi(1, n - int(keep["engineer"]) - int(keep["cleaner"]) - int(keep["officer"]))
	for role in keep:
		while g.count_crew(role) > int(keep[role]):
			let_go(role)
	for role in ["engineer", "cleaner"]:      # and a hand swapped for a hand, if she was short of either
		while g.count_crew(role) < int(keep[role]) and g.crew.size() < n:
			g.hire(role)
	for role in ["officer", "cleaner", "engineer", "steward"]:      # still too many, on a small ship: but she cannot sail with no steward
		while g.crew.size() > n and g.count_crew(role) > 1:
			let_go(role)
	return "%d hands for %d aboard: %d stewards, %d cleaners, %d engineers, %d officers" % [g.crew.size(), g.bookings(), g.count_crew("steward"), g.count_crew("cleaner"), g.count_crew("engineer"), g.count_crew("officer")]
