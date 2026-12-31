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
# The Sick Bay sees few visitors and each one is hard on it: fifty patients and it is done.
# The Spa and the Captain's Table (scripts/luxury.gd) see few as well: a Spa lasts some 110 treatments and a table nine evenings.
const WEAR := {"toilet": 0.8, "buffet": 0.5, "bar": 0.5, "pool": 0.9, "theatre": 0.5, "shop": 0.6, "boutique": 0.5, "casino": 0.6, "sickbay": 2.0, "spa": 0.9, "table": 1.4}
const WORN := 40.0            # an engineer bothers with a room from here
const SHAKY := 75.0
const BROKEN := 100.0
const SECS_PER_POINT := 0.7   # an engineer takes this long over each point of wear, in a room of six tiles
const ROOM_TILES := 6.0      # the size of a Bar. Bigger rooms take longer in proportion, smaller ones less
const SIZE_SHARE := 0.5      # how much of the job grows with the room: the rest is finding the spanner
const MEND_EXTRA := 10.0     # seconds more for a broken one, most of them spent looking at it
const NEARLY := 8.0           # a mend this close to done is worth waiting outside for
const BEDS_EACH := 60         # one engineer keeps up with a ship of about this many beds
const TUNED := 0.80           # with an engineer aboard the engines are kept in tune: the fuel each bed burns, times this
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
# With no engineer aboard the tannoy also says what can be done about it: once a cruise for an
# ordinary room, and every time for the last place aboard to eat, to go or to be amused.
const NOBODY := " There is no engineer aboard to mend it."
const OFFER := " There is no engineer aboard: click the room to call the shipyard out for $%d."
const LAST := {
	"loo": "{room} {is} out of order and there are no others. There is no engineer aboard: click the room to call the shipyard out for $%d, or cross your legs.",
	"food": "{room} {is} out of order and nothing else aboard serves food. There is no engineer aboard: click the room to call the shipyard out for $%d, or brace for mutiny.",
	"fun": "{room} {is} out of order and there is nothing else aboard to do. There is no engineer aboard: click the room to call the shipyard out for $%d, or settle in for a sulk.",
}


static func fuel_mult(engineers: int) -> float:
	# One engineer is enough to keep the engines in tune; a second finds nothing left to tighten.
	return TUNED if engineers > 0 else 1.0


static func wears(type: String) -> bool:
	return WEAR.has(type)


static func broken(r) -> bool:
	return r.wear >= BROKEN


static func use(r, mult: float = 1.0) -> bool:
	# One more visit. True at the moment the room gives up, and only then. mult: what her hull makes of it (scripts/hulls.gd).
	if not WEAR.has(r.type) or r.wear >= BROKEN:
		return false
	r.wear = minf(BROKEN, r.wear + float(WEAR[r.type]) * mult)
	return r.wear >= BROKEN


static func visits_to_break(type: String) -> int:
	return ceili(BROKEN / float(WEAR[type])) if WEAR.has(type) else 0


static func urgency(r, dist: float) -> float:
	# How much an engineer wants to go there: broken rooms first, then the most worn,
	# nearer for preference. -INF means leave it alone.
	if not WEAR.has(r.type) or r.wear < WORN:
		return -INF
	return r.wear + (1000.0 if r.wear >= BROKEN else 0.0) - dist * 0.5


static func size_mult(r) -> float:
	# A Bar is 1. Toilets 0.83, a Buffet 1.5, a Pool 1.83, a Theatre 2.17.
	return (1.0 - SIZE_SHARE) + SIZE_SHARE * float(r.rect.get_area()) / ROOM_TILES


static func fix_time(r, mult: float = 1.0) -> float:
	# The more worn, the longer the job: a service at 40 is quick, one left to 90 is an afternoon.
	return (r.wear * SECS_PER_POINT * size_mult(r) + (MEND_EXTRA if r.wear >= BROKEN else 0.0)) * mult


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


static func count_shaky(rooms: Array) -> int:
	# On their last legs or already gone: the ones a cruise with no engineer will finish off.
	var k := 0
	for r in rooms:
		if WEAR.has(r.type) and r.wear >= SHAKY:
			k += 1
	return k


static func lasting(r, engineers: int) -> float:
	# For the forecast: how much of the coming cruise this room will be open for. With an
	# engineer aboard, all of it. With none, a shaky room is good for about half and a broken one for nothing.
	if engineers > 0 or not WEAR.has(r.type) or r.wear < SHAKY:
		return 1.0
	return 0.0 if r.wear >= BROKEN else 0.5


static func yard_guess(rooms: Array, engineers: int) -> float:
	# For the forecast: what the shipyard is likely to charge at the end of the coming cruise.
	# With an engineer aboard, nothing: mending is what the wage is for. With none, every room
	# already shaky or broken will be on the bill. Rooms in better shape may hold, and are not guessed at.
	if engineers > 0:
		return 0.0
	return count_shaky(rooms) * YARD_FEE


static func the(room_name: String) -> Dictionary:
	# "The Toilets are", "The Bar is".
	var many: bool = room_name.ends_with("s")
	return {"room": "The " + room_name, "is": "are" if many else "is", "has": "have" if many else "has", "its": "their" if many else "its"}


static func line(pick: int, room_name: String, engineers: int, first: bool = false, last_for: String = "", fee: float = CALLOUT_FEE) -> String:
	# fee: what the call-out costs this ship (less with a Helipad: scripts/follies.gd). first: the first breakdown of the cruise. last_for: the need ("food", "loo") this room was the last one open for, or "".
	if engineers == 0 and LAST.has(last_for):
		return (str(LAST[last_for]) % int(fee)).format(the(room_name))
	var t: String = str(LINES[posmod(pick, LINES.size())]).format(the(room_name))
	if engineers == 0:
		t += (OFFER % int(fee)) if first else NOBODY
	return t


static func wont_last(r) -> bool:
	# On its last legs already, or wearing fast enough that another cruise like the last one will finish it.
	# wear_from is the wear it sailed with (scripts/room.gd), or -1 when nobody knows.
	if not WEAR.has(r.type):
		return false
	if r.wear >= SHAKY:
		return true
	return r.wear_from >= 0.0 and r.wear > r.wear_from and r.wear + (r.wear - r.wear_from) >= BROKEN


static func board_line(names: Array, shaky: bool) -> String:
	# Said on the first press of Board with no engineer aboard and something that will not see out the cruise.
	var what: String = "{room} {is} on {its} last legs" if shaky else "{room} will not see out another cruise like the last one"
	if names.size() == 1:
		what = what.format(the(str(names[0])))
	else:
		what = ("%d rooms are on their last legs" if shaky else "%d rooms will not see out another cruise like the last one") % names.size()
	return "%s%s there is no engineer aboard. Hire one in the Purser's Office, or press Board again and hope." % [what, " and" if shaky else ", and"]


static func grumble(room_name: String) -> String:
	return "{room} {is} out of order!".format(the(room_name))


static func no_credit(fee: float = CALLOUT_FEE) -> String:
	return "The shipyard will not launch the launch for less than $%d, cash. The till disagrees." % int(fee)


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
