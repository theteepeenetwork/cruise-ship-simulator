extends RefCounted
# Designing a room: drag out its shape, click a wall for the door, then stand the furniture where you want it.
#
# Nothing is built or paid for until "Open it". Until then the room is a drawing: `stage` says how far along it is, and
# scripts/draft_panel.gd (the catalogue), scripts/ship_view.gd and scripts/ship3d.gd show what is here. A room already on
# the deck comes back here to be rearranged: it stays open while you think, and only the difference is paid.
# The rules of what may stand where are in scripts/furniture.gd.

const Furniture = preload("res://scripts/furniture.gd")

var g
var stage := ""              # "" nothing, "shape" being dragged out, "door", or "kit"
var type := ""
var anchor := Vector2i()     # the square the drag began on
var rect := Rect2i()
var door := 0
var gap := 0
var kit: Array = []
var hand := ""               # the piece in the hand
var turned := 0.0
var spot: Array = []         # where it would stand: [piece, x, z, turned by]
var why := ""                # and why it may not, if it may not
var room = null              # the room on the deck being rearranged, or null for a new one
var had: Array = []          # what it had in it
var rev := 0                 # goes up whenever the drawing changes


func setup(game) -> void:
	g = game


func on() -> bool:
	return stage != ""


func furnishing() -> bool:
	return stage == "kit"


func deck() -> int:
	return g.deck_of(rect.position)


func cancel() -> void:
	if stage == "kit" or stage == "door":
		g.view.go_back()
	stage = ""
	hand = ""
	room = null
	kit = []
	rev += 1


func standard() -> Dictionary:
	return g.DEFS[type]


func staffed() -> bool:
	return g.STAFFED.has(type)


# ---------------------------------------------------------------- 1. the shape
func grab(cell: Vector2i) -> void:
	# The mouse went down with a room in the hand. Letting go here buys the standard one; dragging draws a shape.
	type = g.tool
	anchor = cell
	rect = Rect2i(cell, Vector2i.ONE)
	stage = "shape"
	room = null
	kit = []
	hand = ""
	rev += 1


func dragged() -> bool:
	return rect.size != Vector2i.ONE


func stretch(cell: Vector2i) -> void:
	if g.is_deck(cell) and g.deck_of(cell) == g.deck_of(anchor):
		var to := Rect2i(Vector2i(mini(anchor.x, cell.x), mini(anchor.y, cell.y)), (cell - anchor).abs() + Vector2i.ONE)
		if to != rect:
			rect = to
			rev += 1


func shape_refusal() -> String:
	# Why this shape will not do, or "".
	var no: String = Furniture.fits_type(type, rect.size)
	return no if no != "" else g.levels.refusal(type, rect.position, -1, rect.size)


func let_go() -> void:
	# The end of the drag.
	if shape_refusal() != "":
		var small: String = Furniture.fits_type(type, rect.size)
		g.announce_text("The %s: %s." % [g.DEFS[type]["name"], small.to_lower()] if small != "" else shape_refusal() + ".")
		g.sfx("error")
		cancel()
		return
	if not g.lux.may_build(g, type):
		g.announce_text(g.lux.refusal(g, type))
		g.sfx("error")
		cancel()
		return
	g.tool = ""      # the shelf's room is out of the hand: from here on it is this one
	g.menu.set_open("")
	choose_door()
	g.view.visit(g.room_px(rect))


# ---------------------------------------------------------------- 2. the door
func choose_door() -> void:
	stage = "door"
	hand = ""
	if not door_fits(door, mini(gap, side(door) - 1)):
		var all: Array = doors()
		if not all.is_empty():
			door = all[0][0]
			gap = all[0][1]
	gap = mini(gap, side(door) - 1)
	rev += 1


func side(d: int) -> int:
	return rect.size.x if d % 2 == 0 else rect.size.y


