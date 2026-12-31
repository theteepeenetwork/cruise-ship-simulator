extends RefCounted
# Cruise Shipulator - everything about there being more than one deck: the wall between outside and in, stairs and lifts,
# finding the way from any deck to any other, and the sun loungers that fill whatever open deck is left over.
#
# Every deck is the same grid DECK_OFF rows further down (game.gd). g.stairs has each square with stairs or a lift on it and
# the squares it leads to: one flight up, one down, or for a lift every other deck it stops at.

const Ships = preload("res://scripts/ships.gd")
const FLIGHT := 4.0             # what a flight of stairs counts for against a lift, when somebody picks a way: nobody takes the stairs for fun
const LOUNGER_WEIGHT := 5.0     # people walk round the loungers, but nothing stops them walking through

var g
var openings := {}              # squares of the wall opened up for a ship built before there was one
var scenery := {}               # square -> what stands there: lounger, parasol, plant, lamp
var seen_layout := -1
var seen_stairs := -1
var part := {}                  # square -> which stretch of deck it belongs to: everywhere in one stretch can be walked to from everywhere else in it
var stops_in := {}              # stretch -> the stairs and lifts in it
var far := {}                   # a door -> how far it is from the foot of every stair


func setup(game) -> void:
	g = game


# ---------------------------------------------------------------- the wall
func is_wall(c: Vector2i) -> bool:
	var d: int = g.deck_of(c)
	return c.x == Ships.wall_at(d) and not Ships.DOORWAYS.has(c.y - d * g.DECK_OFF) and not openings.has(c)


func keeps_clear(c: Vector2i) -> bool:
	# A doorway, or the square either side of one: nothing may be built there.
	var d: int = g.deck_of(c)
	var w: int = Ships.wall_at(d)
	return absi(c.x - w) <= 1 and not is_wall(Vector2i(w, c.y))


func outdoors(c: Vector2i) -> bool:
	return c.x < Ships.wall_at(g.deck_of(c))


func in_view(c: Vector2i) -> bool:
	# On the deck being worked on, or out in the open on one below it.
	var d: int = g.deck_of(c)
	return d == g.view_deck or (d < g.view_deck and outdoors(c))


func refusal(type: String, cell: Vector2i, door: int, size: Vector2i = Vector2i.ZERO) -> String:
	# Why a room will not go here, for the label on the build ghost. "" if it will. With no door chosen yet (-1), any will do.
	if range(4).any(func(d): return g.can_place(type, cell, d, size)) if door < 0 else g.can_place(type, cell, door, size):
		return ""
	var rect := Rect2i(cell, size if size != Vector2i.ZERO else g.DEFS[type]["size"])
	var d: int = g.deck_of(cell)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := Vector2i(x, y)
			if not g.is_deck(c) or g.grid_room.has(c) or g.walls.has(c):
				return "Does not fit here"
	if not Ships.welcome(type, rect, d):
		if Ships.zone(rect, d) == 2:
			return "The wall is in the way"
		return "Pools need open sky" if type == "pool" else "Needs a roof: build it indoors"
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := Vector2i(x, y)
			if keeps_clear(c):
				return "Leave the doorway clear"
			if g.stairs.has(c):
				return "The stairs are in the way"
			if g.reserved(c):
				return "Somebody's door opens here"
	return "No room for its door: R turns it" if door >= 0 else "No room for a door"


func open_up(carpeted: Array) -> void:
	# A ship from before there was a wall has rooms, stairs and corridors where it now stands. They stay, and the wall goes
	# round them: open where there was a corridor or somebody's door, and never leaving a stretch of deck with no way through.
	openings.clear()
	for r in g.rooms:
		if is_wall(r.entry):
			openings[r.entry] = true
	for c in g.stairs:
		if is_wall(c):
			openings[c] = true
	for c in carpeted:
		if g.is_deck(c) and not g.grid_room.has(c) and is_wall(c):
			openings[c] = true
	for d in g.decks:
		var w: int = Ships.wall_at(d)
		var run: Array = []
		for y in g.GH + 1:
			var c := Vector2i(w, y + d * g.DECK_OFF)
			if y < g.GH and g.is_deck(c) and not g.grid_room.has(c):
				run.append(c)
				continue
			var through: Array = run.filter(func(q): return clear_beside(q))
			if not through.is_empty() and not through.any(func(q): return not is_wall(q)):
				openings[through[0]] = true
			run = []


func clear_beside(c: Vector2i) -> bool:
	for q in [c + Vector2i.LEFT, c + Vector2i.RIGHT]:
		if not g.is_deck(q) or g.grid_room.has(q):
			return false
	return true


# ---------------------------------------------------------------- stairs and lifts
func link(a: Vector2i, b: Vector2i) -> void:
	for pair in [[a, b], [b, a]]:
		if not g.stairs.has(pair[0]):
			g.stairs[pair[0]] = []
		if not g.stairs[pair[0]].has(pair[1]):
			g.stairs[pair[0]].append(pair[1])


func linked(a: Vector2i, b: Vector2i) -> bool:
	return g.stairs.has(a) and g.stairs[a].has(b)


