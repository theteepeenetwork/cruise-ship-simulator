extends "res://scripts/decks_tests.gd"
# Cruise Shipulator - the self-test for rooms of the player's own design: the prices, what may stand where, designing one with
# the mouse, rearranging one, and saving them.
#
# Run with the others by `--autotest --savetest` (scripts/selftests.gd calls run()). One line for each subject, ending in PASS or FAIL.

const Furniture = preload("res://scripts/furniture.gd")
const Pieces = preload("res://scripts/pieces3d.gd")


func run(game) -> void:
	g = game
	g.phase = g.PH_PORT
	g.save_game(96)
	catalogue()
	shapes()
	by_mouse()
	rearranging()
	kept()
	g.load_game(96)
	SaveGame.remove(96)


func catalogue() -> void:
	# A standard room designed by hand costs, serves and runs at exactly what the standard one does.
	empty_ship(1, 0)
	for type in Furniture.PLANS:
		var std: Dictionary = g.DEFS[type]
		var kit: Array = Furniture.recipe(type)
		note(is_equal_approx(Furniture.price(type, std["size"], kit), float(std["cost"])), "%s adds up to $%d, not $%d" % [type, int(Furniture.price(type, std["size"], kit)), int(std["cost"])])
		note(Furniture.serves(type, kit, int(std["cap"]), g.STAFFED.has(type)) == int(std["cap"]), "%s serves %d" % [type, Furniture.seats(kit)])
		note(Furniture.pace(int(std["cap"]), int(std["cap"]), true) == 1.0 and Furniture.upkeep(float(std["upkeep"]), int(std["cap"]), int(std["cap"])) == float(std["upkeep"]), "%s runs as usual" % type)
		note(Furniture.missing(type, kit).is_empty() and Furniture.fits_type(type, std["size"]) == "", "a standard %s may open" % type)
		note(not Furniture.missing(type, []).is_empty(), "an empty %s may not" % type)
		note(Furniture.clean(type, std["size"], 0, int(std["size"].x / 2.0), kit).size() == kit.size(), "%s comes back from a save whole" % type)
		for p in Furniture.PLANS[type][3]:
			note(Furniture.CATALOGUE.has(p) and Pieces.mesh("bed0" if p == "bed" else p).get_surface_count() == 1, "there is a picture of a %s" % p)
	note(g.DEFS.keys().all(func(t): return Furniture.PLANS.has(t)), "every room can be designed")
	verdict("CATALOGUE", "%d kinds of room, %d pieces" % [Furniture.PLANS.size(), Furniture.CATALOGUE.size()])


func shapes() -> void:
	# Every kind of room, from the smallest to a big one, with its door on each side: furnished for the player, by the player's own rules.
	var made := 0
	var stuck := 0
	for type in Furniture.PLANS:
		var plan: Array = Furniture.PLANS[type]
		var std: Dictionary = g.DEFS[type]
		var staffed: bool = g.STAFFED.has(type)
		var long: int = maxi(plan[1], plan[2])
		note(Furniture.fits_type(type, Vector2i(1, long)) != "" and Furniture.fits_type(type, Vector2i(9, 4)) != "", "%s one square wide, or nine long, is refused" % type)
		for size in [Vector2i(long, plan[1]), Vector2i(plan[1], long), Vector2i(6, 5)]:
			var opened := false
			for door in 4:
				var gap: int = int((size.x if door % 2 == 0 else size.y) / 2.0)
				var most: int = Furniture.most_useful(int(std["cap"]), staffed)
				var kit: Array = Furniture.fill(type, size, door, gap, [], INF, most)
				if not Furniture.missing(type, kit).is_empty():
					stuck += 1
					continue
				opened = true
				made += 1
				note(Furniture.fault(type, size, door, gap, kit) == "", "%s %s door %d: %s" % [type, size, door, Furniture.fault(type, size, door, gap, kit)])
				note(Furniture.boxed_in(size, door, gap, kit).is_empty(), "%s %s: everybody can get to their place" % [type, size])
				var cap: int = Furniture.serves(type, kit, int(std["cap"]), staffed)
				note(cap > 0 and (not staffed or cap <= int(std["cap"]) * Furniture.STRETCH), "%s %s serves %d" % [type, size, cap])
				# never much cheaper a head than the standard room, however it is packed
				var each: float = Furniture.price(type, size, kit) / cap * Furniture.pace(cap, int(std["cap"]), staffed)
				note(each > float(std["cost"]) / float(std["cap"]) * 0.76, "%s %s: $%d a head" % [type, size, int(each)])
				for s in Pieces.seats(kit):
					note(Rect2(Vector2.ZERO, size).grow(-0.1).has_point(Vector2(s[0], s[2])), "%s %s: a seat inside the walls" % [type, size])
			note(opened, "%s %s can be furnished with a door somewhere" % [type, size])
	verdict("SHAPES", "%d rooms furnished; %d where the door would have to move first" % [made, stuck])


