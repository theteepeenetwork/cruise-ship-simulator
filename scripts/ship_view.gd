extends Node2D
# Cruise Shipulator - the view of the ship. The game (game.gd) owns the rules; this only looks at its state and shows it.
#
# Two parts. scripts/ship3d.gd is the ship herself, in three dimensions, behind everything. On top of her, flat, go the
# things you read: room names, icon bubbles, signs, floating money, the label on the build ghost, the weather. Both go by
# the same pair of functions (scripts/iso.gd), and so do the mouse and the tour.
#
# It also holds the camera: the whole ship is in view until the player pans or zooms, and again when they ask for it.
# Nothing here touches the game's random numbers: effects use their own generator.

const RoomArt = preload("res://scripts/room_art.gd")
const WeatherArt = preload("res://scripts/weather_art.gd")
const Ship3D = preload("res://scripts/ship3d.gd")
const Iso = preload("res://scripts/iso.gd")
const Ships = preload("res://scripts/ships.gd")
const ShelfButton = preload("res://scripts/shelf_button.gd")

signal coin(amount: float)      # a room just took some money (for the till sound)

const INK := Color("211c33")
const PS := 1.2                 # the flat portraits are drawn a little larger than life
const CREAM := Color(0.96, 0.93, 0.82)
const BRASS := Color(0.89, 0.69, 0.29)
const MINT := Color("80d0bf")
const CORAL := Color("d86954")
const NEAREST := 84.0           # as far in as the wheel will go: screen pixels to a square
const SKIN := [Color(1.0, 0.86, 0.72), Color(0.95, 0.76, 0.6), Color(0.8, 0.6, 0.44), Color(0.6, 0.42, 0.3), Color(0.45, 0.31, 0.22)]
# What each passenger type wears. The body colour matches the type's colour in the HUD.
const BODY := {
	"regular": Color(0.82, 0.83, 0.87), "pensioner": Color(0.72, 0.62, 0.92), "family": Color(1.0, 0.6, 0.2),
	"party": Color(1.0, 0.3, 0.65), "roller": Color(1.0, 0.84, 0.25), "culture": Color(0.2, 0.7, 0.65),
	"pincher": Color(0.55, 0.65, 0.4), "steward": Color(0.97, 0.97, 0.97), "cleaner": Color(0.25, 0.5, 0.95),
	"engineer": Color(0.33, 0.36, 0.42), "officer": Color(0.13, 0.2, 0.45), "swell": Color(0.46, 0.22, 0.62),
}


class Layer extends Node2D:
	var fn: Callable
	func _draw() -> void:
		fn.call(self)


var g                          # the game
var ship: Ship3D               # nothing under --headless: there is nobody to look at her
var iso: Iso
var names_layer: Layer
var live_layer: Layer
var sky_layer: Layer           # rain and lightning, over everything on deck (scripts/weather_art.gd)
var sky_was := 0
var t := 0.0                   # seconds since the window opened: the sea never stops
var at := 0.0                  # animation clock: stands still while the game is paused
var rng := RandomNumberGenerator.new()
var layout_key := ""
var names_key := ""
var floaters: Array = []       # [flat position, text, age, colour]
var last_income := {}          # room -> income when last looked at
var TILE := 30
var atlas: ImageTexture = null
var live_t := 1.0
var widths := {}
const KINDS := ["regular", "pensioner", "family", "party", "roller", "culture", "pincher", "steward", "cleaner", "engineer", "officer", "swell"]      # new kinds go on the end: the rows above are looked up by number
const CELL := Vector2(36, 40)
const CELL_O := Vector2(15, 24)      # where a person's position sits inside a cell
var font: Font
var deck_pill := Rect2()       # where "Tab swaps" was last drawn
var whole := true              # the whole ship in view, whatever size she is. False once the player has moved the camera
var fresh := true              # the first look at her: no gliding into place


func setup(game) -> void:
	g = game
	TILE = g.TILE
	font = ThemeDB.fallback_font
	rng.seed = 20261227
	if DisplayServer.get_name() == "headless":
		iso = Iso.new()
	else:
		ship = Ship3D.new()
		add_child(ship)
		ship.setup(g)
		iso = ship.iso
	names_layer = Layer.new()
	names_layer.fn = draw_names
	add_child(names_layer)
	live_layer = Layer.new()
	live_layer.fn = draw_live
	add_child(live_layer)
	sky_layer = Layer.new()
	sky_layer.fn = func(ci: CanvasItem): WeatherArt.sky(ci, t, sea_state(), g.detail.low())
	add_child(sky_layer)
	bake()


func _process(delta: float) -> void:
	if g == null or g.menu == null:
		return
	t += delta
	if g.speed > 0 and not g.modal_open():
		at += delta * [0.0, 1.0, 1.5, 0.0, 2.2][clampi(g.speed, 0, 4)]
	watch_income(delta)
	look(delta)
	var low: bool = g.detail.low()
	if low:      # everybody aboard, thirty times a second and no more
		live_t += delta
		if live_t < 1.0 / 30.0:
			return
		live_t = fmod(live_t, 1.0 / 30.0)
	if ship != null:
		ship.simple(low)
		var key := "%d|%d|%d|%s|%d|%s|%d|%s|%d" % [g.refit.level("gangway") * 10 + g.refit.level("lifeboats"), g.layout_rev, g.view_deck, g.decks, g.hull_w, at_quay(), g.rooms.size(), low, 0 if g.draft.room == null else vid(g.draft.room)]
		if key != layout_key:
			layout_key = key
			ship.rebuild()
		show_ghost()
		ship.animate(at, t)
		var nkey := "%s@%s%.2f" % [key, iso.origin, iso.zoom]
		if nkey != names_key:
			names_key = nkey
			names_layer.queue_redraw()
	live_layer.queue_redraw()
	if sea_state() > 0 or sky_was > 0:      # a calm sky is an empty one, and is left alone
		sky_was = sea_state()
		sky_layer.queue_redraw()


func sea_state() -> int:
	# 0 calm, 1 choppy, 2 a storm: only ever rough out at sea.
	return g.weather.today if g.phase == g.PH_SEA else 0


func at_quay() -> bool:
	return g.phase == g.PH_PORT or g.phase == g.PH_BOARDING or g.phase == g.PH_DISEMBARK or g.phase == g.PH_REPORT or not g.port_today.is_empty()


func h2(x: int, y: int) -> int:
	# A cheap fixed scramble, so decoration varies from place to place but never flickers.
	return absi((x * 73856093) ^ (y * 19349663)) % 1000


func vid(o) -> int:
	return posmod(int(o.get_instance_id() % 9973), 9973)


# ================================================================ the camera
func window_area() -> Rect2:
	# The part of the window the ship has to herself: under the top bar, over the menu and whatever shelf is open.
	var bottom := 700.0
	if g.menu.open != "" and g.menu.shelves.has(g.menu.open):
		bottom = g.menu.shelves[g.menu.open].position.y
	return Rect2(14, 62, 1252, bottom - 66)


