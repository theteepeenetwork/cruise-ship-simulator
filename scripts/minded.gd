extends RefCounted
# Cruise Shipulator - what the Gazette minded: where the passengers' mood went, by cause, and what would put it right.
#
# The game hands in every point of mood lost as it is lost (add() from step_pax() and step_queue(), hear() from complain()):
# only what was really taken off somebody, so a passenger already as cross as can be costs nothing more. It is a tally and
# nothing else: no dice, and nobody's mood is touched. When the cruise ends the report names the three dearest causes in
# points a head, each with a remedy; the Purser (scripts/advice.gd) uses the same remedies when his own list is empty.
# A remedy that costs money is always something the ship can really have: it comes from the Purser's own rules.
# Kept for the last cruise only, and not saved.

const Hulls = preload("res://scripts/hulls.gd")
const Sickbay = preload("res://scripts/sickbay.gd")
const Order = preload("res://scripts/order.gd")
const Engineering = preload("res://scripts/engineering.gd")
const Provisions = preload("res://scripts/provisions.gd")

const FOOD := 0
const LOO := 1
const BORED := 2
const TIRED := 3
const QUEUES := 4
const CRUSH := 5
const SINGING := 6
const DIRT := 7
const SICK := 8
const BOARDING := 9
const TRIPS := 10
const N := 11
const NAMES := ["Hungry", "Caught short", "Bored", "Tired", "Queues and shut doors", "Crush", "Singing", "Dirt and breakdowns", "Sickness and weather", "Boarding", "Prices, shops and coaches"]
const THE := ["being hungry", "being caught short", "being bored", "being tired", "the queues and shut doors", "the crush", "the singing", "the dirt and breakdowns", "the sickness and weather", "the boarding", "the prices, shops and coaches"]
const NEEDS := {"food": FOOD, "loo": LOO, "fun": BORED, "rest": TIRED, "shop": TRIPS}
const SERVED_BY := {FOOD: ["buffet"], LOO: ["toilet"], BORED: ["bar", "pool", "theatre", "casino"]}
const SHELVES := {"food": FOOD, "drink": BORED, "gifts": TRIPS}
const WANTS := {"buffet": FOOD, "toilet": LOO, "fun": BORED}      # and which cause a shortage in "The ship wants" is behind
const FAULTY := 0.5             # turned away by a sign on the door, or an empty shelf, half as many times as there were people: that is the trouble, and not the number of rooms
const IN_LINE := 0.13           # of the mood lost to full bladders, this much lost outside a Toilets door, or on a small ship another Toilets is no help: on 72 beds it is 7 to 13 in 100, and a fifth changed nothing
const LONG_WALK := 100          # beds: past this one more is always a help, for being nearer. Careers that stopped building them at 200 rated one or two points worse
const BEDS_A_SINGER := 70.0     # a Master-at-Arms for this many beds: a third on 72 beds, and a fourth on 200, made no difference that could be measured
const BEDS_A_CLEANER := 12.0    # and what the Spotless Voyage does with cleaners
const HEAD := "What the Gazette minded:"
const NAMED := 3
const LEAST := 1.0              # points a head: less than this is not worth the ink

# Which cause a complaint belongs to, by what is in the words. The first that matches; a poor show is a dull evening.
const WORDS := [["lift", CRUSH], ["queue for the stairs", CRUSH], ["Can't get to", CRUSH], ["crush", CRUSH], ["out of order", DIRT], ["Disgusting", DIRT], ["is closed", QUEUES], ["Queue for", QUEUES],
	["Check-in", BOARDING], ["check-in", BOARDING], ["trip ashore", TRIPS], ["xcursion", TRIPS], ["coach", TRIPS], ["robbery", TRIPS], ["Captain's Table", FOOD], ["No food", FOOD], ["No toilets", LOO], ["No a lie down", TIRED], ["No shops", TRIPS],
	["for food", FOOD], ["for toilets", LOO], ["for a lie down", TIRED]]

var sum := PackedFloat64Array()
var in_line := 0.0              # and how much of what was lost to full bladders was lost standing in the queue
var kinds := {}                 # complaint -> cause, looked up once
var heads := 0                  # aboard last cruise: 0 until there has been one since the game was opened
var tops: Array = []            # the dearest causes of the last cruise, dearest first: [cause, points a head]
var rooms_then := 0             # the ship as she came home: once something has been bought he waits to see what it does
var crew_then := 0
var bare := {FOOD: 0, BORED: 0}      # customers last cruise who found no food, and no drink


func _init() -> void:
	sum.resize(N)


func sail() -> void:
	sum.fill(0.0)
	in_line = 0.0


func want(need: String, points: float, queueing: bool) -> void:
	# Desperate for something, and whether they were at least standing outside it.
	sum[NEEDS[need]] += points
	if queueing and need == "loo":
		in_line += points


