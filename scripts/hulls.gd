extends RefCounted
# Cruise Shipulator - the hulls a captain can command (The Next Ship).
#
# One small table, and the only place in the game that says what one hull does differently from another. The game keeps
# the id of the hull she sails ("" is the first ship, whose every figure is the plain one, so a save from before there was
# a choice sails exactly as she did) and asks here: num() for a multiplier or a figure, can() for a yes or no, caps() for
# what the yard will not sell her, and the few sums below. Retiring a ship and choosing the next is scripts/hall.gd;
# what each one looks like is scripts/hull_art.gd.

const Ports = preload("res://scripts/ports.gd")

const FIRST := ""
const FOR_SALE := ["duchess", "grimsby", "reluctant"]
const PLAIN := {
	"fare": 1.0,          # what a ticket sells for, times this
	"rep": 60.0,          # the reputation she starts with
	"fuel": 1.0,          # what each bed burns in a day, times this
	"wear": 1.0,          # what a visit does to a room, times this
	"queasy": 1.0,        # the share of passengers rough water turns green, times this: at nothing, rough seas cost no mood
	"pool": 1.0,          # what a Pool is worth to whoever is in it, times this
	"cool": 1.0,          # bookings on a route whose every call is in the region below, times this
	"cool_region": "",
	"free_region": "",    # berths cost nothing here
	"second_deck": true,  # may an upper deck be built on her?
	"fitted": false,      # does she come with one?
	"lifts": [],          # and with these lifts
	"caps": {},           # Dry Dock upgrade -> the most levels of it she can take
	"caps_text": {},      # and what the yard says when she has them
	"short_text": [],     # upgrades whose second promise is no use to her
	"tour_decks": "report_decks",      # which of the tour's words about a second deck are true of her (scripts/guide.gd)
}
const TABLE := {
	"": {"name": "Adequate", "kind": "Your first ship", "gives": [], "takes": [], "line": "She did what it said in the brochure, and she did it for longer than anybody expected."},
	"duchess": {"name": "Duchess of Drizzle", "kind": "Paddle steamer, retired twice already",
		"gives": ["Fares a quarter higher: people pay for brass", "Starts at 70 reputation"],
		"takes": ["No upper deck: the paddles are in the way", "Seats stop at 110"],
		"line": "Two paddles, a brass band's worth of brass, and a list to port that is said to be charming.",
		"no_deck": "The Duchess takes no second deck. The paddle boxes are in the way, and so is her dignity.",
		"tour_decks": "report_one_deck", "fare": 1.25, "rep": 70.0, "second_deck": false, "caps": {"lifeboats": 3}, "caps_text": {"lifeboats": "The Duchess has davits for no more"}},
	"grimsby": {"name": "Spirit of Grimsby", "kind": "Car ferry, formerly",
		"gives": ["Upper deck already there, with two lifts", "Nothing to pay for either"],
		"takes": ["Rooms wear out half as fast again", "Fuel costs half as much again"],
		"line": "Built for lorries. The bow still opens, and nobody has found the switch that stops it.",
		"tour_decks": "report_decks_fitted", "wear": 1.5, "fuel": 1.5, "fitted": true, "lifts": [Vector2i(20, 12), Vector2i(8, 6)]},
	"reluctant": {"name": "Reluctant", "kind": "Icebreaker, by nature and by name",
		"gives": ["Rough seas turn nobody green", "Berths in the fjords are free"],
		"takes": ["Tropical calls draw a quarter fewer bookings", "Pools are half the fun: nobody packs trunks", "Fares a tenth lower: it is an icebreaker"],
		"line": "She has never wanted to go anywhere, and nothing has ever been able to stop her.",
		"queasy": 0.0, "pool": 0.5, "fare": 0.9, "cool": 0.75, "cool_region": "tropics", "free_region": "fjords", "short_text": ["stabilisers"]},
}


static func find(id: String) -> Dictionary:
	# The whole line of the table for a hull, the plain figures filled in. An id nobody knows is the first ship.
	return PLAIN.merged(TABLE[id if TABLE.has(id) else FIRST], true)


static func known(id) -> String:
	return str(id) if id is String and TABLE.has(id) else FIRST


static func title(id: String) -> String:
	return str(find(id)["name"])


static func num(g, key: String) -> float:
	return float((TABLE[g.hull] as Dictionary).get(key, PLAIN[key]))


static func can(g, key: String) -> bool:
	return bool((TABLE[g.hull] as Dictionary).get(key, PLAIN[key]))


static func text(g, key: String) -> String:
	return str((TABLE[g.hull] as Dictionary).get(key, PLAIN.get(key, "")))


static func fit(refit, id: String) -> void:
	# Tell the Dry Dock what this hull will take.
	var h: Dictionary = find(id)
	refit.fit_to(h["caps"], h["caps_text"], h["short_text"])


# ---------------------------------------------------------------- the sums
static func draw_of(id: String, stops: Array) -> float:
	# What the route does to her bookings: a call in the region that does not suit her counts for its share of the calls.
	var h: Dictionary = find(id)
	if float(h["cool"]) == 1.0 or stops.is_empty():
		return 1.0
	var n := 0
	for s in stops:
		n += 1 if str(Ports.get_port(str(s)).get("region", "")) == str(h["cool_region"]) else 0
	return lerpf(1.0, float(h["cool"]), n / float(stops.size()))


static func draw(g) -> float:
	return draw_of(g.hull, g.stops)


static func sea_legs(g) -> bool:
	# Does rough water leave everybody aboard exactly as they were?
	return num(g, "queasy") <= 0.0


static func port_note(id: String, region: String) -> String:
	# For the voyage planner, under a port: what this hull makes of it.
	var h: Dictionary = find(id)
	if region != "" and region == str(h["free_region"]):
		return "%s berths here for nothing." % h["name"]
	if region != "" and region == str(h["cool_region"]):
		return "%s draws a quarter fewer bookings here." % h["name"]
	return ""


static func fun(g, type: String) -> float:
	# How much of the usual fun a room of this kind is on her.
	return num(g, "pool") if type == "pool" else 1.0


static func engineer_beds(g, beds: float) -> float:
	# The beds an engineer looks after on her, where an ordinary hull gives him so many: fewer when her rooms wear faster.
	return beds / maxf(1.0, num(g, "wear"))


static func pays_berths(g) -> bool:
	# Is there a call on the route that charges her a berth fee? A Harbour Pilot has nothing to say otherwise.
	for s in g.stops:
		if str(Ports.get_port(str(s)).get("region", "")) != text(g, "free_region"):
			return true
	return false