func fit() -> Array:
	# [zoom, origin] that puts the whole ship in the middle of that.
	var box := Rect2(Vector2.INF, Vector2.ZERO)
	var was: Array = [iso.zoom, iso.origin]
	iso.zoom = 1.0
	iso.origin = Vector2.ZERO
	var top: float = g.view_deck * Iso.STOREY
	for p in Ship3D.outline(g.hull_w, 0.5):
		for y in [Ship3D.KEEL + 0.6, top + 0.8]:
			var q: Vector2 = iso.see(Vector3(p.x, y, p.y))
			box = Rect2(q, Vector2.ZERO) if box.position == Vector2.INF else box.expand(q)
	iso.zoom = was[0]
	iso.origin = was[1]
	var area: Rect2 = window_area()
	var z: float = minf(area.size.x / box.size.x, area.size.y / box.size.y)
	return [z, area.get_center() - box.get_center() * z]


func launch() -> void:
	# A new ship: a look along her from the bow, with streamers, and then all of her.
	whole = true
	fresh = false
	launched = 0.0
	iso.zoom = 70.0
	iso.origin = window_area().get_center() - (iso.see(Vector3(g.hull_w - 2.0, g.view_deck * Iso.STOREY, 10)) - iso.origin)


func draw_launch(ci: CanvasItem) -> void:
	if launched >= LAUNCH:
		return
	var fade: float = clampf(minf(launched * 3.0, (LAUNCH - launched) * 1.6), 0.0, 1.0)
	for i in 150:      # streamers: a fixed scramble, never the game's dice
		var h: int = h2(i, 77)
		var fall: float = launched * (150.0 + h % 170) - (h % 9) * 34.0
		var at_px := Vector2(float(h2(i, 5)) * 1.28 + sin(launched * 3.0 + i) * 16.0, 40.0 + fall)
		if at_px.y > 44.0 and at_px.y < 700.0:
			ci.draw_set_transform(at_px, launched * (2.0 + i % 5) + i)
			ci.draw_rect(Rect2(-6, -2, 12, 4), Color([BRASS, CORAL, MINT, CREAM, Color("7fc4e6")][i % 5], fade))
	ci.draw_set_transform(Vector2.ZERO)
	var she: Dictionary = Ships.get_ship(g.refit.level("hull"))
	var plate := Rect2(320, 300, 640, 104)
	RoomArt.box(ci, plate, Color(0.05, 0.13, 0.21, 0.92 * fade), 12, Color(BRASS, fade), 2)
	ci.draw_string(font, plate.position + Vector2(0, 52), str(she["name"]), HORIZONTAL_ALIGNMENT_CENTER, plate.size.x, 34, Color(BRASS, fade))
	ci.draw_string(font, plate.position + Vector2(0, 82), "%d squares from stern to bow, and room for %d decks" % [she["cols"], she["decks"]], HORIZONTAL_ALIGNMENT_CENTER, plate.size.x, 16, Color(CREAM, fade))


const LAUNCH := 4.5
var launched := LAUNCH         # seconds since the new ship went down the slip


func look(delta: float) -> void:
	launched = minf(LAUNCH, launched + delta)
	if whole:
		var want: Array = fit()
		var k: float = 1.0 if fresh or g.autotest else 1.0 - exp(-delta * (16.0 if launched >= LAUNCH else 1.7))
		iso.zoom = lerpf(iso.zoom, want[0], k)
		iso.origin = iso.origin.lerp(want[1], k)
		if absf(iso.zoom - want[0]) < 0.01 and iso.origin.distance_to(want[1]) < 0.3:
			iso.zoom = want[0]
			iso.origin = want[1]
		fresh = false
	elif not glide.is_empty():
		var k: float = 1.0 if g.autotest else 1.0 - exp(-delta * 9.0)
		iso.zoom = lerpf(iso.zoom, glide[0], k)
		iso.origin = iso.origin.lerp(glide[1], k)
		if absf(iso.zoom - glide[0]) < 0.02 and iso.origin.distance_to(glide[1]) < 0.4:
			iso.zoom = glide[0]
			iso.origin = glide[1]
			glide = []
			visiting = not was_at.is_empty()
	elif not g.modal_open() and g.open_panel_name() == "" and get_viewport().gui_get_focus_owner() == null:
		var push := Vector2(Input.get_axis("ui_right", "ui_left"), Input.get_axis("ui_down", "ui_up"))
		if push != Vector2.ZERO:
			pan(push * delta * 620.0)
	if ship != null and aimed != [iso.zoom, iso.origin]:
		aimed = [iso.zoom, iso.origin]
		ship.aim(get_viewport_rect().size)


var aimed := []


var glide: Array = []          # [zoom, origin] the camera is on its way to, until the player takes it
var was_at: Array = []         # [zoom, origin, whole] before it went to look at the room being designed
var visiting := false          # and it has got there and not been moved since


func visit(r: Rect2) -> void:
	# In close on a stretch of deck, to the left of the furniture catalogue.
	if was_at.is_empty():
		was_at = [iso.zoom, iso.origin, whole]
	var box: Vector2 = iso.bounds(r, 0.6).size / iso.zoom
	var z: float = clampf(minf(800.0 / box.x, 480.0 / box.y) * 0.9, iso.zoom, 66.0)
	whole = false
	glide = [z, Vector2(472, 392) + (iso.origin - iso.to_view(r.get_center(), 0.3)) * (z / iso.zoom)]


func go_back() -> void:
	# The room is done with: back to where the camera was, unless it has been moved since.
	if not was_at.is_empty() and not whole and (not glide.is_empty() or visiting):
		whole = was_at[2]
		glide = [] if whole else [was_at[0], was_at[1]]
	was_at = []
	visiting = false


func pan(by: Vector2) -> void:
	whole = false
	glide = []
	visiting = false
	iso.origin += by
	# she never quite leaves the window
	var mid: Vector2 = iso.see(Vector3(clampf(0.0, 0.0, g.hull_w), 0, 10))
	var bow: Vector2 = iso.see(Vector3(g.hull_w, 0, 10))
	var area: Rect2 = window_area()
	iso.origin.x += maxf(0.0, area.position.x + 60.0 - bow.x) - maxf(0.0, mid.x - area.end.x + 60.0)
	iso.origin.y += maxf(0.0, area.position.y + 40.0 - mid.y) - maxf(0.0, bow.y - area.end.y + 40.0)


func zoom_by(k: float, about: Vector2) -> void:
	# Closer or further, with whatever is under the pointer staying there. Right out is the whole ship again.
	var want: float = clampf(iso.zoom * k, 1.0, NEAREST)
	if want <= float(fit()[0]):
		whole = true
		return
	whole = false
	iso.origin = about + (iso.origin - about) * (want / iso.zoom)
	iso.zoom = want
	pan(Vector2.ZERO)


func on_screen(flat: Rect2) -> Rect2:
	# Where a stretch of deck, given in flat pixels, is in the window.
	return iso.bounds(flat)


