extends RefCounted
# Cruise Shipulator - Suites, and the people who book them.
#
# A Suite is a room the player chooses to build: the floor space of a Cabin Block,
# two beds instead of four, and a fare several times the ordinary one. The people
# who book it (passenger type "swell", in scripts/passenger_types.gd) spend twice
# as much aboard, will not stand in a queue or a dirty room for long, cannot abide
# singing in the corridors, and are listened to ashore: each one who goes home
# happy lifts the ship's name, and each one who goes home cross drags it down
# further than an ordinary passenger could. They book by reputation, more steeply
# than the cabins do, so a one-star ship sells none and a four-star ship sells out.
# The game (game.gd) owns the rooms and the passengers; the numbers, the sums and
# the words live here. With no Suite aboard none of this is ever consulted.

const PaxTypes = preload("res://scripts/passenger_types.gd")

const ROOM := "suite"           # the room's id in game.gd DEFS
const GUEST := "swell"          # the passenger type who books it
const BEDS := 2                 # guests to a Suite
# Bookings: the share of Suite beds that sell, by the ship's reputation.
const SELLS_FROM := 40.0        # at or below this nobody books a Suite (one and two stars)
const SELLS_OUT := 70.0         # from here every Suite is taken (four stars and up)
# What they are worth to the ship's name when they walk down the gangway.
const HAPPY_AT := 70.0          # this mood or better and they tell their friends
const CROSS_BELOW := 50.0       # worse than this and they tell everybody
const REP_UP := 1.0             # reputation gained for each happy one
const REP_DOWN := 3.0           # and lost for each cross one
const REP_CAP := 10.0           # the most one cruise's Suite guests can move the ship's name, either way
const REFUND := 1.0             # a furious Suite guest wants the whole fare back, where anyone else settles for half
# What they are like aboard, beyond the modifiers every passenger type has.
const ROWDY_MULT := 2.0         # singing in the corridor costs them this many times the mood it costs anyone else
const TRIP_MULT := 2.0          # ashore they take the private car: this many times the price of the coach seat
const COMPLAINT := "Can't get to my suite!"
const SOLD := "That Suite is sold, and its guests would notice. Wait until we're back in port."


static func is_guest(pax_type: String) -> bool:
	return pax_type == GUEST


static func fare_mult() -> float:
	# The premium on the ticket, which is the passenger type's own fare modifier.
	return float(PaxTypes.TYPES[GUEST]["fare"])


static func spend_mult() -> float:
	return float(PaxTypes.TYPES[GUEST]["spend"])


static func fare(ticket: float) -> float:
	return ticket * fare_mult()


static func fill(reputation: float) -> float:
	# Share of Suite beds that sell. Cabins go from a fifth full to full over eighty points of
	# reputation; Suites go from empty to full over thirty.
	return clampf((reputation - SELLS_FROM) / (SELLS_OUT - SELLS_FROM), 0.0, 1.0)


static func booked(beds: int, reputation: float) -> int:
	return clampi(int(round(beds * fill(reputation))), 0, maxi(0, beds))


static func verdict(mood: float) -> int:
	# 1 went home happy, -1 went home cross, 0 nothing to write home about.
	if mood >= HAPPY_AT:
		return 1
	return -1 if mood < CROSS_BELOW else 0


static func rep_swing(happy: int, cross: int) -> float:
	# What a cruise's Suite guests do to the ship's reputation between them.
	return clampf(happy * REP_UP - cross * REP_DOWN, -REP_CAP, REP_CAP)


static func rowdy_mult(pax_type: String) -> float:
	return ROWDY_MULT if pax_type == GUEST else 1.0


static func trip_mult(pax_type: String) -> float:
	return TRIP_MULT if pax_type == GUEST else 1.0


static func extra_income(guests: int, ticket: float, days: int, spend_each_day: float) -> float:
	# For the forecast: what these guests bring in over and above the same number of ordinary passengers.
	return guests * ticket * (fare_mult() - 1.0) + guests * days * spend_each_day * (spend_mult() - 1.0)


static func report_line(guests: int, happy: int, cross: int, swing: float) -> String:
	# One line for the cruise report, or "" when no Suite was sold.
	if guests <= 0:
		return ""
	var t := "Suites: %d %s, %d went home happy" % [guests, "guest" if guests == 1 else "guests", happy]
	if cross > 0:
		t += ", %d went home cross" % cross
	t += "."
	var pts: int = roundi(absf(swing))
	if pts > 0:
		t += " Word gets round: reputation %s%d." % ["+" if swing > 0.0 else "-", pts]
	return t


static func summary(rooms: int, guests: int, happy: int, cross: int, mood: float, fares: float, spend: float, swing: float) -> String:
	return "SUITES: %d suites, %d guests, %d happy, %d cross, mean mood %d, fares $%d, spent aboard $%d, reputation %+.1f" % [rooms, guests, happy, cross, int(mood), int(fares), int(spend), swing]


static func tip() -> String:
	return "Two beds, sold at %s times the fare to guests who spend twice as much. They book by reputation, hate queues, dirt and singing, and are listened to ashore." % mult_text()


static func mult_text() -> String:
	var m: float = fare_mult()
	return ("%d" % int(m)) if is_equal_approx(m, roundf(m)) else ("%.1f" % m)


static func booking_text(beds: int, reputation: float, sold: int = -1) -> String:
	# For the Suite's details and the forecast: how they are selling, and why. sold is what the game
	# actually booked, when that can be fewer than reputation would sell: lifeboat seats come first.
	var n: int = booked(beds, reputation)
	if sold >= 0 and sold < n:
		return "%d of %d beds sold: the lifeboats are full" % [sold, beds]
	if n >= beds:
		return "Sold out"
	if n <= 0:
		return "None sold: the ship's name is not good enough"
	return "%d of %d beds sold. A better name sells more." % [n, beds]
