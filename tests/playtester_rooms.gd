extends "res://tests/playtester_ships.gd"
# Cruise Shipulator - a room of your own, designed and rearranged with real clicks.
#
# Run in a real window:   godot --path . -- --playtest=rooms --career --silent
#
# It drags out a Buffet, is refused one too small, clicks a wall for the door, stands a hot plate and tables in it off the
# catalogue, tries to put one on top of another, opens it, rearranges it for money back, lets the game furnish a Bar, and
# checks that one click on the deck still builds the standard room. Screenshots go to rooms_NN_name.png (git ignores them).

const ROOM_STEPS := {
	1: "Too small, then a shape, and a door in it",
	2: "Furniture off the catalogue",
	3: "Open for business, at the price on the button",
	4: "Rearranged, and money back",
	5: "Furnished for me",
	6: "One click is still a standard room",
}

var at := Vector2i()
var had := 0
var before: Image      # the Buffet's photograph on its card, as first opened


func _ready() -> void:
	steps = ROOM_STEPS
	tag = "ROOMS"
	stem = "rooms"
	run()


func drag(a: Vector2i, b: Vector2i, what: String) -> void:
	say("drag from (%d, %d) to (%d, %d)  %s" % [a.x, a.y, b.x, b.y, what])
	await point_at(tile_px(a))
	for down in [true, false]:
		if not down:
			for i in 9:
				var m := InputEventMouseMotion.new()
				m.button_mask = MOUSE_BUTTON_MASK_LEFT
				m.position = tile_px(a).lerp(tile_px(b), i / 8.0)
				m.global_position = m.position
				Input.parse_input_event(m)
				await frames(2)
			await shot("drag")
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = tile_px(a if down else b)
		e.global_position = e.position
		Input.parse_input_event(e)
		await frames(3)
	clicks += 1
	await sleep(1.0)      # the camera goes in close


func in_room(x: float, y: float) -> Vector2:
	# A place in the room being designed, in squares from its corner.
	return g.view.iso.to_view(g.ORIGIN + (Vector2(g.draft.rect.position) + Vector2(x, y)) * g.TILE)


func tile(piece: String) -> void:
	for t in g.draft_panel.tiles:
		if t.piece == piece:
			await click_ctrl(t, "the %s in the catalogue" % piece)
			await sleep(0.2)
			check(g.draft.Furniture.stock(g.draft.hand) == piece, "the %s is in hand" % piece)


func run() -> void:
	Input.warp_mouse(Vector2(640.0, 400.0))
	await sleep(1.5)
	step = 1
	g.money = 60000.0
	faked("the purse holds $60,000 (g.money)")
	await frames(4)
	await shape()
	await furnish()
	await open_up()
	await rearrange()
	await for_me()
	await standard()
	finish()


func shape() -> void:
	begin(1)
	var d = g.draft
	at = clear_deck(Vector2i(5, 4))
	had = g.count_rooms("buffet")
	await in_hand("buffet")
	await shut_shelf_keep("buffet")
	await drag(at, at + Vector2i(1, 1), "a Buffet two by two")
	check(not d.on() and g.count_rooms("buffet") == had, "that is refused")
	check(tannoy_said("at least"), "and the tannoy says how big it must be")
	if g.tool != "buffet":
		await in_hand("buffet")
		await shut_shelf_keep("buffet")
	await drag(at, at + Vector2i(4, 3), "a Buffet five by four")
	check(d.stage == "door" and d.rect == Rect2i(at, Vector2i(5, 4)), "the shape is kept: %s" % d.rect)
	check(g.view.iso.zoom > 45.0, "the camera has gone in close (%d pixels to a square)" % int(g.view.iso.zoom))
	await point_at(in_room(5.0, 1.5))
	await sleep(0.2)
	check(d.door == 3 and d.gap == 1, "the door follows the pointer to the right-hand wall")
	await point_at(in_room(3.5, 4.0))
	await shot("door")
	await click_at(in_room(3.5, 4.0), "the near wall, for the door")
	check(d.stage == "kit" and d.door == 0 and d.gap == 3, "the door is there")


func clear_deck(size: Vector2i) -> Vector2i:
	# Somewhere with nothing on it or beside it, clear of the panels.
	for y in range(3, g.GH - size.y):
		for x in range(8, g.hull_w - size.x):
			var free := true
			for a in range(-1, size.x + 1):
				for b in range(-1, size.y + 1):
					free = free and g.is_deck(Vector2i(x + a, y + b)) and g.walkable(Vector2i(x + a, y + b)) and not g.reserved(Vector2i(x + a, y + b)) and g.levels.outdoors(Vector2i(x + a, y + b)) == g.levels.outdoors(Vector2i(x, y))
			if free and tile_px(Vector2i(x + size.x, y)).x < 900.0:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func shut_shelf_keep(tool: String) -> void:
	# The shelf covers nothing here; it is put away without dropping the tool.
	await sleep(0.2)
	check(g.tool == tool, "the %s stays in hand" % tool)