func _unhandled_input(e: InputEvent) -> void:
	if g == null or g.menu == null or g.modal_open() or g.open_panel_name() != "":
		return
	if e is InputEventMouseButton and e.pressed and (e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		zoom_by(1.12 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12, e.position)
	elif e is InputEventMagnifyGesture:
		zoom_by(e.factor, e.position)
	elif e is InputEventPanGesture:      # two fingers on a trackpad
		pan(-e.delta * 12.0)
	elif e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_MIDDLE) != 0:
		pan(e.relative)
	elif e is InputEventKey and e.pressed:
		match e.keycode:
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
				zoom_by(1.2, window_area().get_center())
			KEY_MINUS, KEY_KP_SUBTRACT:
				zoom_by(1.0 / 1.2, window_area().get_center())
			KEY_F, KEY_HOME:
				whole = true
			KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
				whole = false
				return
			_:
				return
	else:
		return
	get_viewport().set_input_as_handled()


# ================================================================ names: only when the layout or the camera changes
func draw_names(ci: CanvasItem) -> void:
	var size: int = clampi(int(iso.zoom * 0.36), 8, 13)
	for r in g.rooms:
		if not g.seen(r.rect.position) or (r.type == "cabins" and iso.zoom < 34.0 and r != g.selected):      # everybody knows a row of beds, and there are a lot of them
			continue
		var px: Rect2 = g.room_px(r.rect)
		var nm: String = str(g.DEFS[r.type]["name"])
		var w: float = font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 10.0
		var c: Vector2 = iso.to_view(px.position + Vector2(px.size.x * 0.5, 0), 1.42)
		RoomArt.box(ci, Rect2(c - Vector2(w * 0.5, size * 0.5 + 2.0), Vector2(w, size + 5.0)), Color(0.07, 0.1, 0.16, 0.78), 6)
		ci.draw_string(font, c + Vector2(5.0 - w * 0.5, size * 0.5), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, size, CREAM)
	g.gangs.draw(ci, g, self)      # one, or as many as Dry Dock has fitted
	for c in g.stairs:
		if g.seen(c) and g.is_lift(c):
			label(ci, iso.to_view(g.centre(c), 1.55) - Vector2(9, 0), "LIFT", 9)


func label(ci: CanvasItem, at_px: Vector2, text: String, size: int) -> void:
	ci.draw_string_outline(font, at_px, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, INK)
	ci.draw_string(font, at_px, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, CREAM)


# ================================================================ the flat things that move
func draw_live(ci: CanvasItem) -> void:
	g.settle_insiders()
	if ship == null:
		return
	var s: float = clampf(iso.zoom / 27.0, 0.8, 1.9)
	var sailing: bool = g.phase != g.PH_PORT and g.phase != g.PH_REPORT
	for r in g.rooms:
		if g.seen(r.rect.position):
			room_signs(ci, r, sailing, s)
	for m in ship.marks:
		mark(ci, iso.see(m[0]), m, s)
	for f in floaters:
		var fa: float = clampf(1.0 - float(f[2]) / 1.4, 0.0, 1.0)
		var fp: Vector2 = iso.to_view(f[0], 1.0) + Vector2(-40, -float(f[2]) * 26.0)
		ci.draw_string_outline(font, fp, f[1], HORIZONTAL_ALIGNMENT_CENTER, 80, 14, 5, Color(0.05, 0.08, 0.12, fa))
		ci.draw_string(font, fp, f[1], HORIZONTAL_ALIGNMENT_CENTER, 80, 14, Color(f[3], fa))
	ghosts(ci)
	if at_quay() and g.phase != g.PH_REPORT:
		for i in 3:
			var gx: float = fposmod(t * (26.0 + i * 9.0) + i * 470.0, 1420.0) - 70.0
			var gy: float = 120.0 + i * 170.0 + sin(t * 0.7 + i * 2.1) * 40.0
			gull(ci, Vector2(gx, gy), sin(t * 7.0 + i) * 3.0)
	if g.upper_deck:
		pill(ci)
	draw_launch(ci)


func pill(ci: CanvasItem) -> void:
	var elsewhere := 0
	for p in g.pax:
		if p.state != g.ST_GONE and p.state != g.ST_ASHORE and g.deck_of(g.tile_of(p.pos)) != g.view_deck:
			elsewhere += 1
	var txt: String = "DECK %d of %d  ·  %d on other decks  ·  Page Up, Page Down" % [g.view_deck + 1, g.decks, elsewhere]
	var w: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	deck_pill = Rect2(1268 - w - 16, 678, w + 16, 18)
	if g.menu.open != "" and g.menu.shelves.has(g.menu.open):      # sit on top of the shelf instead
		deck_pill.position.y = minf(678.0, g.menu.shelves[g.menu.open].position.y - 24.0)
	RoomArt.box(ci, deck_pill, Color(0.05, 0.13, 0.21, 0.85), 9, BRASS, 1)
	ci.draw_string(font, deck_pill.position + Vector2(8, 13), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, CREAM)


func in_room(r, x: float, z: float, up: float) -> Vector2:
	# A place in a room, by how far across it and down it, and how high.
	var px: Rect2 = g.room_px(r.rect)
	return iso.to_view(px.position + px.size * Vector2(x, z), up)


func room_signs(ci: CanvasItem, r, sailing: bool, s: float) -> void:
	var ty: String = r.type
	var open: bool = sailing and g.room_open(r)
	var trimmings: bool = not g.detail.low()      # steam, spray and flies: nice to have
	match ty:
		"buffet" when trimmings and open:
			for i in 4:
				var ph: float = fmod(at * 0.45 + i * 0.27, 1.0)
				ci.draw_circle(in_room(r, 0.18 + i * 0.16, 0.32, 0.6 + ph * 0.7), (2.0 + ph * 3.5) * s, Color(1, 1, 1, 0.34 * (1.0 - ph)))
		"pool" when trimmings and sea_state() > 0:      # in rough weather the water has ideas of its own
			for i in 3 + sea_state() * 3:
				var ph2: float = fmod(t * (0.5 + 0.2 * sea_state()) + i * 0.29, 1.0)
				ci.draw_circle(in_room(r, 0.14 + 0.72 * WeatherArt.scramble(i, 37), 0.12 if i % 2 == 0 else 0.7, 0.2 + sin(ph2 * PI) * 0.8), 2.6 * s * (1.2 - ph2), Color(0.75, 0.92, 1.0, 0.9 * (1.0 - ph2)))
		"toilet":
			for i in 2:
				var c: Vector2 = in_room(r, [0.26, 0.73][i], 0.42, 1.0)
				ci.draw_circle(c, 4.0 * s, INK)
				ci.draw_circle(c, 2.8 * s, Color(0.95, 0.25, 0.2) if i < r.inside.size() else Color(0.35, 0.85, 0.4))
		"sickbay" when open and not r.inside.is_empty():      # the nurse's lamp is on while somebody is being seen
			var c2: Vector2 = in_room(r, 0.93, 0.05, 1.15)
			ci.draw_circle(c2, 4.0 * s, INK)
			ci.draw_circle(c2, 2.8 * s, Color(1.0, 0.35, 0.3) if fmod(at * 2.0, 1.0) < 0.6 else Color(0.5, 0.15, 0.15))
	if r.dirt > g.FILTHY and trimmings:      # filthy rooms attract an audience
		for i in 4:
			var fa: float = at * (3.0 + i) + i * 2.0
			ci.draw_circle(in_room(r, 0.5 + cos(fa) * 0.24, 0.5 + sin(fa * 1.3) * 0.24, 0.6 + sin(fa * 0.7) * 0.2), 1.6 * s, INK)
		for i in 2:
			var up: float = 0.3 + fmod(at * 0.35 + i * 0.5, 1.0) * 0.8
			var p: Vector2 = in_room(r, 0.3 + 0.4 * i, 0.7, up)
			ci.draw_polyline(PackedVector2Array([p, p + Vector2(3, -4) * s, p + Vector2(-3, -8) * s, p + Vector2(0, -12) * s]), Color(0.45, 0.65, 0.15, 1.1 - up), 2.0 * s, true)
	var bust: bool = r.wear >= 100.0
	if bust:      # out of order: a hazard sign, and something smouldering
		for i in 4:
			var sph: float = fmod(at * 0.4 + i * 0.25, 1.0)
			ci.draw_circle(in_room(r, 0.25 + 0.5 * (i % 2), 0.4, 0.4 + sph * 1.5) + Vector2(sin(at * 1.7 + i * 2.0) * 3.0, 0), (3.0 + sph * 6.0) * s, Color(0.25, 0.25, 0.28, 0.5 * (1.0 - sph)))
		board(ci, r, "OUT OF ORDER", Color(1.0, 0.82, 0.2), INK, INK, s)
	var event_shut: bool = float(g.closed_until.get(ty, 0.0)) > 0.0
	if ((g.STAFFED.has(ty) and r.worker == null) or event_shut) and sailing and not bust:      # nobody is running it
		if ty != "checkin" or g.phase == g.PH_BOARDING:
			board(ci, r, "CLOSED", Color(0.99, 0.97, 0.92), Color(0.8, 0.15, 0.15), Color(0.8, 0.15, 0.15), s)
	if r == g.selected:
		outline_flat(ci, g.room_px(r.rect).grow(2.0 + sin(t * 5.0)), Color.WHITE, 3.0)