func unlink(c: Vector2i) -> int:
	# Takes away every flight that starts or ends here, and says how many that was.
	var n := 0
	for o in g.stairs.get(c, []).duplicate():
		g.stairs[o].erase(c)
		if g.stairs[o].is_empty():
			g.stairs.erase(o)
		n += 1
	g.stairs.erase(c)
	return n


func add_lift(foot: Vector2i, from: int, to: int) -> void:
	# One shaft through every deck from `from` to `to`.
	for a in range(from, to + 1):
		for b in range(a + 1, to + 1):
			link(foot + Vector2i(0, a * g.DECK_OFF), foot + Vector2i(0, b * g.DECK_OFF))
	if not g.lifts.has(foot):
		g.lifts[foot] = g.new_lift()
		g.lifts[foot]["deck"] = from


func lift_stops(foot: Vector2i) -> Array:
	var out: Array = []
	for d in g.decks:
		if g.stairs.has(foot + Vector2i(0, d * g.DECK_OFF)):
			out.append(d)
	return out


func bare(c: Vector2i) -> bool:
	return g.walkable(c) and not g.reserved(c)


func flight(c: Vector2i) -> Array:
	# The flight of stairs a click on this square would build, [foot, head], or [] if none will go here. Up if there is an
	# up, else down. It may carry on from a flight that is there already.
	var up: Vector2i = c + Vector2i(0, g.DECK_OFF)
	var down: Vector2i = c - Vector2i(0, g.DECK_OFF)
	for pair in [[c, up], [down, c]]:
		if pair[0].y < 0 or not g.is_deck(pair[1]) or not g.is_deck(pair[0]) or linked(pair[0], pair[1]):
			continue
		if [pair[0], pair[1]].all(func(q): return bare(q) or (g.stairs.has(q) and not g.is_lift(q))):
			return pair
	return []


func shaft(c: Vector2i) -> Array:
	# The decks a lift built on this square would serve, [lowest, highest]: as many as are clear, without a break.
	if not bare(c):
		return []
	var foot: Vector2i = g.lift_foot(c)
	var lo: int = g.deck_of(c)
	var hi: int = lo
	while lo > 0 and bare(foot + Vector2i(0, (lo - 1) * g.DECK_OFF)):
		lo -= 1
	while hi < g.decks - 1 and bare(foot + Vector2i(0, (hi + 1) * g.DECK_OFF)):
		hi += 1
	return [lo, hi] if hi > lo else []


func raise_lifts() -> void:
	# A new deck has just gone on top: the yard runs every shaft that reached the old one up to it.
	for foot in g.lifts:
		var stops: Array = lift_stops(foot)
		if not stops.is_empty() and int(stops[-1]) == g.decks - 2 and bare(foot + Vector2i(0, (g.decks - 1) * g.DECK_OFF)):
			add_lift(foot, stops[0], g.decks - 1)


func cut_off_without(c: Vector2i) -> bool:
	# Would taking these stairs away leave a deck that is in use with no way up to it?
	var gone: Array = [c]
	if g.is_lift(c):
		gone.append_array(g.stairs[c])
	var up := {0: true}
	for pass_no in g.decks:
		for a in g.stairs:
			for b in g.stairs[a]:
				if not (gone.has(a) or gone.has(b)) and up.has(g.deck_of(a)):
					up[g.deck_of(b)] = true
	for d in range(1, g.decks):
		if not up.has(d) and in_use(d) and reached(d):
			return true
	return false


func reached(d: int) -> bool:
	for s in g.stairs:
		if g.deck_of(s) == d:
			return true
	return false


func in_use(d: int) -> bool:
	for r in g.rooms:
		if g.deck_of(r.rect.position) == d:
			return true
	for p in g.pax:
		if p.state != g.ST_GONE and p.state != g.ST_ASHORE and g.deck_of(g.tile_of(p.pos)) == d:
			return true
	for c in g.crew:
		if g.deck_of(g.tile_of(c.pos)) == d:
			return true
	return false


# ---------------------------------------------------------------- the way there
func survey() -> void:
	# Once for each layout: which squares can be walked between without changing decks, and which stairs are among them.
	if seen_layout == g.layout_rev and seen_stairs == g.stairs.size():
		return
	seen_layout = g.layout_rev
	seen_stairs = g.stairs.size()
	part.clear()
	stops_in.clear()
	far.clear()
	var n := 0
	for d in g.decks:
		for y in range(d * g.DECK_OFF, d * g.DECK_OFF + g.GH):
			for x in range(Ships.starts(d), g.hull_w):
				var c := Vector2i(x, y)
				if part.has(c) or not g.walkable(c):
					continue
				n += 1
				part[c] = n
				var todo: Array = [c]
				while not todo.is_empty():
					var q: Vector2i = todo.pop_back()
					for o in [q + Vector2i.RIGHT, q + Vector2i.LEFT, q + Vector2i.DOWN, q + Vector2i.UP]:
						if not part.has(o) and g.walkable(o):
							part[o] = n
							todo.append(o)
	for s in g.stairs:
		if part.has(s):
			if not stops_in.has(part[s]):
				stops_in[part[s]] = []
			stops_in[part[s]].append(s)


