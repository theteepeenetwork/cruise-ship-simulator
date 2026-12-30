extends RefCounted
# Cruise Shipulator - the ships the yard sells, and the shape they share. Facts only: no nodes, no state.
#
# A ship is a stack of decks. Each has an open part at the stern, where the gangway is, and an inside part forward of a
# wall with doorways in it. The next deck up stands on the inside part of the one below, so it starts further forward and
# never covers anything built in the open. Hulls grow at the bow, so moving to a bigger ship leaves every square where it was.
#
# Which ship she is is the level of the dock's "hull" (scripts/refit.gd): 0 small, 1 medium, 2 large. A save from when that
# was a Hull Extension therefore comes home as the right ship.

const OPEN := 9          # columns of open deck on the lowest deck
const STEP := 5          # and how much further forward the wall stands on each deck above. All three ships must agree, or rooms could not come across
const MOST := 5          # decks on the biggest ship
const DOORWAYS := [2, 9, 10, 17]      # rows with a way through the wall: along both corridors by the rails, and two abreast in the middle

const SHIPS := [      # bow: how far it reaches past the last square. paint: the band round the hull, and below the water
	{"id": "small", "name": "Plucky Duckling", "size": "small", "cols": 28, "decks": 3, "bow": 3.4, "paint": ["2f6fd0", "24477f"]},
	{"id": "medium", "name": "Duchess of Bilge", "size": "medium", "cols": 35, "decks": 4, "bow": 4.6, "paint": ["1f9a86", "14594f"]},
	{"id": "large", "name": "Queen Mildred the Second", "size": "large", "cols": 42, "decks": 5, "bow": 6.0, "paint": ["b8323f", "6e1f2b"]},
]
const DECK_COST := [0.0, 4000.0, 8000.0, 10000.0, 14000.0]      # the second deck, the third and so on

const OUTDOORS := ["pool"]               # open sky only
const EITHER := ["bar", "buffet"]        # everything else belongs indoors


static func wall_at(d: int) -> int:
	# The column the wall between outside and inside stands in, on deck d (0 is the lowest).
	return OPEN + STEP * d


static func starts(d: int) -> int:
	# The first column there is any deck at all: the wall of the deck below.
	return 0 if d == 0 else wall_at(d - 1)


static func deck_cost(d: int) -> float:
	return DECK_COST[clampi(d, 0, DECK_COST.size() - 1)]


static func get_ship(i: int) -> Dictionary:
	return SHIPS[clampi(i, 0, SHIPS.size() - 1)]


static func zone(rect: Rect2i, d: int) -> int:
	# 0 all in the open, 1 all indoors, 2 across the wall.
	var w: int = wall_at(d)
	if rect.end.x <= w:
		return 0
	return 1 if rect.position.x > w else 2


static func welcome(type: String, rect: Rect2i, d: int) -> bool:
	var z: int = zone(rect, d)
	return z != 2 and (EITHER.has(type) or z == (0 if OUTDOORS.has(type) else 1))