func board(ci: CanvasItem, r, text: String, paper: Color, edge: Color, words: Color, s: float) -> void:
	# A sign swinging over the middle of a room.
	var fs: int = int(9.0 * s)
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 12.0
	ci.draw_set_transform(in_room(r, 0.5, 0.5, 1.0), sin(t * 2.0 + vid(r)) * 0.06)
	ci.draw_line(Vector2(-w * 0.35, -fs), Vector2(0, -fs - 9.0 * s), INK, 1.5)
	ci.draw_line(Vector2(w * 0.35, -fs), Vector2(0, -fs - 9.0 * s), INK, 1.5)
	RoomArt.box(ci, Rect2(-w * 0.5, -fs, w, fs * 1.75), paper, 4, edge, 2)
	ci.draw_string(font, Vector2(-w * 0.5, fs * 0.25), text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, words)
	ci.draw_set_transform(Vector2.ZERO)


func outline_flat(ci: CanvasItem, r: Rect2, col: Color, w: float) -> void:
	var q: PackedVector2Array = iso.quad(r, 0.05)
	q.append(q[0])
	ci.draw_polyline(q, INK, w + 2.5, true)
	ci.draw_polyline(q, col, w, true)


# ---------------------------------------------------------------- what is over people's heads
func mark(ci: CanvasItem, p: Vector2, m: Array, s: float) -> void:
	var n: int = m[2]
	match m[1]:
		"thought":
			var who = m[3]
			if who == g.sel_pax or iso.zoom > 50.0 or p.distance_to(get_viewport().get_mouse_position() - Vector2(0, 14)) < 18.0:
				say(ci, p, who.thought)
			else:
				bubble(ci, p, icon_for(who.thought), s)
		"late":
			if fmod(at * 2.0 + n, 2.0) < 1.3:
				bubble(ci, p, "clock", s * 0.85)
		"alert":
			if fmod(at * 2.0 + n, 1.0) < 0.6:
				bubble(ci, p, "alert", s * 0.9)
		"zed":
			zed(ci, p, n, s)
		"sing", "tune":
			for i in 3:
				var ph: float = fmod(at * 0.55 + i * 0.33 + n * 0.37, 1.0)
				note(ci, p + Vector2(-9.0 + i * 8.0 + sin(at * 2.5 + i * 2.0 + n) * 2.0, -ph * 17.0) * s, Color([Color(1.0, 0.85, 0.2), Color(1.0, 0.5, 0.75), Color(0.45, 0.9, 1.0)][i], clampf(1.6 - ph * 1.6, 0.0, 1.0)), s)
		"lurgy":
			for i in 3:
				var ph2: float = fmod(at * 0.6 + i * 0.33 + n * 0.37, 1.0)
				var q: Vector2 = p + Vector2(-6.0 + i * 6.0 + sin(at * 2.0 + i + n) * 1.5, -ph2 * 12.0) * s
				ci.draw_circle(q, (1.6 + ph2 * 1.9) * s, Color(0.12, 0.2, 0.05, 1.0 - ph2))
				ci.draw_circle(q, (0.9 + ph2 * 1.7) * s, Color(0.6, 0.95, 0.3, 1.0 - ph2))
		"queasy":
			var wave := PackedVector2Array()
			for i in 9:
				wave.append(p + Vector2(-9.0 + i * 2.25, sin(at * 5.0 + n + i * 1.1) * 2.2) * s)
			ci.draw_polyline(wave, INK, 4.0 * s, true)
			ci.draw_polyline(wave, Color(0.55, 0.9, 1.0), 2.0 * s, true)
		"shine":
			sparkle(ci, p, (3.0 + sin(at * 7.0)) * s)
		"spark":
			sparkle(ci, p, (4.0 + sin(at * 11.0)) * s, Color(1.0, 0.85, 0.3))


const ICONS := [["lift", "clock"], ["Queue", "clock"], ["Stuck", "clock"], ["Check-in", "clock"], ["toilets", "loo"], ["Toilets", "loo"], ["Disgusting", "dirt"], ["robbery", "money"], ["Buffet", "food"], ["food", "food"],
	["Bar", "drink"], ["fun", "fun"], ["Theatre", "fun"], ["Pool", "fun"], ["Casino", "fun"], ["lie down", "bed"], ["Cabin", "bed"], ["suite", "bed"], ["Suite", "bed"], ["shop", "bag"], ["Shop", "bag"], ["Duty Free", "bag"],
	["crush", "crowd"], ["xcursion", "palm"], ["ashore", "palm"], ["coach", "palm"], ["ground", "wave"], ["floor", "wave"], ["green", "wave"], ["lurgy", "sick"], ["Caught", "sick"], ["sick", "sick"], ["head", "note"], ["home!", "note"], ["singing", "note"], ["owdy", "note"],
	["human again", "smile"], ["about time", "smile"], ["Captain", "food"], ["Spa", "bed"]]
var icons := {}


func icon_for(text: String) -> String:
	if not icons.has(text):
		icons[text] = "alert"
		for pair in ICONS:
			if text.contains(pair[0]):
				icons[text] = pair[1]
				break
	return icons[text]