func add(cause: int, points: float) -> void:
	sum[cause] += points


func hear(text: String, points: float) -> void:
	if points <= 0.0 or text == Order.COMPLAINT:      # singing has a tally of its own in the game, verse by verse
		return
	if not kinds.has(text):
		kinds[text] = kind(text)
	sum[kinds[text]] += points


func kind(text: String) -> int:
	if text == Sickbay.COMPLAINT:
		return SICK
	for line in Provisions.COMPLAINTS:      # an empty shelf: a buffet with nothing in it is hunger, whatever words the passenger found for it
		if Provisions.COMPLAINTS[line].has(text):
			return SHELVES[line]
	for w in WORDS:
		if text.contains(w[0]):
			return w[1]
	return BORED


func close(g) -> void:
	# The cruise is over: the sums, and the ship they are about.
	sum[SINGING] = g.v_rowdy_mood
	heads = maxi(1, g.v_n)
	rooms_then = g.rooms.size()
	crew_then = g.crew.size()
	bare = {FOOD: int(g.prov.stats["missed"]["food"]), BORED: int(g.prov.stats["missed"]["drink"])}
	tops = []
	for i in N:
		if sum[i] / heads >= LEAST:
			tops.append([i, sum[i] / heads])
	tops.sort_custom(func(a, b): return a[1] > b[1])


func forget() -> void:
	# Another ship has been loaded: what this one's passengers minded is not in the file.
	heads = 0
	tops = []
	bare = {FOOD: 0, BORED: 0}
	sum.fill(0.0)
	in_line = 0.0


func report(g) -> String:
	if tops.is_empty():
		return ""
	var t := HEAD + "\n"
	for i in mini(NAMED, tops.size()):
		t += "  %s: %s. %s\n" % [NAMES[tops[i][0]], points_text(tops[i][1]), remedy(g, tops[i][0])["text"]]
	return t


func points_for(want: String) -> float:
	# What going short of this ("The ship wants") cost last cruise, in points a head.
	return sum[WANTS[want]] / heads if heads > 0 and WANTS.has(want) else 0.0


func aside(text: String) -> String:
	# For the loudest complaint on the report, when its cause is not one of the three above it: what it really cost. A crush is
	# grumbled about by everybody who walks through one, and costs them next to nothing.
	var cause: int = SINGING if text == Order.COMPLAINT else kind(text)
	if heads == 0 or tops.slice(0, NAMED).any(func(t): return t[0] == cause):
		return ""
	return " (loud, but it cost %s)" % (points_text(sum[cause] / heads) if sum[cause] / heads >= LEAST else "less than a point a head")


static func points_text(p: float) -> String:
	return "1 point a head" if roundi(p) == 1 else "%d points a head" % roundi(p)


# ---------------------------------------------------------------- the remedies
func remedy(g, cause: int) -> Dictionary:
	# {text, item}: a thing to buy ("A Theatre, $5,000, would help.") if the ship can have one, or something to do.
	var a: Dictionary = cure(g, cause)
	if a.is_empty():
		return {"text": habit(g, cause), "item": {}}
	var name: String = str(a["name"])
	return {"text": "%s, %s%s, would help." % [name.substr(0, 1).to_upper() + name.substr(1), g.advice.price_text(a), str(a.get("where", ""))], "item": a}


func cure(g, cause: int) -> Dictionary:
	var adv = g.advice
	var tries: Array = []
	if SERVED_BY.has(cause) and signs(g, SERVED_BY[cause], true) >= FAULTY * heads:      # there were enough of them, and they did not work
		tries = [adv.rule.bind(g, "engineer"), hand.bind(g, "engineer", "another engineer", Hulls.engineer_beds(g, adv.BEDS_AT_MOST))]
		for t in tries:
			var a: Dictionary = t.call()
			if not a.is_empty():
				return a
	if starved(cause):      # and enough of them, with nothing to serve
		return adv.rule(g, "stores")
	match cause:
		FOOD:
			tries = [adv.want.bind(g, "buffet"), adv.rule.bind(g, "hold"), adv.rule.bind(g, "relief"), more.bind(g, "buffet")]
		LOO:
			tries = [adv.want.bind(g, "toilet")]
			if g.ship_size() > LONG_WALK or in_line >= IN_LINE * sum[LOO]:
				tries.append(more.bind(g, "toilet"))
		BORED:
			tries = [adv.rule.bind(g, "theatre"), adv.want.bind(g, "fun"), adv.rule.bind(g, "week"), adv.rule.bind(g, "relief")]
		TIRED:
			tries = [adv.rule.bind(g, "stairs"), adv.rule.bind(g, "corridor")]
		QUEUES:
			tries = [adv.rule.bind(g, "steward"), adv.rule.bind(g, "relief"), more.bind(g, worst(g))]
			if signs(g, g.STAFFED, false) > walkouts(g) and g.count_crew("steward") <= adv.staffed_rooms(g):      # shut doors rather than queues, on a ship too small for the rule about relief
				tries.insert(2, hand.bind(g, "steward", "a relief steward"))
		CRUSH:
			tries = [adv.rule.bind(g, "stairs"), adv.rule.bind(g, "corridor")]
		SINGING:
			tries = [adv.rule.bind(g, "officer"), hand.bind(g, "officer", "another Master-at-Arms", BEDS_A_SINGER)]
		DIRT:
			tries = [adv.rule.bind(g, "engineer"), adv.rule.bind(g, "cleaner"), yard.bind(g, "sanitation")] if g.wear_on else [adv.rule.bind(g, "cleaner"), yard.bind(g, "sanitation")]
			tries.append(hand.bind(g, "cleaner", "another cleaner", BEDS_A_CLEANER))
		SICK:
			tries = [adv.rule.bind(g, "sickbay"), yard.bind(g, "stabilisers") if g.weather.v_rough > 0 else yard.bind(g, "sanitation")]
		BOARDING:
			tries = [adv.rule.bind(g, "checkin"), adv.rule.bind(g, "gangway")]
		TRIPS:
			tries = []
	for t in tries:
		var a: Dictionary = t.call()
		if not a.is_empty():
			return a
	return {}