func doors() -> Array:
	# Every [side, square] there could be a door: the near walls first, from the middle outwards.
	var out: Array = []
	for d in 4:
		var n: int = side(d)
		var row: Array = range(n)
		row.sort_custom(func(a, b): return absf(a - n / 2.0 + 0.4) < absf(b - n / 2.0 + 0.4))
		for i in row:
			if door_fits(d, i):
				out.append([d, i])
	return out


func door_fits(d: int, i: int) -> bool:
	if i < 0 or i >= side(d):
		return false
	var e: Vector2i = g.entry_for(rect, d, i)[0]
	return g.walkable(e) and not g.stairs.has(e)


func point_door(at: Vector2) -> void:
	# The wall square nearest the pointer, in squares from the room's corner.
	var near := INF
	var pick: Array = []
	for d in 4:
		for i in side(d):
			var m: Vector2 = [Vector2(i + 0.5, rect.size.y), Vector2(0, i + 0.5), Vector2(i + 0.5, 0), Vector2(rect.size.x, i + 0.5)][d]
			if m.distance_to(at) < near:
				near = m.distance_to(at)
				pick = [d, i]
	if pick != [door, gap]:
		door = pick[0]
		gap = pick[1]
		rev += 1


func set_door() -> void:
	if not door_fits(door, gap):
		g.sfx("error")
		return
	stage = "kit"
	g.sfx("clunk")
	rev += 1


# ---------------------------------------------------------------- 3. the furniture
func open_room(r) -> void:
	# Rearrange a room that is on the deck.
	cancel()
	type = r.type
	rect = r.rect
	door = r.door
	gap = r.gap if r.gap >= 0 else int(side(r.door) / 2.0)
	kit = Furniture.recipe(type) if r.kit.is_empty() else r.kit.duplicate(true)
	had = kit.duplicate(true)
	room = r
	stage = "kit"
	g.tool = ""
	g.selected = null
	g.view.visit(g.room_px(rect))
	rev += 1


func refuse_edit(r) -> String:
	# Why a room may not be rearranged now, or "".
	if g.phase == g.PH_DISEMBARK:
		return "Not while passengers are filing off."
	if g.BERTHS.has(r.type) and g.phase != g.PH_PORT and g.phase != g.PH_REPORT:
		return "Somebody is living in it. Wait until we're back in port."
	return ""


func take(piece: String) -> void:
	# A piece off the catalogue, or put back if it was already in the hand.
	hand = "" if Furniture.stock(hand) == piece and hand != "" else Furniture.quilted(piece, kit)
	spot = []
	rev += 1


func aim(at: Vector2) -> void:
	# The pointer, in squares from the room's corner: where would the piece in the hand go?
	if stage == "door":
		point_door(at)
	elif stage == "kit" and hand != "":
		var to: Array = Furniture.settle(type, rect.size, door, gap, kit, hand, at, turned)
		if to != spot:
			spot = to
			why = Furniture.refusal(type, rect.size, door, gap, kit, spot)
			rev += 1


func press(at: Array) -> void:
	# A click. `at` is the pointer in squares from the room's corner, at the height of the floor and then of furniture.
	match stage:
		"door":
			point_door(at[0])
			set_door()
		"kit":
			if hand != "":
				aim(at[0])
				if why == "" and not spot.is_empty():
					kit.append(spot)
					g.sfx("clunk")
					hand = "" if Furniture.ONE.has(hand) else Furniture.quilted(Furniture.stock(hand), kit)
					spot = []
				else:
					g.sfx("error")
			else:
				lift(at)
			rev += 1


func lift(at: Array) -> void:
	# Pick up the piece under the pointer.
	var pick := -1
	var near := INF
	for p in at:
		for i in kit.size():
			var f: Rect2 = Furniture.floor_of(kit[i])
			if f.grow(0.05).has_point(p) and f.get_center().distance_to(p) < near:
				near = f.get_center().distance_to(p)
				pick = i
		if pick >= 0:
			break
	if pick >= 0:
		hand = kit[pick][0]
		turned = float(posmod(roundi(float(kit[pick][3]) / 90.0), 4) * 90)
		kit.remove_at(pick)
		spot = []