func bubble(ci: CanvasItem, tip: Vector2, icon: String, s: float) -> void:
	# White and rounded, with a tail and one bold picture in it.
	var r := Rect2(tip + Vector2(-11, -26) * s, Vector2(22, 19) * s)
	ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(-5.5, -9) * s, tip + Vector2(5.5, -9) * s, tip + Vector2(0, 1) * s]), INK)
	RoomArt.box(ci, r, Color.WHITE, int(6 * s), INK, maxi(1, int(1.6 * s)))
	ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(-3.2, -9.4) * s, tip + Vector2(3.2, -9.4) * s, tip + Vector2(0, -2.4) * s]), Color.WHITE)
	draw_icon(ci, r.get_center(), icon, s)


static func draw_icon(ci: CanvasItem, c: Vector2, icon: String, s: float) -> void:
	var red := Color("d8342c")
	match icon:
		"food":
			for x in [-5.6, -3.6, -1.6]:
				ci.draw_line(c + Vector2(x, -6) * s, c + Vector2(x, -1.5) * s, INK, 1.3 * s)
			ci.draw_line(c + Vector2(-5.6, -1.5) * s, c + Vector2(-1.6, -1.5) * s, INK, 1.6 * s)
			ci.draw_line(c + Vector2(-3.6, -1.5) * s, c + Vector2(-3.6, 6) * s, INK, 1.8 * s)
			ci.draw_line(c + Vector2(3.4, -6) * s, c + Vector2(3.4, 6) * s, INK, 1.8 * s)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(3.4, -6) * s, c + Vector2(6, -3) * s, c + Vector2(6, 1) * s, c + Vector2(3.4, 1) * s]), INK)
		"loo":
			ci.draw_string(ThemeDB.fallback_font, c + Vector2(-9.5, 4.4) * s, "WC", HORIZONTAL_ALIGNMENT_CENTER, 19 * s, int(11.5 * s), Color("1b7f94"))
			ci.draw_line(c + Vector2(-6.5, 6.8) * s, c + Vector2(6.5, 6.8) * s, Color("1b7f94"), 1.4 * s)
		"clock":
			ci.draw_circle(c, 6.4 * s, red)
			ci.draw_circle(c, 4.7 * s, Color.WHITE)
			ci.draw_line(c, c + Vector2(0, -3.7) * s, INK, 1.5 * s)
			ci.draw_line(c, c + Vector2(2.9, 1.2) * s, INK, 1.5 * s)
		"dirt":
			for q in [Vector2(-3.5, 2), Vector2(2.8, 2.6), Vector2(-0.4, -2.6)]:
				ci.draw_circle(c + q * s, 3.0 * s, Color("8a6a34"))
			for q in [Vector2(-5, -4.4), Vector2(5, -3.4)]:
				ci.draw_circle(c + q * s, 1.2 * s, INK)
		"money":
			ci.draw_circle(c, 6.4 * s, Color("d99a1f"))
			ci.draw_circle(c, 4.9 * s, Color("ffd23f"))
			ci.draw_string(ThemeDB.fallback_font, c + Vector2(-3.4, 4) * s, "$", HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * s), INK)
		"drink":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -5.6) * s, c + Vector2(6, -5.6) * s, c + Vector2(0, 1.2) * s]), Color("e84a8a"))
			ci.draw_line(c + Vector2(0, 1) * s, c + Vector2(0, 5.6) * s, INK, 1.6 * s)
			ci.draw_line(c + Vector2(-3.4, 5.8) * s, c + Vector2(3.4, 5.8) * s, INK, 1.6 * s)
		"fun":
			var star := PackedVector2Array()
			for i in 10:
				star.append(c + Vector2.from_angle(-PI / 2 + i * PI / 5) * (7.0 if i % 2 == 0 else 3.1) * s)
			ci.draw_colored_polygon(star, Color("f0a01f"))
		"bed":
			ci.draw_line(c + Vector2(-6.4, -5) * s, c + Vector2(-6.4, 5) * s, INK, 1.8 * s)
			ci.draw_rect(Rect2(c + Vector2(-6, 0) * s, Vector2(12.4, 3) * s), Color("4a56a8"))
			ci.draw_line(c + Vector2(6.4, 1) * s, c + Vector2(6.4, 5) * s, INK, 1.8 * s)
			ci.draw_circle(c + Vector2(-3.4, -1.8) * s, 2.1 * s, Color("4a56a8"))
		"bag":
			ci.draw_rect(Rect2(c + Vector2(-5, -1.6) * s, Vector2(10, 7.4) * s), Color("e84a8a"))
			ci.draw_arc(c + Vector2(0, -1.8) * s, 2.9 * s, PI, TAU, 8, INK, 1.5 * s)
		"crowd":
			for q in [Vector2(-4.4, 0), Vector2(4.4, 0), Vector2(0, 1.4)]:
				ci.draw_circle(c + (q + Vector2(0, -3)) * s, 2.3 * s, red)
				ci.draw_rect(Rect2(c + (q + Vector2(-2.3, -0.2)) * s, Vector2(4.6, 4) * s), red)
		"palm":
			ci.draw_line(c + Vector2(0.4, 6) * s, c + Vector2(-0.6, -2) * s, Color("8a5a34"), 2.0 * s)
			for a in [-2.8, -2.0, -1.1, -0.3]:
				ci.draw_line(c + Vector2(-0.6, -2) * s, c + (Vector2(-0.6, -2) + Vector2.from_angle(a) * 5.6) * s, Color("2f9a4a"), 2.3 * s)
		"wave":
			for y in [-3.0, 2.0]:
				var pts := PackedVector2Array()
				for i in 9:
					pts.append(c + Vector2(-7 + i * 1.75, y + sin(i * 1.3) * 1.7) * s)
				ci.draw_polyline(pts, Color("2a86c4"), 2.0 * s, true)
		"sick":
			ci.draw_circle(c, 6.4 * s, Color("8fc43a"))
			for x in [-2.4, 2.4]:
				ci.draw_circle(c + Vector2(x, -1.4) * s, 1.1 * s, INK)
			ci.draw_arc(c + Vector2(0, 4.6) * s, 2.8 * s, PI + 0.3, TAU - 0.3, 8, INK, 1.4 * s)
		"smile":
			ci.draw_circle(c, 6.4 * s, Color("5cb74f"))
			for x in [-2.4, 2.4]:
				ci.draw_circle(c + Vector2(x, -1.6) * s, 1.1 * s, INK)
			ci.draw_arc(c + Vector2(0, 0.4) * s, 3.4 * s, 0.3, PI - 0.3, 8, INK, 1.4 * s)
		"note":
			ci.draw_circle(c + Vector2(-2, 4) * s, 2.7 * s, Color("8a3fb0"))
			ci.draw_line(c + Vector2(0.2, 4) * s, c + Vector2(0.2, -5.4) * s, Color("8a3fb0"), 1.6 * s)
			ci.draw_line(c + Vector2(0.2, -5.2) * s, c + Vector2(4.6, -2.8) * s, Color("8a3fb0"), 2.0 * s)
		_:
			ci.draw_rect(Rect2(c + Vector2(-1.4, -6.4) * s, Vector2(2.8, 8) * s), red)
			ci.draw_circle(c + Vector2(0, 4.8) * s, 1.7 * s, red)


