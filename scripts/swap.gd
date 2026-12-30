extends RefCounted
# Cruise Shipulator - swaps: one room pulled down and another put up where it stood, when the ship wants a Theatre or a
# Suite and has no deck left to put it on.
#
# The Purser (scripts/advice.gd) asks find() for one; the card with the site outlined is scripts/swap_panel.gd; carry_out()
# does both halves with the game's own demolish() and place_room(), so the refund is the usual half and the price the usual
# price. What may never go: anywhere people sleep, the last room of its kind, and anything at all once she has sailed
# (a room in use at sea is somebody's evening). Nor may the new room wall in a door that could be reached before.

const Ships = preload("res://scripts/ships.gd")
const GIVES := ["pool", "bar", "casino", "shop"]      # what may make way, the first to go first: a Theatre amuses more than any of them
const REFUND := 0.5             # what demolish() in game.gd pays back


static func may_go(g, r) -> bool:
	return GIVES.has(r.type) and not r.dead and g.count_rooms(r.type) > 1 and (g.phase == g.PH_PORT or g.phase == g.PH_REPORT)


static func find(g, type: String) -> Dictionary:
	# {room, type, cell, door, cost, refund} for the first room that can make way, or {}.
	if not g.DEFS.has(type) or not g.lux.may_build(g, type):
		return {}
	var olds: Array = g.rooms.filter(func(r): return r.type != type and may_go(g, r))
	olds.sort_custom(func(a, b): return [GIVES.find(a.type), a.rect.position.y, a.rect.position.x] < [GIVES.find(b.type), b.rect.position.y, b.rect.position.x])
	if olds.is_empty():
		return {}
	# The ship is looked over once, and the squares and doorways kept: asking her for every square of every try took long enough to drop frames.
	var size: Vector2i = g.DEFS[type]["size"]
	var open := {}
	for y in g.decks * g.DECK_OFF:
		for x in g.hull_w:
			if g.walkable(Vector2i(x, y)):
				open[Vector2i(x, y)] = true
	var doors := {}
	for other in g.rooms:
		doors[other.entry] = int(doors.get(other.entry, 0)) + 1
	var before := {}
	for r in olds:
		doors[r.entry] -= 1
		var spots: Array = []
		for y in range(r.rect.position.y - size.y + 1, r.rect.end.y):
			for x in range(r.rect.position.x - size.x + 1, r.rect.end.x):
				var there := Rect2i(Vector2i(x, y), size)
				if not Ships.welcome(type, there, g.deck_of(there.position)) or not clear(g, r, there, open, doors):
					continue
				for d in [r.door, 0, 2, 1, 3]:
					var e: Vector2i = g.entry_for(there, d)[0]
					if (open.has(e) or r.rect.has_point(e)) and not there.has_point(e) and not g.stairs.has(e):
						spots.append([absi(x - r.rect.position.x) + absi(y - r.rect.position.y), Vector2i(x, y), d])
		doors[r.entry] += 1
		spots.sort_custom(func(a, b): return a[0] < b[0])      # as near to where the old one stood as it will go
		for i in mini(spots.size(), 12):
			var rect := Rect2i(spots[i][1], size)
			if before.is_empty():
				before = walk(g, open, Rect2i(), Rect2i())
			if all_reached(g, r, rect, spots[i][2], open, before) and takes(g, r, rect, spots[i][2]):
				return {"room": r, "type": type, "cell": rect.position, "door": int(spots[i][2]), "cost": float(g.DEFS[type]["cost"]), "refund": float(g.DEFS[r.type]["cost"]) * REFUND}
	return {}


static func clear(g, r, rect: Rect2i, open: Dictionary, doors: Dictionary) -> bool:
	# takes(), but for the door, from the squares and doorways already looked up.
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := Vector2i(x, y)
			if not (open.has(c) or r.rect.has_point(c)) or int(doors.get(c, 0)) > 0 or g.stairs.has(c) or g.levels.keeps_clear(c) or c == g.GANGWAY or c == g.GANGWAY + Vector2i(1, 0):
				return false
	return true