func drop() -> void:
	# The right button: what is in the hand goes back to the shop, and a room without walls yet is forgotten.
	if stage == "kit":
		hand = ""
		rev += 1
	else:
		cancel()


func turn() -> void:
	if stage == "kit":
		turned = fposmod(turned - 90.0, 360.0)
		spot = []
		rev += 1


func fill() -> void:
	# "Furnish it for me": what is missing, then as many places as will go and the money allows.
	# Where the furniture stands may waste the room, so it is also tried from bare boards, and the fuller of the two is kept.
	hand = ""
	var purse: float = maxf(0.0, g.money - cost())
	var most: int = Furniture.most_useful(int(standard()["cap"]), staffed())
	var about: Array = kit.duplicate(true)
	kit = Furniture.fill(type, rect.size, door, gap, about, purse, most)
	var again: Array = Furniture.fill(type, rect.size, door, gap, [], purse + Furniture.price(type, Vector2i.ZERO, about), most)
	if Furniture.missing(type, again).is_empty() and Furniture.seats(again) > Furniture.seats(kit):
		kit = again
		for it in about:      # and whatever was only there to be looked at, wherever there is still a place for it
			if Furniture.places(it[0]) == 0 and Furniture.refusal(type, rect.size, door, gap, kit, it) == "":
				kit.append(it)
	rev += 1


# ---------------------------------------------------------------- the bill
func cost() -> float:
	# What is to pay: all of a new room, or for one that stood here what is new, less half of what has gone.
	if room == null:
		return Furniture.price(type, rect.size, kit)
	var left: Array = had.map(func(it): return Furniture.stock(it[0]))
	var sum := 0.0
	for it in kit:
		var i: int = left.find(Furniture.stock(it[0]))
		if i >= 0:
			left.remove_at(i)
		else:
			sum += Furniture.price_of(it[0])
	for p in left:
		sum -= Furniture.price_of(p) * 0.5
	return sum


func serves() -> int:
	return Furniture.serves(type, kit, int(standard()["cap"]), staffed())


func upkeep() -> float:
	return Furniture.upkeep(float(standard()["upkeep"]), serves(), int(standard()["cap"]))


func missing() -> Array:
	return Furniture.missing(type, kit)


func problem() -> String:
	# Why it cannot open yet, or "".
	var short: Array = missing()
	if not short.is_empty():
		return "Still needs: " + ", ".join(short)
	var no: String = Furniture.fault(type, rect.size, door, gap, kit)
	if no != "":
		return no
	if room == null and not g.can_place(type, rect.position, door, rect.size, gap) or not door_fits(door, gap):
		return "Something is in the way of it now"
	if cost() > g.money:
		return "$%d short" % ceili(cost() - g.money)
	return ""


func finish() -> bool:
	# "Open it": pay, and there it is.
	if stage != "kit" or problem() != "":
		g.sfx("error")
		return false
	var r = room
	if r == null:
		r = g.place_room(type, rect.position, door, false, {"size": rect.size, "gap": gap, "kit": kit})
		if r == null:
			g.sfx("error")
			return false
	else:
		g.money -= cost()
		g.refurnish(r, kit, door, gap)
		g.sfx("build")
	cancel()
	g.selected = r
	return true


func tick() -> void:
	# Once a frame: the plans are put away if another tool is picked up, or the room they were for has gone.
	if stage == "" or stage == "shape":
		return
	if g.tool != "" or (room != null and (room.dead or refuse_edit(room) != "")):
		cancel()
	elif g.view.ship != null and g.view_deck == deck() and not g.shot_mode:      # the camera may be moving under a still pointer
		aim(g.draft_point(g.get_global_mouse_position()))