func say(ci: CanvasItem, tip: Vector2, text: String) -> void:
	# What they actually said: for whoever is picked out, or under the pointer, or everybody once you are close.
	if not widths.has(text):
		widths[text] = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var r := Rect2((tip + Vector2(-widths[text] / 2.0 - 7, -27)).round(), Vector2(widths[text] + 14, 20))
	ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(-6, -9), tip + Vector2(6, -9), tip + Vector2(0, 0)]), INK)
	RoomArt.box(ci, r, Color.WHITE, 6, INK, 2)
	ci.draw_string(font, r.position + Vector2(7, 14.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.08, 0.08))


# ================================================================ the tool in the hand
func show_ghost() -> void:
	ship.show_draft(g.draft)
	if g.draft.on() and (g.draft.stage != "shape" or g.draft.dragged()):
		return
	var on: bool = g.DEFS.has(g.tool) and g.is_deck(g.hover)
	if not on:
		ship.show_ghost("", Vector2i.ZERO, 0, false)
		return
	var bc: Vector2i = g.build_cell(g.hover)
	ship.show_ghost(g.tool, bc, g.door, g.can_place(g.tool, bc, g.door) and float(g.DEFS[g.tool]["cost"]) <= g.money)


func wash(ci: CanvasItem, r: Rect2, good: bool) -> void:
	ci.draw_colored_polygon(iso.quad(r, 0.04), Color(MINT, 0.6) if good else Color(CORAL, 0.6))
	outline_flat(ci, r, MINT if good else CORAL, 2.0)


func tag_over(ci: CanvasItem, gp: Rect2, tag: String, good: bool, up: float = 1.7) -> void:
	# What the thing in the hand has to say for itself, over the middle of its back wall.
	var tw: float = font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var top: Vector2 = iso.to_view(gp.position + Vector2(gp.size.x, 0) * 0.5, up)
	var tab := Rect2(top.x - (tw + 34.0) / 2.0, top.y - 26.0, tw + 34.0, 24.0)
	tab.position.x = clampf(tab.position.x, 4.0, 1276.0 - tab.size.x)
	if tab.position.y < 46.0:
		tab.position.y = iso.bounds(gp).end.y + 6.0
	RoomArt.box(ci, tab, MINT if good else Color("ffb3a3"), 6, Color("122134"), 2)
	if good:
		ShelfButton.tick(ci, tab.position + Vector2(14, 12), 5.0, Color("122134"))
	else:
		ShelfButton.cross(ci, tab.position + Vector2(14, 12), 4.0, Color("122134"))
	ci.draw_string(font, tab.position + Vector2(25, 17), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("122134"))


func draw_draft(ci: CanvasItem, d) -> void:
	# The room being designed: its outline, and what is wrong with it if anything is.
	if g.view_deck != d.deck():
		return
	var gp: Rect2 = g.room_px(d.rect)
	if d.stage == "shape":
		var no: String = d.shape_refusal()
		outline_flat(ci, gp, MINT if no == "" else CORAL, 3.0)
		tag_over(ci, gp, no if no != "" else "%d by %d: let go for a %s this size" % [d.rect.size.x, d.rect.size.y, g.DEFS[d.type]["name"]], no == "")
	elif d.stage == "door":
		var fits: bool = d.door_fits(d.door, d.gap)
		outline_flat(ci, gp, MINT if fits else CORAL, 2.0)
		wash(ci, g.tile_rect(g.entry_for(d.rect, d.door, d.gap)[0]), fits)
		tag_over(ci, gp, "Click for a door here" if fits else "Something is outside that wall", fits)
	else:
		outline_flat(ci, gp, MINT, 2.0)
		if d.hand != "" and not d.spot.is_empty():
			var f: Rect2 = d.Furniture.floor_of(d.spot)
			var px := Rect2(gp.position + f.position * g.TILE, f.size * g.TILE)
			outline_flat(ci, px, MINT if d.why == "" else CORAL, 2.0)
			if d.why != "":
				tag_over(ci, px, d.why, false, 1.1)


func ghosts(ci: CanvasItem) -> void:
	var tool: String = g.tool
	var hover: Vector2i = g.hover
	if g.draft.on() and (g.draft.stage != "shape" or g.draft.dragged()):
		draw_draft(ci, g.draft)
	elif (tool == "stairs" or tool == "lift") and g.is_deck(hover):
		wash(ci, g.tile_rect(hover), not (g.levels.flight(hover) if tool == "stairs" else g.levels.shaft(hover)).is_empty())
	elif tool == "bulldoze" and g.stairs.has(hover):
		wash(ci, g.tile_rect(hover), false)
	elif (tool == "wall" or tool == "carpet") and g.is_deck(hover):
		wash(ci, g.tile_rect(hover), g.walkable(hover) and not (tool == "wall" and g.reserved(hover)))
	elif g.DEFS.has(tool) and g.is_deck(hover):
		var bc: Vector2i = g.build_cell(hover)
		var gp: Rect2 = g.room_px(Rect2i(bc, g.DEFS[tool]["size"]))
		# Mint with a tick when it fits; coral with a cross when it does not, or costs too much.
		var short: float = float(g.DEFS[tool]["cost"]) - g.money
		var ok: bool = g.can_place(tool, bc, g.door)
		var good: bool = ok and short <= 0.0
		var tag: String = "Place %s" % g.DEFS[tool]["name"]
		if short > 0.0:
			tag = "$%s short" % ShelfButton.commas(ceili(short))
		elif not ok:
			tag = g.levels.refusal(tool, bc, g.door)
		outline_flat(ci, gp, MINT if good else CORAL, 3.0)
		tag_over(ci, gp, tag, good)
	elif tool == "bulldoze" and g.grid_room.has(hover):
		wash(ci, g.room_px(g.grid_room[hover].rect), false)


# ================================================================ flat portraits, for the crew office
func bake() -> void:
	# Draw every kind of person in every mood and pose once, into one texture.
	if DisplayServer.get_name() == "headless":
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(int(CELL.x) * 36, int(CELL.y) * KINDS.size())
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var sheet := Layer.new()
	sheet.fn = draw_sheet
	vp.add_child(sheet)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = vp.get_texture().get_image()
	atlas = ImageTexture.create_from_image(img)
	vp.queue_free()


func draw_sheet(ci: CanvasItem) -> void:
	for row in KINDS.size():
		var kind: String = KINDS[row]
		var is_crew: bool = kind == "steward" or kind == "cleaner" or kind == "engineer" or kind == "officer"
		for b in 6:
			for f in 6:
				var base := Vector2((b * 6 + f) * CELL.x, row * CELL.y) + CELL_O
				var pose: String = ["walk", "walk", "stand", "sit", "swim", "bed"][f]
				var mood: float = -1.0 if is_crew else b * 16.67 + 8.0
				person_vec(ci, base, Vector2.ZERO, kind, mood, b % 3 * 2 if is_crew else 0, pose, is_crew and b >= 3, PI * 0.5 + f * PI)
	ci.draw_set_transform(Vector2.ZERO)


