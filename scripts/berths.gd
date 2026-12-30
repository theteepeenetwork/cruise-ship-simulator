extends RefCounted
# Where a sensible captain puts things: the layout the test ships (scripts/test_ship.gd) and the career captain
# (scripts/career_captain.gd) share. Not used in ordinary play.
#
# Every deck is laid out alike. Cabins line both rails, a corridor runs in front of them, and another two squares wide runs
# down the middle. The four strips between are for everything else, doors on to a corridor. Every so often a way across is
# left open from rail to rail, always in the same column on every deck, and that is where the stairs and lifts go.

const Ships = preload("res://scripts/ships.gd")
const ACROSS := [16, 22, 30, 36]
const STAIR_ROWS := [5, 14, 4, 15]


static func open_decks(g) -> Array:
	# The decks somebody can get to.
	var out: Array = [0]
	for d in range(1, g.decks):
		if g.levels.reached(d):
			out.append(d)
	return out


static func hungriest(g, type: String, decks: Array) -> int:
	# The deck with the most beds to each of these: a hundred people upstairs should not come down for the Toilets.
	var best: int = decks[0]
	var most := -1.0
	for d in decks:
		var beds := 0.0
		var have := 0.0
		for r in g.rooms:
			if g.deck_of(r.rect.position) == d:
				if g.BERTHS.has(r.type):
					beds += float(g.DEFS[r.type]["cap"])
				elif r.type == type:
					have += 1.0
		var need: float = (beds + (12.0 if d == 0 else 0.0)) / (1.0 + have)
		if need > most:
			most = need
			best = d
	return best


static func slot(g, type: String, bad: Dictionary = {}, first: int = -1) -> Array:
	# [cell, door] of the next free place for one of these, or []. Deck `first` is looked at before the others; without one,
	# cabins fill the ship from the bottom and everything else goes where it is most wanted, away from the last one built.
	var decks: Array = open_decks(g)
	if first < 0 and not g.BERTHS.has(type):
		first = hungriest(g, type, decks)
	if decks.has(first):
		decks.erase(first)
		decks.push_front(first)
	var size: Vector2i = g.DEFS[type]["size"]
	for d in decks:
		var tries: Array = []
		var spread := false
		if Ships.OUTDOORS.has(type):
			for x in range(Ships.starts(d) + 1, Ships.wall_at(d)):
				tries.append_array([[x, 13, 2], [x, 3, 0]])
		else:
			if g.BERTHS.has(type):
				for inset in 4:
					for x in range(Ships.wall_at(d) + 1, g.hull_w):
						tries.append_array([[x, inset, 0], [x, g.GH - size.y - inset, 2]])
			else:
				spread = true
			for x in range(Ships.wall_at(d) + 1, g.hull_w):
				var blocks := false
				for q in ACROSS:
					blocks = blocks or (q >= x and q < x + size.x)
				if not blocks:
					tries.append_array([[x, 9 - size.y, 0], [x, 11, 2], [x, 3, 2], [x, 17 - size.y, 0]])
		var alike: Array = g.rooms.filter(func(r): return r.type == type and g.deck_of(r.rect.position) == d) if spread else []
		var best: Array = []
		var apart := -1.0
		for t in tries:
			var c := Vector2i(t[0], t[1] + d * g.DECK_OFF)
			if bad.has(c) or not g.can_place(type, c, t[2]) or g.find_path(g.GANGWAY + Vector2i(1, 0), g.entry_for(Rect2i(c, size), t[2])[0]).is_empty():
				continue
			if alike.is_empty():
				return [c, int(t[2])]
			var near := INF
			for r in alike:
				near = minf(near, Vector2(r.rect.position - c).length())
			if near > apart:
				apart = near
				best = [c, int(t[2])]
		if not best.is_empty():
			return best
	return []


static func stair_spot(g, tool: String, from: int) -> Vector2i:
	# A square in one of the ways across for stairs up from deck `from`, or for a lift. (-1, -1) if there is none.
	var best := Vector2i(-1, -1)
	var most := 0
	for row in STAIR_ROWS:
		for x in ACROSS:
			var c := Vector2i(x, row + from * g.DECK_OFF)
			if not g.is_deck(c):
				continue
			if tool == "lift":
				var s: Array = g.levels.shaft(c)
				if not s.is_empty() and s[1] - s[0] > most:
					most = s[1] - s[0]
					best = c
			elif g.levels.flight(c) == [c, c + Vector2i(0, g.DECK_OFF)]:
				return c
	if best.x >= 0:
		return best
	for y in g.GH:      # those are taken: anywhere with clear floor all round it, on both decks
		for x in range(Ships.wall_at(from) + 2, g.hull_w):
			var c := Vector2i(x, y + from * g.DECK_OFF)
			var ends: Array = [c, c + Vector2i(0, g.DECK_OFF)]
			if roomy(g, ends[0]) and roomy(g, ends[1]) and (tool == "lift" or g.levels.flight(c) == ends):
				return c
	return best


static func roomy(g, c: Vector2i) -> bool:
	for y in [-1, 0, 1]:
		for x in [-1, 0, 1]:
			if not g.levels.bare(c + Vector2i(x, y)):
				return false
	return true


static func climb(g, tool: String, from: int) -> bool:
	# Builds it there, with the game's own tool.
	var c: Vector2i = stair_spot(g, tool, from)
	if c.x < 0:
		return false
	var n: int = g.stairs.size()
	var links: int = flights(g)
	g.tool = tool
	g.paint(c)
	g.tool = ""
	return g.stairs.size() > n or flights(g) > links


static func flights(g) -> int:
	# Ways up, all told: each flight of stairs, and each deck a lift climbs.
	var n := 0
	for s in g.stairs:
		if g.stairs[s].has(s + Vector2i(0, g.DECK_OFF)):
			n += 1
	return n
