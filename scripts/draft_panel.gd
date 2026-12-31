extends Control
# The furniture catalogue: beside the room being designed, what it will serve and cost, what it still needs, and a tile
# for every piece. scripts/drafting.gd holds the drawing; this shows it and passes the clicks on.

const ShelfButton = preload("res://scripts/shelf_button.gd")
const Furniture = preload("res://scripts/furniture.gd")
const Pieces = preload("res://scripts/pieces3d.gd")

const W := 320.0
const TOP := 56.0
const PAD := 16.0
const LEFT := 944.0
const TILE := Vector2(92, 80)
const PANEL := Color("122134")
const GOLD := Color("dab25c")
const CREAM := Color("f4ecd5")
const MINT := Color("80d0bf")
const LOSS := Color("ffb3a3")
const SOFT := Color("a9b8c6")

static var pictures := {}      # piece -> its photograph, taken once


class PieceTile extends BaseButton:
	var piece := ""
	var held := false
	var spent := false      # one to a room, and it has one
	var picture: Texture2D

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var edge: Color = GOLD if held else (Color("a9c9e6") if is_hovered() and not spent else Color("4a7299"))
		draw_style_box(ShelfButton.box(Color("38628b") if held or (is_hovered() and not spent) else Color("2a4968"), edge, 2, 8), Rect2(Vector2.ZERO, size))
		if picture != null:
			draw_texture_rect(picture, Rect2(14, 3, 64, 46), false, Color(1, 1, 1, 0.35 if spent else 1.0))
		var font: Font = ThemeDB.fallback_font
		var name: String = Furniture.title(piece)
		var fs := 11
		while fs > 8 and font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - 8.0:
			fs -= 1
		draw_string(font, Vector2(4, 60), name, HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0, fs, SOFT if spent else CREAM)
		draw_string(font, Vector2(4, 74), "in place" if spent else "$" + ShelfButton.commas(int(Furniture.price_of(piece))), HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0, 11, SOFT if spent else GOLD)


var g
var font: Font
var tiles: Array = []
var shown := ""             # the type and stage the panel is laid out for
var rev := -1
var purse := -1
var lines: Array = []       # [text, colour, size] down the panel, above the tiles
var hint := ""
var hint_y := 0.0
var btn_fill: ShelfButton
var btn_door: ShelfButton
var btn_open: ShelfButton
var btn_drop: ShelfButton


func setup(game) -> void:
	g = game
	font = ThemeDB.fallback_font
	visible = false
	position = Vector2(LEFT, TOP)
	mouse_filter = Control.MOUSE_FILTER_STOP
	btn_fill = button("plain", "Furnish it for me", func(): g.draft.fill())
	btn_door = button("plain", "Move the door", func(): g.draft.choose_door())
	btn_open = button("hire", "Open it", func(): g.draft.finish())
	btn_drop = button("plain", "", func(): g.draft.cancel())


func button(kind: String, title: String, does: Callable) -> ShelfButton:
	var b := ShelfButton.new()
	b.kind = kind
	b.title = title
	b.chosen.connect(does)
	add_child(b)
	return b


func money(v: float) -> String:
	return "$" + ShelfButton.commas(roundi(absf(v)))


func refresh() -> void:
	var d = g.draft
	var on: bool = d.stage == "door" or d.stage == "kit"
	if not on:
		visible = false
		shown = ""
		return
	var key := "%s|%s|%s" % [d.type, d.stage, d.rect]
	if key == shown and rev == d.rev and purse == int(g.money):
		return
	if key != shown:
		stock_shelf(d)
	shown = key
	rev = d.rev
	purse = int(g.money)
	visible = true
	fill()
	layout()


func stock_shelf(d) -> void:
	for t in tiles:
		t.queue_free()
	tiles.clear()
	if d.stage != "kit":
		return
	for p in Furniture.PLANS[d.type][3]:
		var t := PieceTile.new()
		t.piece = p
		t.size = TILE
		t.pressed.connect(func():
			if not t.spent:
				g.draft.take(p))
		add_child(t)
		tiles.append(t)
		photograph(p)
		t.picture = pictures.get(p)


