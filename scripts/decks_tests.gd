extends RefCounted
# Cruise Shipulator - the self-test for decks: what goes indoors and what goes outside, building upwards, and finding the way.
#
# Run with the others by `--autotest --savetest` (scripts/selftests.gd calls run()), on the real test ship. One line for each
# subject, ending in PASS or FAIL. It also loads the three saves in tests/saves, which were made before there was a wall.

const Berths = preload("res://scripts/berths.gd")
const PaxScript = preload("res://scripts/passenger.gd")
const PaxTypes = preload("res://scripts/passenger_types.gd")
const SaveGame = preload("res://scripts/savegame.gd")
const Ships = preload("res://scripts/ships.gd")

var g
var why := ""


func note(ok: bool, what: String) -> void:
	if not ok:
		why += " [" + what + "]"


func verdict(name: String, detail: String) -> void:
	print("%s TEST: %s  %s%s" % [name, "PASS" if why == "" else "FAIL", detail, why])
	why = ""


func empty_ship(decks: int, hull: int) -> void:
	g.phase = g.PH_PORT
	g.pax.clear()
	g.crew.clear()
	for r in g.rooms.duplicate():
		g.demolish(r)
	g.stairs.clear()
	g.lifts.clear()
	g.walls.clear()
	g.carpets.clear()
	g.levels.openings.clear()
	g.refit.set_level("hull", hull)
	g.apply_refit()
	g.decks = decks
	g.view_deck = 0
	g.money = 1e6
	g.rebuild_nav()


func run(game) -> void:
	g = game
	g.phase = g.PH_PORT
	g.save_game(96)
	places()
	upwards()
	next_ship()
	walk("stairs")
	walk("lift")
	clicks()
	saves()
	g.load_game(96)
	SaveGame.remove(96)


func places() -> void:
	empty_ship(3, 2)
	var tried := 0
	for d in g.decks:
		var row: int = d * g.DECK_OFF
		var w: int = Ships.wall_at(d)
		for type in g.DEFS:
			var size: Vector2i = g.DEFS[type]["size"]
			var out := Vector2i(Ships.starts(d) + 1, row + 12)
			var inside := Vector2i(w + 2, row + 12)
			var across := Vector2i(w - 1, row + 12)
			var may_out: bool = type in ["pool", "bar", "buffet"]
			if size.x <= Ships.wall_at(d) - out.x - 1:      # the terraces are narrow: a Theatre would not fit on one anyway
				note(g.can_place(type, out, 2) == may_out, "%s outside on deck %d" % [type, d + 1])
				if not may_out:
					note(g.levels.refusal(type, out, 2) == "Needs a roof: build it indoors", "%s: the reason outside" % type)
			note(g.can_place(type, inside, 2) == (type != "pool"), "%s inside on deck %d" % [type, d + 1])
			note(not g.can_place(type, across, 2), "%s across the wall" % type)
			tried += 3
		note(g.levels.refusal("pool", Vector2i(w + 2, row + 12), 2) == "Pools need open sky", "the Pool's reason")
		note(g.levels.refusal("bar", Vector2i(w - 1, row + 12), 2) == "The wall is in the way", "the wall's reason")
		note(not g.can_place("toilet", Vector2i(w + 1, row + 9), 2) and g.levels.refusal("toilet", Vector2i(w + 1, row + 9), 2) == "Leave the doorway clear", "the doorways stay clear")
		# Nobody walks through the wall, and everybody can get through the doors.
		for y in g.GH:
			var c := Vector2i(w, row + y)
			if g.is_deck(c):
				note(g.walkable(c) == Ships.DOORWAYS.has(y), "the wall on deck %d, row %d" % [d + 1, y])
		var path: Array = g.find_path(Vector2i(w - 2, row + 5), Vector2i(w + 3, row + 5))
		note(path.size() > 5 and path.all(func(c): return not g.levels.is_wall(c)), "round by the door on deck %d" % (d + 1))
	# The furniture outside costs nothing, blocks nobody and goes when something is built.
	var c0 := Vector2i(3, 14)
	note(g.levels.scenery.size() > 30 and g.levels.scenery.keys().all(func(c): return g.levels.outdoors(c) and g.walkable(c)), "loungers in the open only, and nobody blocked")
	var money: float = g.money
	var pool = g.place_room("pool", Vector2i(2, 13), 2)
	note(pool != null and g.money == money - float(g.DEFS["pool"]["cost"]) and not g.levels.scenery.has(c0), "a Pool in their place, at its own price")
	verdict("PLACES", "%d places tried on 3 decks" % tried)