func person_vec(ci: CanvasItem, base: Vector2, pos: Vector2, kind: String, mood: float, id: int, pose: String, tired: bool, wph: float) -> void:
	# kind: a passenger type id, or steward / cleaner / engineer. mood < 0 means crew (no mood face).
	ci.draw_set_transform(base + pos, 0.0, Vector2(PS, PS))
	pos = Vector2.ZERO
	var body: Color = BODY.get(kind, BODY["regular"])
	if tired:
		body = body.darkened(0.35)
	var bob := 0.0
	var bc: Vector2 = pos + Vector2(0, 2.5)
	if pose == "walk":
		var ph: float = wph
		bob = 0.0
		# two feet, taking turns
		ci.draw_multiline(PackedVector2Array([bc + Vector2(-2.5, 5.0 + sin(ph) * 1.6), bc + Vector2(-2.5, 7.0 + sin(ph) * 1.6), bc + Vector2(2.5, 5.0 - sin(ph) * 1.6), bc + Vector2(2.5, 7.0 - sin(ph) * 1.6)]), INK, 2.0)
	var hc: Vector2 = pos + Vector2(0, -3.0 + bob)
	if pose == "swim":
		hc = pos
		ci.draw_arc(hc + Vector2(0, 2), 6.5, 0.0, TAU, 12, Color(1, 1, 1, 0.6), 1.2)
	elif pose == "bed":
		hc = pos
	else:
		if kind == "family":
			# a small sticky one in tow
			var kc: Vector2 = pos + Vector2(7.5, 4.5 - bob)
			ci.draw_circle(kc, 3.8, INK)
			ci.draw_circle(kc, 3.0, body.lightened(0.25))
			ci.draw_circle(kc + Vector2(0, -3.5), 3.1, INK)
			ci.draw_circle(kc + Vector2(0, -3.5), 2.4, face(mood))
		ci.draw_circle(bc, 6.2, INK)
		ci.draw_circle(bc, 5.2, body)
		if kind == "steward":
			ci.draw_rect(Rect2(bc + Vector2(-1, 0), Vector2(2, 4)), Color(0.1, 0.2, 0.4))
		elif kind == "engineer":
			ci.draw_rect(Rect2(bc + Vector2(-4.2, 1.2), Vector2(8.4, 1.8)), Color(1.0, 0.85, 0.2))      # the hi-vis stripe
		elif kind == "officer":
			ci.draw_rect(Rect2(bc + Vector2(-4.4, 2.2), Vector2(8.8, 1.4)), Color(0.97, 0.97, 0.97))      # a white belt
			ci.draw_circle(bc + Vector2(0, 0.3), 0.9, BRASS)      # and brass buttons
			ci.draw_circle(bc + Vector2(0, 4.6), 0.9, BRASS)
		elif kind == "culture":
			ci.draw_rect(Rect2(bc + Vector2(-2.5, 1), Vector2(5, 3.5)), INK)      # the camera
			ci.draw_circle(bc + Vector2(0, 2.7), 1.0, Color(0.7, 0.85, 1.0))
		elif kind == "roller":
			ci.draw_rect(Rect2(bc + Vector2(-2, 1.5), Vector2(4, 1.6)), INK)      # bow tie
		elif kind == "swell":
			for px in [-3.0, -1.0, 1.0, 3.0]:      # the pearls
				ci.draw_circle(bc + Vector2(px, 1.6 - absf(px) * 0.35), 1.0, Color(0.99, 0.98, 0.94))
	ci.draw_circle(hc, 5.2, INK)
	var fc: Color = face(mood) if mood >= 0.0 else SKIN[id % SKIN.size()]
	if tired:
		fc = fc.lerp(Color(0.6, 0.7, 0.85), 0.4)
	ci.draw_circle(hc, 4.3, fc)
	# eyes and a mouth that says how the cruise is going
	var pts: PackedVector2Array
	if pose == "bed":
		pts = PackedVector2Array([hc + Vector2(-2.6, -0.4), hc + Vector2(-1.0, -0.4), hc + Vector2(1.0, -0.4), hc + Vector2(2.6, -0.4)])
	elif mood < 0.0 or (mood >= 38.0 and mood < 62.0):
		pts = PackedVector2Array([hc + Vector2(-1.8, -1.4), hc + Vector2(-1.8, -0.2), hc + Vector2(1.8, -1.4), hc + Vector2(1.8, -0.2), hc + Vector2(-1.8, 1.9), hc + Vector2(1.8, 1.9)])
	elif mood >= 62.0:
		pts = PackedVector2Array([hc + Vector2(-1.8, -1.4), hc + Vector2(-1.8, -0.2), hc + Vector2(1.8, -1.4), hc + Vector2(1.8, -0.2), hc + Vector2(-2.2, 1.2), hc + Vector2(0, 2.6), hc + Vector2(0, 2.6), hc + Vector2(2.2, 1.2)])
	else:
		pts = PackedVector2Array([hc + Vector2(-2.2, -1.8), hc + Vector2(-1.0, -0.6), hc + Vector2(2.2, -1.8), hc + Vector2(1.0, -0.6), hc + Vector2(-2.2, 2.6), hc + Vector2(0, 1.3), hc + Vector2(0, 1.3), hc + Vector2(2.2, 2.6)])
	ci.draw_multiline(pts, INK, 1.0)
	match kind:
		"pensioner":
			ci.draw_arc(hc, 4.4, PI * 1.05, PI * 1.95, 8, Color(0.8, 0.88, 1.0), 2.6)      # the blue rinse
			if pose == "walk" or pose == "stand":
				ci.draw_line(pos + Vector2(7, -1), pos + Vector2(8, 9), RoomArt.WOOD, 1.5)
		"party":
			ci.draw_colored_polygon(PackedVector2Array([hc + Vector2(-3.4, -3.0), hc + Vector2(3.4, -3.0), hc + Vector2(0.5, -11.0)]), Color(1.0, 0.85, 0.2))
			ci.draw_circle(hc + Vector2(0.5, -11.0), 1.5, Color(0.3, 0.8, 0.95))
		"roller":
			ci.draw_rect(Rect2(hc + Vector2(-3.6, -10.5), Vector2(7.2, 7.0)), INK)
			ci.draw_rect(Rect2(hc + Vector2(-5.4, -4.4), Vector2(10.8, 1.8)), INK)
			ci.draw_rect(Rect2(hc + Vector2(-3.6, -6.2), Vector2(7.2, 1.5)), BRASS)
		"swell":
			# a coronet, worn as if by accident, and a monocle
			ci.draw_colored_polygon(PackedVector2Array([hc + Vector2(-5.0, -2.6), hc + Vector2(-5.4, -8.6), hc + Vector2(-2.6, -6.2), hc + Vector2(0, -9.8), hc + Vector2(2.6, -6.2), hc + Vector2(5.4, -8.6), hc + Vector2(5.0, -2.6)]), INK)
			ci.draw_colored_polygon(PackedVector2Array([hc + Vector2(-4.0, -3.4), hc + Vector2(-4.3, -6.8), hc + Vector2(-2.4, -5.0), hc + Vector2(0, -8.2), hc + Vector2(2.4, -5.0), hc + Vector2(4.3, -6.8), hc + Vector2(4.0, -3.4)]), BRASS)
			ci.draw_circle(hc + Vector2(0, -4.8), 1.0, Color(0.85, 0.15, 0.25))
			if pose != "bed":
				ci.draw_arc(hc + Vector2(1.8, -0.8), 1.9, 0.0, TAU, 10, BRASS, 0.9)
				ci.draw_line(hc + Vector2(3.4, 0.4), hc + Vector2(4.4, 3.6), BRASS, 0.7)
		"culture":
			ci.draw_circle(hc + Vector2(-1.0, -3.9), 3.6, Color(0.55, 0.12, 0.2))      # beret
			ci.draw_circle(hc + Vector2(-1.0, -4.9), 3.2, Color(0.7, 0.16, 0.25))
		"pincher":
			ci.draw_arc(hc, 4.4, PI * 1.0, PI * 2.0, 8, Color(0.25, 0.35, 0.15), 2.6)      # flat cap
			ci.draw_rect(Rect2(hc + Vector2(2.0, -2.2), Vector2(5.0, 1.8)), Color(0.25, 0.35, 0.15))
		"family":
			ci.draw_arc(hc, 4.4, PI * 1.1, PI * 1.9, 8, Color(0.45, 0.25, 0.1), 2.4)
		"regular":
			ci.draw_arc(hc, 4.4, PI * 1.1, PI * 1.9, 8, Color(0.3, 0.22, 0.15), 2.4)
		"steward":
			ci.draw_arc(hc, 4.4, PI * 1.0, PI * 2.0, 8, Color(0.1, 0.2, 0.4), 2.8)
			ci.draw_circle(hc + Vector2(0, -4.6), 1.2, BRASS)
		"cleaner":
			ci.draw_arc(hc, 4.4, PI * 0.95, PI * 2.05, 8, Color(1.0, 0.85, 0.2), 2.8)
		"engineer":
			# an orange hard hat, with a brim
			ci.draw_colored_polygon(PackedVector2Array([hc + Vector2(-5.0, -1.8), hc + Vector2(-4.2, -5.0), hc + Vector2(-2.0, -7.0), hc + Vector2(2.0, -7.0), hc + Vector2(4.2, -5.0), hc + Vector2(5.0, -1.8)]), INK)
			ci.draw_colored_polygon(PackedVector2Array([hc + Vector2(-4.0, -2.4), hc + Vector2(-3.4, -4.6), hc + Vector2(-1.6, -6.1), hc + Vector2(1.6, -6.1), hc + Vector2(3.4, -4.6), hc + Vector2(4.0, -2.4)]), Color(1.0, 0.5, 0.1))
			ci.draw_rect(Rect2(hc + Vector2(-6.2, -2.8), Vector2(12.4, 1.8)), INK)
			ci.draw_rect(Rect2(hc + Vector2(-5.4, -2.5), Vector2(10.8, 1.1)), Color(1.0, 0.5, 0.1))
		"officer":
			# a white peaked cap with a navy peak and a brass badge
			ci.draw_colored_polygon(PackedVector2Array([hc + Vector2(-5.6, -2.0), hc + Vector2(-5.2, -6.2), hc + Vector2(-2.4, -7.6), hc + Vector2(2.4, -7.6), hc + Vector2(5.2, -6.2), hc + Vector2(5.6, -2.0)]), INK)
			ci.draw_colored_polygon(PackedVector2Array([hc + Vector2(-4.6, -2.8), hc + Vector2(-4.2, -5.6), hc + Vector2(-2.0, -6.7), hc + Vector2(2.0, -6.7), hc + Vector2(4.2, -5.6), hc + Vector2(4.6, -2.8)]), Color(0.97, 0.97, 0.97))
			ci.draw_rect(Rect2(hc + Vector2(-5.6, -3.2), Vector2(11.2, 2.0)), INK)
			ci.draw_rect(Rect2(hc + Vector2(-4.8, -2.9), Vector2(9.6, 1.3)), Color(0.13, 0.2, 0.45))
			ci.draw_circle(hc + Vector2(0, -4.7), 1.2, BRASS)