func starved(cause: int) -> bool:
	return bare.has(cause) and heads > 0 and int(bare[cause]) >= FAULTY * heads


static func signs(g, types, broken: bool) -> int:
	# How many times last cruise somebody walked to a room of these kinds and read OUT OF ORDER on the door, or CLOSED.
	var n := 0
	for t in types:
		var name: String = str(g.DEFS[t]["name"])
		n += int(g.complaints.get(Engineering.grumble(name) if broken else "The %s is closed!" % name, 0))
	return n


static func walkouts(g) -> int:
	var n := 0
	for r in g.rooms:
		n += r.giveups
	return n


static func worst(g) -> String:
	# The kind of room most people gave up queueing for.
	var by := {}
	for r in g.rooms:
		by[r.type] = int(by.get(r.type, 0)) + r.giveups
	var pick := ""
	for t in by:
		if by[t] > 0 and (pick == "" or by[t] > by[pick]):
			pick = t
	return pick


static func more(g, type: String) -> Dictionary:
	# One more of a room, only where there is clear deck for it today.
	if type == "" or not g.lux.may_build(g, type) or g.advice.spot(g, type).is_empty():
		return {}
	var name: String = str(g.DEFS[type]["name"])
	return g.advice.item("minded", ("more " if name.ends_with("s") else "another ") + name, float(g.DEFS[type]["cost"]), "", "build:" + type, ["build", type])


static func hand(g, role: String, name: String, beds_each: float = 0.0) -> Dictionary:
	# One more of a trade, up to one for every so many beds: past that another would only be in the way.
	if beds_each > 0.0 and g.count_crew(role) >= ceili(g.ship_size() / beds_each):
		return {}
	return g.advice.item("minded", name, float(g.WAGE[role]), "", "crew:" + role, ["hire", role], true)


static func yard(g, up: String) -> Dictionary:
	if g.refit.is_maxed(up):
		return {}
	return g.advice.item("minded", str(g.refit.get_upgrade(up)["name"]), g.refit.next_cost(up), "", "dock", ["refit", up])


func habit(g, cause: int) -> String:
	# Nothing to buy for it: something to do.
	if starved(cause):
		var ashore: String = g.advice.shop_stop(g)
		return "The shelves ran bare. Fill the hold before she sails%s." % (", and again at " + ashore if ashore != "" else "")
	match cause:
		FOOD:
			return "Fill the hold before she sails, and keep the Buffets staffed."
		LOO:
			return "There are enough of them, and a long way off. Put the next ones near the Buffets."
		BORED:
			return "A shorter trip would help: they run out of things to do before you run out of sea."
		TIRED:
			return "Keep a clear way from the fun to the Cabins."
		QUEUES:
			var t: String = worst(g)
			return ("The %s had the worst of it, and no clear deck for more." % str(g.DEFS[t]["name"])) if t != "" else "Give the stewards somewhere to sit down: a Crew Mess near the work."
		CRUSH:
			return "Leave more deck clear outside the busiest doors."
		SINGING:
			return "Something to do that is not the Bar: a good show empties it."
		DIRT:
			return "Spread the busiest rooms out, so the cleaners pass them all."
		SICK:
			return "Go round the next storm." if g.weather.v_rough > 0 else "Cleaner Toilets make fewer invalids."
		BOARDING:
			return "Fewer walls between the gangway and the desks."
	return "Book gentler excursions, and look at the price list."