static func bare(g, r, c: Vector2i) -> bool:
	# Could somebody stand here once `r` has gone?
	return r != null and r.rect.has_point(c) or g.walkable(c)


static func takes(g, r, rect: Rect2i, d: int) -> bool:
	# can_place() in game.gd, with `r` already pulled down.
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := Vector2i(x, y)
			if not bare(g, r, c) or kept(g, r, c):
				return false
	var e: Vector2i = g.entry_for(rect, d)[0]
	return bare(g, r, e) and not rect.has_point(e) and not g.stairs.has(e)


static func kept(g, r, c: Vector2i) -> bool:
	# A doorway, the gangway or a flight of stairs: nothing may stand on it.
	if c == g.GANGWAY or c == g.GANGWAY + Vector2i(1, 0) or g.stairs.has(c) or g.levels.keeps_clear(c):
		return true
	for other in g.rooms:
		if other != r and other.entry == c:
			return true
	return false


static func walk(g, open: Dictionary, gone: Rect2i, rect: Rect2i) -> Dictionary:
	# Every square that can be walked to from the gangway, with the room on `gone` pulled down and a new one on `rect`.
	var seen := {g.GANGWAY + Vector2i(1, 0): true}
	var todo: Array = seen.keys()
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		var next: Array = [c + Vector2i(1, 0), c + Vector2i(-1, 0), c + Vector2i(0, 1), c + Vector2i(0, -1)]
		if g.stairs.has(c):
			next.append_array(g.stairs[c])
		for n in next:
			if not seen.has(n) and not rect.has_point(n) and (open.has(n) or gone.has_point(n)):
				seen[n] = true
				todo.append(n)
	return seen


static func all_reached(g, r, rect: Rect2i, d: int, open: Dictionary, before: Dictionary) -> bool:
	var after: Dictionary = walk(g, open, r.rect, rect)
	if not after.has(g.entry_for(rect, d)[0]):
		return false
	for other in g.rooms:
		if other != r and before.has(other.entry) and not after.has(other.entry):
			return false
	for foot in g.stairs:
		if before.has(foot) and not after.has(foot):
			return false
	return true


static func still(g, s: Dictionary) -> bool:
	# The offer was made a moment ago: does it still hold, and will the till stand it?
	return not s.is_empty() and g.phase == g.PH_PORT and g.rooms.has(s["room"]) and may_go(g, s["room"]) and g.lux.may_build(g, s["type"]) \
		and g.money >= to_pay(s) and Ships.welcome(s["type"], Rect2i(s["cell"], g.DEFS[s["type"]]["size"]), g.deck_of(s["cell"])) and takes(g, s["room"], Rect2i(s["cell"], g.DEFS[s["type"]]["size"]), int(s["door"]))


static func to_pay(s: Dictionary) -> float:
	return float(s["cost"]) - float(s["refund"])


static func carry_out(g, s: Dictionary) -> bool:
	if not still(g, s):
		return false
	var old = s["room"]
	g.demolish(old)
	if g.place_room(s["type"], s["cell"], int(s["door"])) != null:
		return true
	g.money -= float(s["refund"])      # it was looked at first, so this should not happen: if it does, she is put back as she was
	var again = g.place_room(old.type, old.rect.position, old.door, true)
	if again != null:
		again.wear = old.wear
	return false


static func whereabouts(g, r) -> String:
	# "the aft Pool", "the forward Bar upstairs". The gangway is aft.
	var mid: float = r.rect.get_center().x / float(maxi(1, g.hull_w))
	var name: String = str(g.DEFS[r.type]["name"])
	return "the %s%s%s" % ["aft " if mid < 0.36 else ("forward " if mid > 0.64 else ""), name if mid < 0.36 or mid > 0.64 else name + " amidships", " on deck %d" % (g.deck_of(r.rect.position) + 1) if g.upper_deck else ""]