func face(mood: float) -> Color:
	# Green and grinning down to red and furious.
	if mood < 0.0:
		return SKIN[0]
	return g.mood_colour(mood).lightened(0.12)


func zed(ci: CanvasItem, p: Vector2, n: int, s: float) -> void:
	for i in 2:
		var ph: float = fmod(at * 0.5 + i * 0.5 + n * 0.13, 1.0)
		var q: Vector2 = p + Vector2(ph * 7.0, -ph * 13.0) * s
		var k: float = (3.0 + ph * 3.5) * s
		var pts := PackedVector2Array([q, q + Vector2(k, 0), q + Vector2(0, k), q + Vector2(k, k)])
		ci.draw_polyline(pts, Color(1, 1, 1, 1.0 - ph), 3.6 * s, true)
		ci.draw_polyline(pts, Color(0.2, 0.25, 0.6, 1.0 - ph), 1.7 * s, true)


func note(ci: CanvasItem, p: Vector2, col: Color, s: float) -> void:
	for k in 2:
		var c: Color = Color(INK, col.a) if k == 0 else col
		var w: float = 1.6 if k == 0 else 0.0
		ci.draw_circle(p, (2.3 + w * 0.6) * s, c)
		ci.draw_line(p + Vector2(1.9, 0) * s, p + Vector2(1.9, -7.4) * s, c, (1.3 + w) * s)
		ci.draw_line(p + Vector2(1.9, -7.2) * s, p + Vector2(5.4, -5.4) * s, c, (1.4 + w) * s)


func sparkle(ci: CanvasItem, p: Vector2, s: float, col: Color = Color(1, 1, 1, 0.9)) -> void:
	ci.draw_multiline(PackedVector2Array([p + Vector2(-s, 0), p + Vector2(s, 0), p + Vector2(0, -s), p + Vector2(0, s)]), col, 1.6)


func gull(ci: CanvasItem, p: Vector2, flap: float) -> void:
	ci.draw_polyline(PackedVector2Array([p + Vector2(-9, -2 + flap), p + Vector2(-4, -4), p, p + Vector2(4, -4), p + Vector2(9, -2 + flap)]), Color(0.05, 0.1, 0.15, 0.25), 4.0)
	ci.draw_polyline(PackedVector2Array([p + Vector2(-9, -6 + flap), p + Vector2(-4, -8), p + Vector2(0, -4), p + Vector2(4, -8), p + Vector2(9, -6 + flap)]), Color.WHITE, 2.0)


# ================================================================ money floating up
func watch_income(delta: float) -> void:
	for f in floaters:
		f[2] = float(f[2]) + delta
	while not floaters.is_empty() and float(floaters[0][2]) > 1.4:
		floaters.pop_front()
	if g.phase == g.PH_PORT or g.phase == g.PH_REPORT:
		last_income.clear()
		return
	for r in g.rooms:
		var was: float = float(last_income.get(r, r.income))
		if r.income > was + 0.5:
			emit_signal("coin", r.income - was)
			if g.seen(r.rect.position) and floaters.size() < 24:
				var px: Rect2 = g.room_px(r.rect)
				floaters.append([px.get_center(), "+$%d" % int(round(r.income - was)), 0.0, Color(0.55, 1.0, 0.6)])
		last_income[r] = r.income