func furnish() -> void:
	begin(2)
	var d = g.draft
	check(g.draft_panel.visible and g.draft_panel.btn_open.locked, "the catalogue is open, and the room cannot be yet: %s" % d.problem())
	await shot("empty")
	await tile("hotplate")
	await click_at(in_room(1.8, 0.8), "the back wall, for the hot plate")
	check(d.kit.size() == 1, "the hot plate stands there")
	await tile("diner")
	await click_at(in_room(1.1, 2.0), "a table")
	check(d.kit.size() == 2 and not g.draft_panel.btn_open.locked, "one table, and it may open")
	await point_at(in_room(1.1, 2.0))
	await sleep(0.2)
	await shot("refused")
	await click_at(in_room(1.1, 2.0), "the same place again")
	check(d.kit.size() == 2, "there is a table there already: %s" % d.why)
	await click_at(in_room(2.8, 2.0), "a second table")
	await click_at(in_room(1.1, 3.1), "a third")
	check(d.kit.size() == 4 and d.serves() == 6, "three tables serve %d" % d.serves())
	await press(in_room(2.5, 2.5), MOUSE_BUTTON_RIGHT)
	check(d.hand == "" and d.on(), "a right-click empties the hand")


func open_up() -> void:
	begin(3)
	var money: float = g.money
	var due: float = g.draft.cost()
	check(due == 20 * 60 + 240 + 3 * 750, "the button says $%d" % int(due))
	await click_ctrl(g.draft_panel.btn_open, "Open it")
	await sleep(1.0)
	check(g.count_rooms("buffet") == had + 1 and is_equal_approx(g.money, money - due) and not g.draft.on(), "the Buffet stands, for $%d" % int(money - g.money))
	check(not g.draft_panel.visible and g.details.visible, "the catalogue is shut, and the room's own card is up")
	check(g.view.whole, "and the camera is back where it was")
	before = await card_picture()
	check(before != null, "the card has a photograph of the room")
	await shot("open")


func card_picture() -> Image:
	# What the card shows for the room, or null when it is the standard picture, or blank.
	await frames(3)
	var pics: Array = g.details.items.filter(func(it): return it["k"] == "pic")
	if pics.is_empty() or pics[0].get("photo") == null:
		return null
	var im: Image = pics[0]["photo"].get_image()
	return null if im.is_invisible() else im


func rearrange() -> void:
	begin(4)
	var r = g.rooms[-1]
	if g.selected != r:
		await click_room(r, "the Buffet")
	await click_ctrl(g.details.btn_kit, "Rearrange the furniture")
	await sleep(1.0)
	check(g.draft.on() and g.draft.room == r and g.draft.kit.size() == 4, "its furniture is back on the drawing board")
	var t: Array = g.draft.kit[-1]
	await click_at(in_room(t[1], t[2]), "the last table")
	check(g.draft.hand == "diner" and g.draft.kit.size() == 3, "it is picked up")
	await press(in_room(2.5, 2.5), MOUSE_BUTTON_RIGHT)
	var money: float = g.money
	check(g.draft_panel.btn_open.title == "Done: $375 back", "the button says \"%s\"" % g.draft_panel.btn_open.title)
	await click_ctrl(g.draft_panel.btn_open, "Done")
	await sleep(1.0)
	check(r.cap == 4 and is_equal_approx(g.money, money + 375.0), "it serves %d now, and $%d came back" % [r.cap, int(g.money - money)])
	var after: Image = await card_picture()
	check(before != null and after != null and before.get_data() != after.get_data(), "and the card's photograph shows it a table short")
	await shot("card")
	await close_details()


func for_me() -> void:
	begin(5)
	await in_hand("bar")
	var bars: int = g.count_rooms("bar")
	var c: Vector2i = clear_deck(Vector2i(4, 3))
	await drag(c, c + Vector2i(3, 2), "a Bar four by three")
	check(g.draft.stage == "door", "the shape is kept")
	await click_at(in_room(2.5, 3.0), "the near wall, for the door")
	await click_ctrl(g.draft_panel.btn_fill, "Furnish it for me")
	await sleep(0.3)
	check(g.draft.problem() == "" and g.draft.serves() > 3, "it is furnished, and would serve %d" % g.draft.serves())
	await shot("for_me")
	await click_ctrl(g.draft_panel.btn_open, "Open it")
	await sleep(1.0)
	check(g.count_rooms("bar") == bars + 1 and g.rooms[-1].cap > 3, "the Bar stands")
	await close_details()


func standard() -> void:
	begin(6)
	await in_hand("toilet")
	var n: int = g.count_rooms("toilet")
	var money: float = g.money
	await place("the Toilets", open_spot("toilet"))
	check(g.count_rooms("toilet") == n + 1 and is_equal_approx(g.money, money - 600.0) and g.rooms[-1].kit.is_empty(), "standard Toilets for one click and $600")
	check(g.tool == "toilet", "and the next one is in hand")
	await drop_tool()
	await shot("done")