func upwards() -> void:
	empty_ship(1, 2)
	var made := 0
	for d in Ships.get_ship(2)["decks"]:
		# Fill the open part of this deck, then put another on top of it.
		for type in ["pool", "bar", "buffet", "bar"]:
			for x in range(Ships.starts(d), Ships.wall_at(d)):
				for y in [3, 12, 15]:
					if g.can_place(type, Vector2i(x, y + d * g.DECK_OFF), 2) and g.place_room(type, Vector2i(x, y + d * g.DECK_OFF), 2) != null:
						made += 1
		var had: int = g.rooms.size()
		if g.decks < g.most_decks():
			g.deck_button()
			g.deck_button()
			note(g.decks == d + 2 and g.view_deck == d + 1, "deck %d is built, and on the screen" % (d + 2))
		note(g.rooms.size() == had, "nothing lost under deck %d" % (d + 2))
		for r in g.rooms:
			for y in range(r.rect.position.y, r.rect.end.y):
				for x in range(r.rect.position.x, r.rect.end.x):
					var above: int = y - g.deck_of(Vector2i(x, y)) * g.DECK_OFF
					for up in range(g.deck_of(Vector2i(x, y)) + 1, g.decks):
						note(not g.is_deck(Vector2i(x, above + up * g.DECK_OFF)), "%s on deck %d is under deck %d" % [r.type, g.deck_of(Vector2i(x, y)) + 1, up + 1])
	var money: float = g.money
	g.deck_button()
	g.deck_button()
	note(g.decks == 5 and g.money == money, "and no sixth")
	verdict("UPWARDS", "%d rooms in the open on 5 decks, and nothing over any of them" % made)


func aboard() -> Dictionary:
	# Everything that has to come across when she is replaced by a bigger ship.
	return {"rooms": g.rooms.map(func(r): return "%s %s %d %s %.1f %.1f" % [r.type, r.rect, r.door, r.entry, r.wear, r.dirt]),
		"crew": g.crew.map(func(c): return "%s %s %d %s" % [c.name, c.role, c.wage, c.pos]), "stairs": str(g.stairs), "lifts": g.lifts.keys(),
		"walls": g.walls.keys(), "carpets": g.carpets.keys(), "decks": g.decks,
		"refits": g.refit.ids().filter(func(id): return id != "hull").map(func(id): return "%s %d" % [id, g.refit.level(id)]),
		"seats": g.pax_limit(), "beds": g.total_beds(), "money": g.money}


func next_ship() -> void:
	empty_ship(1, 0)
	g.refit.set_level("lifeboats", 2)
	g.refit.set_level("engines", 1)
	g.apply_refit()
	var names: Array = []
	for hull in 3:
		var she: Dictionary = Ships.get_ship(hull)
		note(g.hull_w == int(she["cols"]) and g.most_decks() == int(she["decks"]), "%s is her own length" % she["name"])
		names.append(she["name"])
		while g.decks < g.most_decks():
			g.money = 1e6
			g._on_refit_buy("hull")
			note(g.refit.level("hull") == hull and g.money == 1e6, "no new ship before deck %d" % (g.decks + 1))
			g.deck_button()
			g.deck_button()
			if g.decks == 2:
				Berths.climb(g, "lift", 0)
		for d in g.decks - 1:
			Berths.climb(g, "stairs", d)
		for type in ["cabins", "toilet", "pool", "bar", "cabins", "suite"]:
			for d in g.decks:
				var s: Array = Berths.slot(g, type, {}, d)
				if not s.is_empty():
					g.place_room(type, s[0], s[1])
		g.hire(["steward", "cleaner", "engineer"][hull])
		for r in g.rooms:
			r.wear = float(r.rect.position.x)
		g.tool = "carpet"
		for x in range(3, 9):
			g.paint(Vector2i(x, 10))
		g.tool = ""
		if hull == 2:
			note(g.refit.is_maxed("hull"), "and no bigger one")
			break
		g.money = 1e6
		var was: Dictionary = aboard()
		var cost: float = g.refit.next_cost("hull")
		g._on_refit_buy("hull")
		var now: Dictionary = aboard()
		note(g.refit.level("hull") == hull + 1 and now["money"] == 1e6 - cost, "bought, at the yard's price")
		now["money"] = was["money"]
		for k in was:
			note(str(was[k]) == str(now[k]), "%s come across to %s" % [k, Ships.get_ship(hull + 1)["name"]])
		note(g.rooms.all(func(r): return not g.find_path(g.GANGWAY + Vector2i(1, 0), r.entry).is_empty()), "every door can still be reached")
	note(names[0] != names[1] and names[1] != names[2], "three names")
	var most: int = g.rooms.size()
	g.refit.set_level("lifeboats", 0)
	verdict("NEW SHIP", "%d rooms aboard by the last" % most)