static func apart(a: Vector2i, b: Vector2i) -> float:
	return absf(a.x - b.x) + absf(a.y - b.y)


func distances(from: Vector2i, busy: bool, prev: Dictionary) -> Dictionary:
	# How far every stair and lift aboard is from here, by the best way. `busy` counts the crowds on them and where the lift
	# is just now, for somebody setting off; without it, it is the lie of the land. `prev` is filled in with the way.
	var dist := {}
	var open := {}
	for s in stops_in.get(part.get(from, -1), []):
		open[s] = apart(from, s)
		prev[s] = null
	while not open.is_empty():
		var s = null
		for q in open:
			if s == null or open[q] < open[s]:
				s = q
		var so_far: float = open[s]
		open.erase(s)
		dist[s] = so_far
		for o in g.stairs.get(s, []):
			if dist.has(o) or not part.has(o):
				continue
			var cost: float = so_far + g.STAIR_WALK + 1.5 * (absi(g.deck_of(o) - g.deck_of(s)) - 1)
			if busy:
				cost = so_far + 2.5 * float(int(g.occ.get(s, 0)) + int(g.occ.get(o, 0)))
				if g.is_lift(s):
					var L: Dictionary = g.lifts[g.lift_foot(s)]
					if L["moving"] or int(L["deck"]) != g.deck_of(s):
						cost += 3.0
				else:
					cost += FLIGHT
			if cost < float(open.get(o, INF)):
				open[o] = cost
				prev[o] = s
		for o in stops_in.get(part.get(s, -1), []):
			if dist.has(o) or o == s:
				continue
			var walk: float = so_far + apart(s, o)
			if walk < float(open.get(o, INF)):
				open[o] = walk
				prev[o] = s
	return dist


func walk_dist(a: Vector2i, b: Vector2i) -> float:
	# Rough walking distance. Another deck means going by the handiest stairs.
	survey()
	if part.get(a, -1) == part.get(b, -2) or (g.deck_of(a) == g.deck_of(b) and not (part.has(a) and part.has(b))):
		return apart(a, b)
	if not far.has(b):
		far[b] = distances(b, false, {})
	var near: Array = stops_in.get(part[a], []) if part.has(a) else g.stairs.keys().filter(func(s): return g.deck_of(s) == g.deck_of(a))
	var best := INF
	for s in near:
		if far[b].has(s):
			best = minf(best, apart(a, s) + float(far[b][s]))
	return best


func find_path(from: Vector2i, to: Vector2i) -> Array:
	if not g.walkable(from) or not g.walkable(to):
		return []
	survey()
	if part.get(from, -1) == part.get(to, -2):
		return g.astar.get_id_path(from, to)
	var prev := {}
	var dist: Dictionary = distances(from, true, prev)
	var last = null
	var best := INF
	for s in stops_in.get(part.get(to, -1), []):
		if dist.has(s) and float(dist[s]) + apart(s, to) < best:
			best = float(dist[s]) + apart(s, to)
			last = s
	if last == null:
		return []
	var stops: Array = []
	while last != null:
		stops.push_front(last)
		last = prev[last]
	var out: Array = g.astar.get_id_path(from, stops[0])
	for i in stops.size():
		var next: Vector2i = stops[i + 1] if i + 1 < stops.size() else to
		if g.deck_of(next) != g.deck_of(stops[i]):
			out.append(next)
		else:
			var leg: Array = g.astar.get_id_path(stops[i], next)
			if leg.is_empty():
				return []
			out.append_array(leg.slice(1))
	return out


# ---------------------------------------------------------------- sun loungers
func furnish() -> void:
	# Whatever open deck is left over fills itself. It costs nothing and is in nobody's way: it goes when something is built
	# there. Where things go comes from the square alone, never from the game's dice.
	scenery.clear()
	var lanes := {}
	for r in g.rooms:
		for p in r.spots:
			lanes[g.tile_of(p)] = true
		lanes[r.entry] = true
	for d in g.decks:
		var from: int = Ships.starts(d)
		var w: int = Ships.wall_at(d)
		for y in g.GH:
			for x in range(from, w - 1):
				var c := Vector2i(x, y + d * g.DECK_OFF)
				if lanes.has(c) or g.carpets.has(c) or (d == 0 and absi(y - g.GANGWAY.y) <= 2) or (d > 0 and (y == 9 or y == 10)) or y == 2 or y == 17 or not bare(c):
					continue
				var roll: int = absi((x * 73856093) ^ (c.y * 19349663)) % 100
				if y == 0 or y == g.GH - 1:
					if x % 3 == 1:
						scenery[c] = "plant" if roll < 70 else "lamp"
				elif x == from and d > 0:
					continue      # a way along the rail
				elif y % 3 != 1 and roll < 88:
					scenery[c] = ["lounger", "parasol" if roll % 2 == 0 else "parasol_b", "lounger"][x % 3] if x % 3 != 1 or y % 3 == 2 else "lounger"
	for c in scenery:
		g.astar.set_point_weight_scale(c, g.base_weight(c))
