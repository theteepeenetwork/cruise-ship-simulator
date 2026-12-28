extends RefCounted
# Cruise Shipulator - wear, breakdowns and what the ship's engineer does about them.
#
# Every room that serves passengers wears a little with each visit. At 100 it is out
# of order and shut until an engineer mends it, or until the shipyard does at the end
# of the cruise and sends a bill. The game (game.gd) owns the rooms and the crew; the
# numbers, the sums and the words live here. A room is anything with a `type` and a
# `wear` (scripts/room.gd).

# Wear added by one visit, by room type. Rooms not listed never wear out: cabins,
# check-in, the crew mess and the tour desk. Set so that on a 40-bed ship the toilets
# go early in the third cruise, the buffet halfway through it, the bar and pool near
# its end and the theatre in the fourth: not all on the same morning.
const WEAR := {"toilet": 0.8, "buffet": 0.5, "bar": 0.5, "pool": 0.9, "theatre": 0.5, "shop": 0.6, "boutique": 0.5, "casino": 0.6}
const WORN := 40.0            # an engineer bothers with a room from here
const SHAKY := 75.0
const BROKEN := 100.0
const SERVICE_TIME := 4.0     # seconds to service a room that still works
const MEND_MULT := 3.0        # a broken one takes this many times longer
const YARD_FEE := 200.0       # what the shipyard charges for each broken room it mends
const CALLOUT_FEE := 350.0   # the yard will come out to you at sea, for a consideration
const SULK := 15.0            # seconds before a passenger turned away by the sign tries again
const HIT := 2.0              # what being turned away does to their mood

# One of these goes out on the tannoy for each breakdown. {room} {is} {has} are filled in.
const LINES := [
	"{room} {is} out of order. It was fine until people started using it.",
	"{room} {has} broken down. Passengers are asked not to help.",
	"{room} {has} stopped working, in sympathy with nobody in particular.",
	"We regret that {room} {is} out of order. Somebody has already tried turning it off and on again.",
	"{room} {has} given up. The management knows the feeling.",
	"{room} {is} out of order. Please do not kick it. That is the engineer's job.",
	"{room} {has} packed in. A sign has been hung on it, which is the first stage of repair.",
]


static func wears(type: String) -> bool:
	return WEAR.has(type)


static func broken(r) -> bool:
	return r.wear >= BROKEN


static func use(r) -> bool:
	# One more visit. True at the moment the room gives up, and only then.
	if not WEAR.has(r.type) or r.wear >= BROKEN:
		return false
	r.wear = minf(BROKEN, r.wear + float(WEAR[r.type]))
	return r.wear >= BROKEN


static func visits_to_break(type: String) -> int:
	return ceili(BROKEN / float(WEAR[type])) if WEAR.has(type) else 0


static func urgency(r, dist: float) -> float:
	# How much an engineer wants to go there: broken rooms first, then the most worn,
	# nearer for preference. -INF means leave it alone.
	if not WEAR.has(r.type) or r.wear < WORN:
		return -INF
	return r.wear + (1000.0 if r.wear >= BROKEN else 0.0) - dist * 0.5


static func fix_time(r, mult: float = 1.0) -> float:
	return SERVICE_TIME * (MEND_MULT if r.wear >= BROKEN else 1.0) * mult


static func condition(r) -> float:
	return clampf(BROKEN - r.wear, 0.0, 100.0)


static func word(r) -> String:
	if r.wear >= BROKEN:
		return "Out of order"
	if r.wear >= SHAKY:
		return "On its last legs"
	if r.wear >= WORN:
		return "Rattling a bit"
	return "Shipshape"


static func count_worn(rooms: Array) -> int:
	var n := 0
	for r in rooms:
		if WEAR.has(r.type) and r.wear >= WORN:
			n += 1
	return n


static func count_broken(rooms: Array) -> int:
	var n := 0
	for r in rooms:
		if WEAR.has(r.type) and r.wear >= BROKEN:
			n += 1
	return n


static func count_wearing(rooms: Array) -> int:
	var n := 0
	for r in rooms:
		if WEAR.has(r.type):
			n += 1
	return n


static func yard(rooms: Array) -> Array:
	# Back in the home port: the shipyard mends what is broken, and only that.
	# Returns the rooms it mended.
	var done: Array = []
	for r in rooms:
		if WEAR.has(r.type) and r.wear >= BROKEN:
			r.wear = 0.0
			done.append(r)
	return done


static func the(room_name: String) -> Dictionary:
	# "The Toilets are", "The Bar is".
	var many: bool = room_name.ends_with("s")
	return {"room": "The " + room_name, "is": "are" if many else "is", "has": "have" if many else "has"}


static func line(pick: int, room_name: String, engineers: int) -> String:
	var t: String = str(LINES[posmod(pick, LINES.size())]).format(the(room_name))
	if engineers == 0:
		t += " There is no engineer aboard to mend it."
	return t


static func grumble(room_name: String) -> String:
	return "{room} {is} out of order!".format(the(room_name))


static func yard_line(names: Array) -> String:
	var bill: int = int(names.size() * YARD_FEE)
	if names.size() == 1:
		return "The shipyard has mended the %s and sent a bill for $%d. They sucked their teeth first, at no extra charge." % [names[0], bill]
	return "The shipyard has mended %d broken rooms at $%d each: $%d in all. An engineer aboard would have been cheaper, and they said so." % [names.size(), int(YARD_FEE), bill]


static func hint(rooms: Array, engineers: int) -> String:
	# For the Crew button and the forecast: worn rooms and nobody to see to them.
	if engineers > 0:
		return ""
	var worn: int = count_worn(rooms)
	if worn == 0:
		return ""
	return "%s wearing out and there is no engineer aboard. What breaks stays broken until the shipyard mends it, at $%d a room." % ["One room is" if worn == 1 else "%d rooms are" % worn, int(YARD_FEE)]