# ---------------------------------------------------------------- with the mouse
func px(squares: Vector2, rect: Rect2i, up: float = 0.0) -> Vector2:
	g.view.look(0.1)
	return g.view.iso.to_view(g.ORIGIN + (Vector2(rect.position) + squares) * g.TILE, up)


func button(at: Vector2, down: bool, which: int = MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = which
	e.pressed = down
	e.position = at
	g._unhandled_input(e)


func click(at: Vector2) -> void:
	button(at, true)
	button(at, false)


func drag(from: Vector2i, to: Vector2i) -> void:
	g.view.look(0.1)
	button(g.view.iso.to_view(g.centre(from)), true)
	for i in 5:
		var e := InputEventMouseMotion.new()
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
		e.position = g.view.iso.to_view(g.centre(from).lerp(g.centre(to), i / 4.0))
		g._unhandled_input(e)
	button(g.view.iso.to_view(g.centre(to)), false)


func by_mouse() -> void:
	empty_ship(1, 0)
	g.draft.cancel()
	var d = g.draft
	var cash: float = g.money
	g.tool = "buffet"
	drag(Vector2i(12, 5), Vector2i(13, 6))
	note(not d.on() and g.rooms.is_empty() and g.money == cash, "two by two is too small for a Buffet")
	g.tool = "pool"
	drag(Vector2i(14, 5), Vector2i(18, 9))
	note(not d.on() and g.rooms.is_empty(), "no Pool of any shape indoors")
	g.tool = "buffet"
	drag(Vector2i(17, 9), Vector2i(12, 5))      # up and to the left: the shape is the same
	note(d.stage == "door" and d.rect == Rect2i(12, 5, 6, 5) and g.tool == "" and g.money == cash, "a shape six by five, and nothing paid (%s %s)" % [d.stage, d.rect])
	click(px(Vector2(6.0, 3.5), d.rect))
	note(d.stage == "kit" and d.door == 3 and d.gap == 3, "a door in the right-hand wall, fourth square down")
	note(d.problem() == "Still needs: hot plate, table for two" and not d.finish(), "it stays shut without a hot plate and a table (%s)" % d.problem())
	d.take("hotplate")
	click(px(Vector2(2.0, 0.9), d.rect))
	note(d.kit.size() == 1 and d.hand == "", "one hot plate, and one is enough")
	d.take("diner")
	click(px(Vector2(1.5, 2.4), d.rect))
	click(px(Vector2(1.5, 2.4), d.rect))
	note(d.kit.size() == 2 and d.hand == "diner", "no table on top of another")
	click(px(Vector2(5.6, 3.5), d.rect))
	note(d.kit.size() == 2 or Furniture.fault("buffet", d.rect.size, d.door, d.gap, d.kit) == "", "nothing in the doorway")
	d.turn()
	click(px(Vector2(3.5, 2.6), d.rect))
	note(d.kit.size() >= 3 and d.kit[-1][3] == 270.0, "a table turned sideways")
	button(Vector2(600, 300), true, MOUSE_BUTTON_RIGHT)
	note(d.hand == "" and d.on(), "a right-click empties the hand and keeps the plans")
	var n: int = d.kit.size()
	click(px(Vector2(1.5, 2.4), d.rect))
	note(d.hand == "diner" and d.kit.size() == n - 1, "a click on a table picks it up")
	click(px(Vector2(1.5, 3.9), d.rect))
	button(Vector2(600, 300), true, MOUSE_BUTTON_RIGHT)
	note(d.kit.size() == n and g.money == cash and g.rooms.is_empty(), "and puts it down elsewhere, still for nothing")
	var due: float = d.cost()
	note(is_equal_approx(due, 30 * 60 + 240 + 750 * (n - 1)), "the bill is the floor and the furniture: $%d" % int(due))
	note(d.finish() and g.rooms.size() == 1 and is_equal_approx(g.money, cash - due), "it opens, and that is what it costs")
	var r = g.rooms[-1]
	note(r.cap == (n - 1) * 2 and r.entry == Vector2i(18, 8) and r.rect.size == Vector2i(6, 5) and is_equal_approx(r.worth, due) and not d.on(), "it serves two a table (%d)" % r.cap)
	note(g.entries.has(r.entry) and not g.walkable(Vector2i(17, 9)), "it stands on the deck with its door where it was put")
	g.demolish(r)
	note(is_equal_approx(g.money, cash - due * 0.5), "bulldozed, half of that comes back")
	g.money = 1e6
	g.tool = "bar"
	click(g.view.iso.to_view(g.centre(Vector2i(14, 9))))
	note(g.rooms.size() == 1 and g.rooms[-1].kit.is_empty() and is_equal_approx(g.money, 1e6 - 1800.0) and g.tool == "bar", "one click is still a standard Bar at the standard price")
	g.tool = ""
	verdict("DESIGN", "a Buffet for %d, $%d" % [(n - 1) * 2, int(due)])


func rearranging() -> void:
	empty_ship(1, 0)
	var d = g.draft
	var r = g.place_room("bar", Vector2i(14, 9), 0, true)
	var cash: float = g.money
	d.open_room(r)
	note(d.kit.size() == 5 and d.cost() == 0.0 and d.problem() == "", "a standard Bar opens for rearranging as it stands (%s)" % d.problem())
	d.fill()
	note(is_equal_approx(d.cost(), 300.0) and d.serves() == 4, "one more stool: $%d, serving %d" % [int(d.cost()), d.serves()])
	note(d.finish() and is_equal_approx(g.money, cash - 300.0) and r.cap == 4 and is_equal_approx(r.pace, 1.0 + 0.25 / 3.0) and r.upkeep == 67.0, "paid for, and one steward is stretched")
	cash = g.money
	d.open_room(r)
	var stool: Array = d.kit.filter(func(it): return it[0] == "stool")[0]
	d.kit.erase(stool)
	note(is_equal_approx(d.cost(), -150.0) and d.finish() and is_equal_approx(g.money, cash + 150.0) and r.cap == 3, "one fewer gives half its price back")
	d.open_room(r)
	d.kit = d.kit.filter(func(it): return it[0] != "bartop")
	note(d.problem() == "Still needs: bar counter" and not d.finish(), "no Bar without a bar")
	d.cancel()
	note(r.cap == 3 and r.kit.size() == 5, "the plans thrown away, it is as it was")
	d.open_room(r)
	d.door = 2
	d.gap = 1
	note(d.problem() == "In the doorway: bottle shelves", "no door behind the bottles (%s)" % d.problem())
	d.cancel()
	var c = g.place_room("cabins", Vector2i(20, 9), 0, true)
	g.phase = g.PH_SEA
	note(d.refuse_edit(c) != "" and d.refuse_edit(r) == "", "cabins are left alone at sea, a Bar is not")
	var p = PaxScript.new()
	p.pos = g.centre(r.entry)
	p.room = r
	p.state = g.ST_QUEUE
	g.pax.append(p)
	r.queue.append(p)
	d.open_room(r)
	d.door = 3
	d.gap = 1
	note(d.finish() and r.entry == Vector2i(17, 10) and p.state == g.ST_WALK and p.path[-1] == r.entry and r.queue.is_empty(), "a queue goes round to the new door (%s %s)" % [r.entry, d.problem()])
	g.pax.clear()
	g.phase = g.PH_PORT
	g.demolish(c)
	d.open_room(r)
	g.demolish(r)
	d.tick()
	note(not d.on(), "bulldozing it puts the plans away")
	verdict("REARRANGE", "a Bar from 3 stools to 4, and back")


# ---------------------------------------------------------------- saves
func design(type: String, cell: Vector2i, size: Vector2i, door: int, gap: int):
	var kit: Array = Furniture.fill(type, size, door, gap, [], INF, Furniture.most_useful(int(g.DEFS[type]["cap"]), g.STAFFED.has(type)))
	return g.place_room(type, cell, door, true, {"size": size, "gap": gap, "kit": kit})


func kept() -> void:
	empty_ship(1, 0)
	var made: Array = [design("cabins", Vector2i(12, 1), Vector2i(5, 4), 0, 1), design("casino", Vector2i(18, 1), Vector2i(4, 5), 0, 3), design("pool", Vector2i(3, 4), Vector2i(4, 4), 3, 1), g.place_room("toilet", Vector2i(13, 9), 0, true)]
	note(not made.has(null), "three rooms of my own and a standard one")
	var before: Array = g.rooms.map(func(r): return [r.type, r.rect, r.door, r.gap, r.entry, r.cap, r.worth, r.upkeep, r.kit])
	var beds: int = g.total_beds()
	note(beds == made[0].cap and beds > 4, "%d beds in one block" % beds)
	g.save_game(95)
	var ok: bool = g.load_game(95)
	var after: Array = g.rooms.map(func(r): return [r.type, r.rect, r.door, r.gap, r.entry, r.cap, r.worth, r.upkeep, r.kit])
	note(ok and str(after) == str(before) and g.total_beds() == beds, "they come back as they were")
	# a save somebody has been at: nonsense is left out, and a room that cannot open without it is refunded for what it was worth
	var d: Dictionary = SaveGame.read(95)
	for it in d["rooms"]:
		if it["type"] == "cabins":
			it["kit"].append_array([["bed0", 1.0, 1.0, 0], ["dragon", 1, 1, 0], ["bed9", 1, 1, 0], [], "x", ["stool", "a", 1, 0]])
		elif it["type"] == "casino":
			it["kit"] = [["cards", 90, -4, 7]]
	var purse: float = d["money"]
	SaveGame.write(95, d)
	ok = g.load_game(95)
	note(ok and g.count_rooms("cabins") == 1 and g.total_beds() == beds and g.count_rooms("casino") == 0, "nonsense in a save is left out")
	note(g.money >= purse + 20 * 90, "and a room it ruins is paid back ($%d)" % int(g.money - purse))
	SaveGame.remove(95)
	verdict("KEPT", "%d beds, a Casino, a Pool" % beds)