func walk(tool: String) -> void:
	# On foot from the gangway to the bow of deck 5, and back, by the game's own steps.
	empty_ship(5, 2)
	if tool == "lift":
		note(Berths.climb(g, "lift", 0) and g.lifts.size() == 1 and g.levels.lift_stops(g.lifts.keys()[0]) == [0, 1, 2, 3, 4], "one lift serves all five")
	else:
		for d in 4:
			note(Berths.climb(g, "stairs", d), "stairs from deck %d" % (d + 1))
	g.phase = g.PH_SEA
	var top := Vector2i(33, 9 + 4 * g.DECK_OFF)
	var p = PaxScript.new()
	p.type = PaxTypes.default_type()
	p.T = PaxTypes.get_type(p.type)
	p.checked_in = true
	p.pos = g.centre(g.GANGWAY + Vector2i(1, 0))
	for k in p.needs:
		p.needs[k] = 100.0
	g.pax.append(p)
	var took := 0.0
	var decks_seen := {}
	for goal in [top, g.GANGWAY + Vector2i(2, 0)]:
		note(g.start_walk(p, goal, "wander"), "a way to %s" % goal)
		var last: Vector2i = g.tile_of(p.pos)
		var there := false
		for i in 6000:
			g.rebuild_occ()
			g.clock += 0.05
			g.update_lifts(0.05)
			g.step_pax(p, 0.05)
			took += 0.05
			var c: Vector2i = g.tile_of(p.pos)
			if g.levels.is_wall(c):
				note(false, "through the wall at %s" % c)
				break
			if g.deck_of(c) != g.deck_of(last) and not g.levels.linked(last, c):
				note(false, "from %s to %s with no stairs" % [last, c])
				break
			if not p.riding:
				last = c
			decks_seen[g.deck_of(c)] = true
			if c == goal:
				there = true
				break
		note(there, "arrives at %s" % goal)
		p.state = g.ST_IDLE
	note(decks_seen.has(4) and decks_seen.has(0) and (tool == "lift" or decks_seen.size() == 5), "every deck on the way")
	g.pax.clear()
	verdict("%s 1 TO 5" % tool.to_upper(), "there and back in %d seconds" % int(took))


func clicks() -> void:
	# From every deck, at every zoom: each square that can be seen, on that deck or a terrace below it, is the one a click finds.
	empty_ship(5, 2)
	var view = g.view
	var tried := 0
	var wrong := 0
	for d in g.decks:
		g.view_deck = d
		view.whole = true
		view.look(1.0)
		while true:
			for e in d + 1:
				for x in range(Ships.starts(e), g.hull_w):
					for y in g.GH:
						var c := Vector2i(x, y + e * g.DECK_OFF)
						if g.is_deck(c) and g.seen(c):
							for off in [Vector2(-13, -13), Vector2(13, 13), Vector2(13, -13), Vector2(-13, 13)]:
								tried += 1
								wrong += int(g.mouse_tile(view.iso.to_view(g.centre(c) + off)) != c)
			var z: float = view.iso.zoom
			view.zoom_by(1.5, Vector2(640, 380))
			if is_equal_approx(z, view.iso.zoom):
				break
	view.whole = true
	g.view_deck = 0
	view.look(1.0)
	note(wrong == 0, "%d wrong" % wrong)
	verdict("CLICKS", "%d places on 5 decks" % tried)


func saves() -> void:
	var stem: String = SaveGame.stem
	var said: Array = []
	for name in ["small", "upper", "late"]:
		SaveGame.stem = "res://tests/saves/%s_" % name
		var raw: Dictionary = SaveGame.read(1)
		note(not raw.is_empty() and g.load_game(1), "%s loads" % name)
		var gone := 0
		var back: float = 0.0
		for it in raw.get("rooms", []):
			var c: Vector2i = SaveGame.cell_from(it["cell"])
			if g.is_deck(c):
				note(g.grid_room.has(c) and g.grid_room[c].type == it["type"] and g.grid_room[c].rect.position == c, "%s: %s at %s stays where it was" % [name, it["type"], c])
			else:
				gone += 1
				back += float(g.DEFS[it["type"]]["cost"])
		note(g.rooms.size() == (raw["rooms"] as Array).size() - gone, "%s: no other room lost" % name)
		note(g.money >= float(raw["money"]) + back - 0.5 and (gone == 0 or g.lbl_tannoy.text.contains("refunded")), "%s: paid back in full, and told so" % name)
		note(g.crew.size() == (raw["crew"] as Array).size(), "%s: all her crew" % name)
		note(g.decks == (2 if raw.get("upper_deck", false) else 1), "%s: her decks" % name)
		var stuck := 0
		for r in g.rooms:
			if g.find_path(g.GANGWAY + Vector2i(1, 0), r.entry).is_empty():
				stuck += 1
		note(stuck == 0 or (g.decks > 1 and g.stairs.is_empty()), "%s: %d rooms nobody can reach" % [name, stuck])
		said.append("%s %d rooms, %d refunded" % [name, g.rooms.size(), gone])
	SaveGame.stem = stem
	verdict("OLD SAVES", ", ".join(PackedStringArray(said)))