func fill() -> void:
	var d = g.draft
	var std: Dictionary = d.standard()
	lines = [["Your " + str(std["name"]) if d.room == null else str(std["name"]), CREAM, 20], ["%d by %d squares" % [d.rect.size.x, d.rect.size.y], SOFT, 14]]
	hint = ""
	btn_drop.title = "Throw the plans away" if d.room == null else "Leave it as it was"
	if d.stage == "door":
		lines.append(["Click the wall where the door should go.", CREAM, 14])
		if not d.door_fits(d.door, d.gap):
			lines.append(["Nobody could get in there: something is outside it.", LOSS, 14])
		return
	var n: int = d.serves()
	var seats: int = Furniture.seats(d.kit)
	lines.append(["%s %d%s" % ["Sleeps" if g.BERTHS.has(d.type) else ("Seats" if d.type == "mess" else "Serves"), n, " crew on a break" if d.type == "mess" else ("" if g.BERTHS.has(d.type) else " at a time")], CREAM, 14])
	if seats > n:
		lines.append(["That is the most one steward can manage. The other %d places will stand empty." % (seats - n), LOSS, 14])
	elif d.staffed() and n > int(std["cap"]):
		lines.append(["More than the usual %d for one steward: visits take %d%% longer." % [int(std["cap"]), roundi((Furniture.pace(n, int(std["cap"]), true) - 1.0) * 100.0)], SOFT, 14])
	lines.append(["%s a day to run" % money(d.upkeep()), CREAM, 14])
	var no: String = d.problem()
	lines.append([no if no != "" else "Ready to open", LOSS if no != "" else MINT, 14])
	for t in tiles:
		t.held = d.hand != "" and Furniture.stock(d.hand) == t.piece
		t.spent = not t.held and Furniture.ONE.has(t.piece) and d.kit.any(func(it): return it[0] == t.piece)
		t.queue_redraw()
	hint = "Click to put it down. R turns it, right-click puts it back." if d.hand != "" else "Pick a piece, or click one in the room to move it."
	var due: float = d.cost()
	btn_open.title = ("Open it: %s" % money(due)) if d.room == null else ("Done" if due == 0.0 else ("Done: %s" % money(due) if due > 0.0 else "Done: %s back" % money(due)))
	btn_open.locked = no != ""


func layout() -> void:
	var y := PAD
	for l in lines:
		l.append(y)
		y += font.get_multiline_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, W - PAD * 2.0, l[2]).y + 5.0
	y += 5.0
	for i in tiles.size():
		tiles[i].position = Vector2(PAD + (i % 3) * (TILE.x + 6.0), y + int(i / 3.0) * (TILE.y + 6.0))
	y += ceili(tiles.size() / 3.0) * (TILE.y + 6.0)
	var kit: bool = g.draft.stage == "kit"
	for b in [btn_fill, btn_door, btn_open]:
		b.visible = kit
	if kit:
		hint_y = y + font.get_ascent(12) + 2.0
		y += font.get_multiline_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, W - PAD * 2.0, 12).y + 10.0
		var half: float = (W - PAD * 2.0 - 6.0) / 2.0
		place(btn_fill, Rect2(PAD, y, half, 34))
		place(btn_door, Rect2(PAD + half + 6.0, y, half, 34))
		place(btn_open, Rect2(PAD, y + 41.0, W - PAD * 2.0, 46))
		y += 94.0
	place(btn_drop, Rect2(PAD, y, W - PAD * 2.0, 34))
	size = Vector2(W, y + 34.0 + PAD)
	queue_redraw()


func place(b: Control, r: Rect2) -> void:
	b.position = r.position
	b.size = r.size


func _draw() -> void:
	draw_style_box(ShelfButton.box(PANEL, GOLD, 2, 10), Rect2(Vector2.ZERO, size))
	for l in lines:
		var f: Font = ShelfButton.heavy() if l[2] > 16 else font
		draw_multiline_string(f, Vector2(PAD, l[3] + f.get_ascent(l[2])), l[0], HORIZONTAL_ALIGNMENT_LEFT, W - PAD * 2.0, l[2], -1, l[1])
	if hint != "":
		draw_multiline_string(font, Vector2(PAD, hint_y), hint, HORIZONTAL_ALIGNMENT_LEFT, W - PAD * 2.0, 12, -1, SOFT)


func photograph(piece: String) -> void:
	# A picture of the piece itself, taken once in a little studio of its own.
	if pictures.has(piece) or DisplayServer.get_name() == "headless":
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(128, 92)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var m := MeshInstance3D.new()
	m.mesh = Pieces.mesh("bed0" if piece == "bed" else piece)
	m.material_override = g.view.ship.toy
	vp.add_child(m)
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = Vector3(-52, -72, 0)
	lamp.light_energy = 0.9
	vp.add_child(lamp)
	var box: AABB = m.mesh.get_aabb()
	var cam := Camera3D.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color.WHITE
	e.ambient_light_energy = 0.5
	cam.environment = e
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.rotation_degrees = Vector3(-35.264389, -45.0, 0)
	cam.size = maxf((box.size.x + box.size.z) * 0.5 + box.size.y * 0.85, (box.size.x + box.size.z) * 0.72 * 92.0 / 128.0) * 1.1
	cam.position = box.get_center() + cam.basis.z * 20.0
	vp.add_child(cam)
	add_child(vp)
	pictures[piece] = vp.get_texture()
