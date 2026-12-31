extends Node2D
# Cruise Shipulator - everything drawn in the world: sea, hull, decks, rooms, people.
# The game (game.gd) owns the rules; this only looks at its state and paints it.
# Three layers: the sea (this node), the deck and rooms (redrawn only when the layout
# changes) and the live layer (people and anything that moves, redrawn every frame).
# Nothing here touches the game's random numbers: effects use their own generator.

const RoomArt = preload("res://scripts/room_art.gd")
const WeatherArt = preload("res://scripts/weather_art.gd")
const HullArt = preload("res://scripts/hull_art.gd")

signal coin(amount: float)      # a room just took some money (for the till sound)

const INK := Color(0.07, 0.1, 0.16)
const PS := 1.2                 # people are drawn a little larger than life
const CREAM := Color(0.96, 0.93, 0.82)
const BRASS := Color(0.89, 0.69, 0.29)
const HULL := Color(0.08, 0.19, 0.29)
const HULL_WHITE := Color(0.95, 0.95, 0.93)
const SEA_DEEP := Color(0.09, 0.4, 0.6)
const SEA_PORT := Color(0.13, 0.58, 0.68)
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
var deck_layer: Layer
var live_layer: Layer
var sky_layer: Layer           # rain and lightning, over everything on deck (scripts/weather_art.gd)
var sky_was := 0
var t := 0.0                   # seconds since the window opened: the sea never stops
var at := 0.0                  # animation clock: stands still while the game is paused
var rng := RandomNumberGenerator.new()
var static_key := ""
var waves: Array = []
var floaters: Array = []       # [pos, text, age, colour]
var last_income := {}          # room -> income when last looked at
var TILE := 30
var atlas: ImageTexture = null
var sea_t := 1.0
var live_t := 1.0
var still: SubViewport = null      # simple detail only: the deck and rooms as one picture, repainted when the layout or the window changes
var still_layer: Layer
var still_sprite: Sprite2D
var still_key := ""
var widths := {}
const KINDS := ["regular", "pensioner", "family", "party", "roller", "culture", "pincher", "steward", "cleaner", "engineer", "officer", "swell"]      # new kinds go on the end: the rows above are looked up by number
const CELL := Vector2(36, 40)
const ShelfButton = preload("res://scripts/shelf_button.gd")
const MINT := Color("80d0bf")
const CORAL := Color("d86954")
const CELL_O := Vector2(15, 24)      # where a person's position sits inside a cell
var font: Font
var deck_pill := Rect2()       # where "Tab swaps" was last drawn


func setup(game) -> void:
	g = game
	TILE = g.TILE
	font = ThemeDB.fallback_font
	rng.seed = 20261227
	for i in 54:
		waves.append([rng.randf_range(0.0, 1340.0), rng.randf_range(40.0, 650.0), rng.randf_range(0.0, TAU), rng.randf_range(8.0, 16.0)])
	deck_layer = Layer.new()
	deck_layer.fn = draw_static
	add_child(deck_layer)
	live_layer = Layer.new()
	live_layer.fn = draw_live
	add_child(live_layer)
	sky_layer = Layer.new()
	sky_layer.fn = func(ci: CanvasItem): WeatherArt.sky(ci, t, sea_state(), g.detail.low())
	add_child(sky_layer)
	bake()


func _process(delta: float) -> void:
	if g == null:
		return
	t += delta
	if g.speed > 0 and not g.modal_open():
		at += delta * [0.0, 1.0, 1.5, 0.0, 2.2][clampi(g.speed, 0, 4)]
	var in_port: bool = at_quay()
	var key := "%d|%d|%d|%s|%d|%s|%d|%s" % [g.refit.level("gangway"), g.layout_rev, g.view_deck, g.upper_deck, g.hull_w, in_port, g.rooms.size(), g.hull]
	if key != static_key:
		static_key = key
		deck_layer.queue_redraw()
	watch_income(delta)
	sea_t += delta
	var low: bool = g.detail.low()
	if sea_t >= (1.0 / 15.0 if low else 1.0 / 30.0):      # the waves drift slowly: thirty redraws a second is plenty
		sea_t = 0.0
		queue_redraw()
	still_deck(low)
	if low:      # everybody aboard, thirty times a second and no more
		live_t += delta
		if live_t < 1.0 / 30.0:
			return
		live_t = fmod(live_t, 1.0 / 30.0)
	live_layer.queue_redraw()
	if sea_state() > 0 or sky_was > 0:      # a calm sky is an empty one, and is left alone
		sky_was = sea_state()
		sky_layer.queue_redraw()


func still_deck(low: bool) -> void:
	# The deck and the rooms are some ten thousand little shapes, the same from one frame to the next, and sending them all
	# to the graphics card again is the dearest thing in the picture. A slow computer gets a photograph of them instead,
	# taken at the window's own size so that it looks no different.
	if not low:
		if still != null:
			still.queue_free()
			still_sprite.queue_free()
			still = null
			still_key = ""
			deck_layer.visible = true
		return
	if DisplayServer.get_name() == "headless":
		return
	var zoom: float = clampf(get_viewport().get_screen_transform().get_scale().x, 0.5, 3.0)
	var want := "%s@%.3f" % [static_key, zoom]
	if want == still_key:
		return
	if still == null:
		still = SubViewport.new()
		still.transparent_bg = true
		still.disable_3d = true
		still_layer = Layer.new()
		still_layer.fn = draw_static
		still.add_child(still_layer)
		add_child(still)
		still_sprite = Sprite2D.new()
		still_sprite.centered = false
		still_sprite.texture = still.get_texture()
		var paint := CanvasItemMaterial.new()      # a see-through picture comes back with its colours already dimmed by its edges
		paint.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
		still_sprite.material = paint
		add_child(still_sprite)
		move_child(still_sprite, deck_layer.get_index())
	still_key = want
	still.size = Vector2i((Vector2(1280, 764) * zoom).ceil())
	still_layer.scale = Vector2(zoom, zoom)
	still_sprite.scale = Vector2(1.0 / zoom, 1.0 / zoom)
	still_layer.queue_redraw()
	still.render_target_update_mode = SubViewport.UPDATE_ONCE
	deck_layer.visible = false


func sea_state() -> int:
	# 0 calm, 1 choppy, 2 a storm: only ever rough out at sea.
	return g.weather.today if g.phase == g.PH_SEA else 0


func at_quay() -> bool:
	return g.phase == g.PH_PORT or g.phase == g.PH_BOARDING or g.phase == g.PH_DISEMBARK or g.phase == g.PH_REPORT or not g.port_today.is_empty()


func off() -> Vector2:
	return Vector2(0, -g.view_deck * g.DECK_OFF * TILE)


func h2(x: int, y: int) -> int:
	# A cheap fixed scramble, so decoration varies from tile to tile but never flickers.
	return absi((x * 73856093) ^ (y * 19349663)) % 1000


func vid(o) -> int:
	return posmod(int(o.get_instance_id() % 9973), 9973)


# ================================================================ sea
func _draw() -> void:
	var port: bool = at_quay()
	draw_rect(Rect2(0, 0, 1280, 764), SEA_PORT if port else WeatherArt.sea_colour(SEA_DEEP, sea_state()))
	WeatherArt.sea(self, t, sea_state(), g.detail.low())
	var crest := Color(1, 1, 1, 0.3)
	for w in waves:
		var x: float = float(w[0])
		var y: float = float(w[1])
		if port:
			x += sin(t * 0.6 + float(w[2])) * 4.0
		else:
			x = fposmod(x - t * 34.0, 1340.0) - 30.0      # under way: the sea slides aft
		y += sin(t * 1.3 + float(w[2])) * 2.0
		var wl: float = float(w[3])
		draw_polyline(PackedVector2Array([Vector2(x, y), Vector2(x + wl * 0.33, y - 2.5), Vector2(x + wl * 0.66, y), Vector2(x + wl, y - 2.5)]), crest, 1.5)


# ================================================================ deck and rooms (static)
func draw_static(ci: CanvasItem) -> void:
	ci.draw_set_transform(off())
	var vd: int = g.view_deck
	var tiles: Array = []
	for ly in g.GH:
		for x in g.GW:
			var c := Vector2i(x, ly + vd * g.DECK_OFF)
			if g.is_deck(c):
				tiles.append(c)
	var paint: Dictionary = HullArt.PAINT.get(g.hull, {})      # the first ship has the colours above
	for c in tiles:
		ci.draw_rect(g.tile_rect(c).grow(9), paint.get("hull", HULL))
	for c in tiles:
		ci.draw_rect(g.tile_rect(c).grow(6), paint.get("side", HULL_WHITE))
	for c in tiles:
		ci.draw_rect(g.tile_rect(c).grow(2), paint.get("trim", BRASS.darkened(0.25)))
	var wood_a: Color = paint.get("wood_a", Color(0.83, 0.66, 0.44))
	var wood_b: Color = paint.get("wood_b", Color(0.77, 0.6, 0.39))
	var seam := Color(0.52, 0.38, 0.22, 0.55)
	if vd == 1:
		wood_a = Color(0.72, 0.84, 0.86)
		wood_b = Color(0.66, 0.79, 0.82)
		seam = Color(0.35, 0.52, 0.58, 0.5)
	for c in tiles:
		var r: Rect2 = g.tile_rect(c)
		var h: int = h2(c.x, c.y)
		ci.draw_rect(r, wood_a.lerp(wood_b, float(h % 5) / 4.0))
		# seams are thin rectangles, not lines: rectangles all go to the graphics card in one batch
		ci.draw_rect(Rect2(r.position + Vector2(0, 9), Vector2(TILE, 1)), seam)
		ci.draw_rect(Rect2(r.position + Vector2(0, 19), Vector2(TILE, 1)), seam)
		ci.draw_rect(Rect2(r.position + Vector2(0, 29), Vector2(TILE, 1)), seam)
		ci.draw_rect(Rect2(r.position + Vector2(float(h % 26) + 2.0, float(h % 3) * 10.0), Vector2(1, 10)), seam)
	# The red carpet, with a gold edge wherever it stops.
	for c in g.carpets:
		if not g.seen(c):
			continue
		var cr: Rect2 = g.tile_rect(c)
		ci.draw_rect(cr, Color(0.72, 0.16, 0.2))
		ci.draw_rect(cr.grow(-6), Color(0.78, 0.22, 0.25))
		for d in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
			if not g.carpets.has(c + d):
				var e: Rect2
				if d.y == -1:
					e = Rect2(cr.position + Vector2(0, 2), Vector2(TILE, 2))
				elif d.y == 1:
					e = Rect2(cr.position + Vector2(0, TILE - 4), Vector2(TILE, 2))
				elif d.x == -1:
					e = Rect2(cr.position + Vector2(2, 0), Vector2(2, TILE))
				else:
					e = Rect2(cr.position + Vector2(TILE - 4, 0), Vector2(2, TILE))
				ci.draw_rect(e, BRASS)
	for c in g.walls:
		if not g.seen(c):
			continue
		var wr: Rect2 = g.tile_rect(c)
		ci.draw_rect(wr, Color(0.17, 0.22, 0.3))
		ci.draw_rect(Rect2(wr.position, Vector2(TILE, 7)), Color(0.36, 0.42, 0.52))
		ci.draw_rect(Rect2(wr.position + Vector2(0, 7), Vector2(TILE, 2)), Color(0.1, 0.14, 0.2))
		ci.draw_circle(wr.position + Vector2(6, 19), 1.5, Color(0.36, 0.42, 0.52))
		ci.draw_circle(wr.position + Vector2(24, 19), 1.5, Color(0.36, 0.42, 0.52))
	for c in g.stairs:
		if not g.seen(c):
			continue
		var sr: Rect2 = g.tile_rect(c)
		if g.is_lift(c):
			RoomArt.box(ci, sr.grow(1), Color(0.3, 0.34, 0.42), 3, INK, 1)
			continue
		RoomArt.box(ci, sr.grow(1), Color(0.2, 0.22, 0.27), 3, INK, 1)
		for i in 5:
			var k: int = i if vd == 0 else 4 - i
			ci.draw_rect(Rect2(sr.position + Vector2(3, 3 + i * 5), Vector2(TILE - 6, 4)), Color(0.93, 0.86, 0.62).darkened(0.11 * k))
		# an arrow: up from the main deck, down from the upper
		var mid: Vector2 = sr.position + Vector2(TILE / 2.0, TILE / 2.0)
		var dir: float = -1.0 if vd == 0 else 1.0
		ci.draw_colored_polygon(PackedVector2Array([mid + Vector2(-6, 3 * dir), mid + Vector2(6, 3 * dir), mid + Vector2(0, -7 * dir)]), Color(0.1, 0.35, 0.55))
	if vd == 0:
		g.gangs.draw(ci, g, self)      # one, or as many as Dry Dock has fitted
	for r in g.rooms:
		if not g.seen(r.rect.position):
			continue
		var d: Dictionary = g.DEFS[r.type]
		var px: Rect2 = g.room_px(r.rect)
		door_mat(ci, r.rect, r.door, RoomArt.wall_colour(d["color"]))
		RoomArt.room(ci, r.type, px.position, px.size, d["color"], r.door)
		var nm: String = str(d["name"])
		var tw: float = font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		RoomArt.box(ci, Rect2(px.position + Vector2(4, 2), Vector2(minf(tw + 8, px.size.x - 8), 12)), Color(0.07, 0.1, 0.16, 0.82), 6)
		ci.draw_string(font, px.position + Vector2(8, 11), nm, HORIZONTAL_ALIGNMENT_LEFT, px.size.x - 14, 9, CREAM)
	ci.draw_set_transform(Vector2.ZERO)


func label(ci: CanvasItem, at_px: Vector2, text: String, size: int) -> void:
	ci.draw_string_outline(font, at_px, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, INK)
	ci.draw_string(font, at_px, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, CREAM)


func door_mat(ci: CanvasItem, rect: Rect2i, d: int, col: Color) -> void:
	# The arrow outside each door: queues grow away from it.
	var e: Array = g.entry_for(rect, d)
	var mid: Vector2 = g.centre(e[0])
	var dir := Vector2(e[1])
	var side := Vector2(-dir.y, dir.x)
	var base: Vector2 = mid - dir * 15.0
	ci.draw_colored_polygon(PackedVector2Array([base + side * 9.0, base - side * 9.0, base + dir * 11.0]), col)
	ci.draw_colored_polygon(PackedVector2Array([base + side * 5.0, base - side * 5.0, base + dir * 6.0]), col.lightened(0.45))


# ================================================================ people and movement (live)
func draw_live(ci: CanvasItem) -> void:
	ci.draw_set_transform(off())
	g.settle_insiders()
	if g.show_heat and not g.heat.is_empty():
		var mx := 1.0
		for c in g.heat:
			mx = maxf(mx, g.heat[c])
		for c in g.heat:
			if g.seen(c):
				ci.draw_rect(g.tile_rect(c), Color(1, 0, 0, 0.75 * sqrt(float(g.heat[c]) / mx)))
	var sailing: bool = g.phase != g.PH_PORT and g.phase != g.PH_REPORT
	for r in g.rooms:
		if not g.seen(r.rect.position):
			continue
		var px: Rect2 = g.room_px(r.rect)
		room_live(ci, r, px, sailing)
	for c in g.stairs:
		if g.seen(c) and g.is_lift(c):
			lift_live(ci, c)
	# Crew: stewards in white with a cap, cleaners in blue with a mop, engineers in a
	# grey boiler suit and an orange hard hat, with a spanner when there is work, and the
	# Master-at-Arms in navy with a white cap and a firm hand for whoever is singing.
	var mess_n := {}
	for c in g.crew:
		if c.riding:
			continue
		var cp: Vector2 = c.pos
		var pose := "walk" if c.state == g.ST_WALK else "stand"
		var mop := false
		var spanner := false
		if c.state == g.ST_INSIDE and c.room != null:
			var rp: Rect2 = g.room_px(c.room.rect)
			if c.goal == "work":
				cp = rp.position + RoomArt.POST.get(c.room.type, Vector2(rp.size.x - 10, 20))
				pose = "sit"
			elif c.goal == "clean":
				cp = rp.position + Vector2(rp.size.x * 0.5 + sin(at * 2.2 + vid(c)) * (rp.size.x * 0.5 - 12.0), rp.size.y - 11.0)
				mop = true
			elif c.goal == "mend":
				cp = rp.position + Vector2(rp.size.x * 0.5 + 18.0, rp.size.y - 11.0)
				spanner = true
			else:
				var k: int = mess_n.get(c.room, 0)
				mess_n[c.room] = k + 1
				cp = rp.position + RoomArt.seat(c.room.type, k, rp.size)
				pose = "sit"
		if not g.seen(g.tile_of(cp)):
			continue
		if c.goal == "escort" and c.charge != null and c.state == g.ST_WALK:
			# by the elbow
			ci.draw_line(cp + Vector2(4, 1), c.charge.pos + Vector2(-3, 1), INK, 4.0)
			ci.draw_line(cp + Vector2(4, 1), c.charge.pos + Vector2(-3, 1), BODY["officer"].lightened(0.15), 2.0)
		person(ci, cp, c.role, -1.0, vid(c), pose, c.energy < g.TIRED)
		if c.goal == "collar" and c.state == g.ST_WALK and fmod(at * 2.0 + vid(c), 1.0) < 0.6:
			# on the way to have a word
			ci.draw_rect(Rect2(cp + Vector2(-1, -21), Vector2(2, 5)), Color(0.2, 0.45, 0.95))
			ci.draw_rect(Rect2(cp + Vector2(-1, -15), Vector2(2, 2)), Color(0.2, 0.45, 0.95))
		if c == g.sel_crew:
			ci.draw_arc(cp, 11.0 + sin(t * 6.0) * 1.5, 0.0, TAU, 24, Color.WHITE, 2.0)
		if mop:
			var sw: float = sin(at * 9.0 + vid(c)) * 5.0
			ci.draw_line(cp + Vector2(5, -2), cp + Vector2(9 + sw, 8), RoomArt.WOOD, 1.5)
			ci.draw_rect(Rect2(cp + Vector2(5 + sw, 7), Vector2(8, 3)), Color(0.92, 0.92, 0.88))
			sparkle(ci, cp + Vector2(-9 + sw, 4), 2.5 + sin(at * 7.0) * 1.0)
		if spanner:
			# A spanner going at it, and the odd spark for show.
			var turn: float = sin(at * 8.0 + vid(c)) * 0.7
			var tip: Vector2 = cp + Vector2(-7, 0) + Vector2(-6, 0).rotated(turn)
			ci.draw_line(cp + Vector2(-6, 1), tip, INK, 3.0)
			ci.draw_line(cp + Vector2(-6, 1), tip, Color(0.8, 0.84, 0.88), 1.5)
			ci.draw_circle(tip, 2.4, INK)
			ci.draw_circle(tip, 1.4, Color(0.8, 0.84, 0.88))
			if fmod(at * 3.0 + vid(c), 1.0) < 0.45:
				sparkle(ci, tip + Vector2(-3, -3), 2.0 + sin(at * 11.0) * 1.0, Color(1.0, 0.85, 0.3))
		if c.goal == "skulk" and c.state == g.ST_QUEUE:
			zed(ci, cp + Vector2(4, -10))
	var elsewhere := 0
	for p in g.pax:
		if p.state == g.ST_GONE or p.state == g.ST_ASHORE:
			continue
		if not g.seen(g.tile_of(p.pos)):
			elsewhere += 1
			continue
		if p.state == g.ST_INSIDE or p.riding or (p.escort != null and p.escort.riding and g.in_hand(p)):
			continue
		var pose2 := "walk" if p.state == g.ST_WALK and p.climb <= 0.0 and p.lift_t <= 0.0 else "stand"
		if p.rowdy:
			var held: bool = g.in_hand(p)
			if held and p.escort.state == g.ST_WALK:
				pose2 = "walk"
			# three sheets to the wind: they sway, unless somebody has them by the elbow
			var sway := Vector2.ZERO if held else Vector2(roundf(sin(at * 4.0 + vid(p)) * 2.5), 0)
			person(ci, p.pos + sway, p.type, p.happy, vid(p), pose2, false)
			singing(ci, p.pos + sway, vid(p), held)
			if p == g.sel_pax:
				ci.draw_arc(p.pos, 11.0 + sin(t * 6.0) * 1.5, 0.0, TAU, 24, Color.WHITE, 2.0)
			continue
		person(ci, p.pos, p.type, p.happy, vid(p), pose2, false)
		if p.ill:
			lurgy(ci, p.pos, pose2, vid(p))
		elif p.queasy:
			WeatherArt.queasy(ci, p.pos, vid(p), at, PS)
		if not p.checked_in:
			RoomArt.box(ci, Rect2(p.pos + Vector2(5, 1), Vector2(6, 7)), Color(0.6, 0.33, 0.16), 1, INK, 1)
			ci.draw_rect(Rect2(p.pos + Vector2(7, -1), Vector2(2, 2)), INK)
		if p.state == g.ST_QUEUE and p.wait > 12.0 and fmod(at * 2.0 + vid(p), 2.0) < 1.2:
			ci.draw_rect(Rect2(p.pos + Vector2(-1, -17), Vector2(2, 5)), Color(0.9, 0.2, 0.15))
			ci.draw_rect(Rect2(p.pos + Vector2(-1, -11), Vector2(2, 2)), Color(0.9, 0.2, 0.15))
		if p == g.sel_pax:
			ci.draw_arc(p.pos, 11.0 + sin(t * 6.0) * 1.5, 0.0, TAU, 24, Color.WHITE, 2.0)
	for p in g.pax:
		if p.state != g.ST_GONE and p.state != g.ST_INSIDE and p.state != g.ST_ASHORE and p.thought_t > 0.0 and not p.riding and g.seen(g.tile_of(p.pos)):
			bubble(ci, p.pos + Vector2(0, -12), p.thought)
	for f in floaters:
		var fa: float = clampf(1.0 - float(f[2]) / 1.4, 0.0, 1.0)
		var fp: Vector2 = f[0] + Vector2(0, -float(f[2]) * 22.0)
		ci.draw_string_outline(font, fp, f[1], HORIZONTAL_ALIGNMENT_CENTER, 60, 12, 4, Color(0.05, 0.08, 0.12, fa))
		ci.draw_string(font, fp, f[1], HORIZONTAL_ALIGNMENT_CENTER, 60, 12, Color(f[3], fa))
	ghosts(ci)
	ci.draw_set_transform(Vector2.ZERO)
	if at_quay() and g.phase != g.PH_REPORT:
		for i in 3:
			var gx: float = fposmod(t * (26.0 + i * 9.0) + i * 470.0, 1420.0) - 70.0
			var gy: float = 120.0 + i * 170.0 + sin(t * 0.7 + i * 2.1) * 40.0
			gull(ci, Vector2(gx, gy), sin(t * 7.0 + i) * 3.0)
	if g.upper_deck:
		var other_name: String = "upper" if g.view_deck == 0 else "main"
		var txt: String = "%s DECK  ·  %d on the %s deck  ·  Tab swaps" % ["MAIN" if g.view_deck == 0 else "UPPER", elsewhere, other_name]
		var w: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		deck_pill = Rect2(1268 - w - 16, 678, w + 16, 18)
		if g.menu.open == "cruise":      # that shelf reaches under it: sit on top of the shelf instead
			deck_pill.position.y = g.menu.shelves["cruise"].position.y - 24.0
		RoomArt.box(ci, deck_pill, Color(0.05, 0.13, 0.21, 0.85), 9, BRASS, 1)
		ci.draw_string(font, deck_pill.position + Vector2(8, 13), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, CREAM)


func room_live(ci: CanvasItem, r, px: Rect2, sailing: bool) -> void:
	var o: Vector2 = px.position
	var ty: String = r.type
	var open: bool = sailing and g.room_open(r)
	var trimmings: bool = not g.detail.low()      # steam, ripples and flies: nice to have
	match ty:
		"theatre":
			if open and g.phase == g.PH_SEA and g.show_begun():
				# spotlights, a turn giving it everything, and the odd crotchet
				ci.draw_colored_polygon(PackedVector2Array([o + Vector2(30, 14), o + Vector2(64, 46), o + Vector2(86, 46)]), Color(1, 0.95, 0.6, 0.22))
				ci.draw_colored_polygon(PackedVector2Array([o + Vector2(120, 14), o + Vector2(64, 46), o + Vector2(86, 46)]), Color(1, 0.8, 0.9, 0.22))
				var hop: float = absf(sin(at * 5.0)) * 4.0
				person(ci, o + Vector2(75 + sin(at * 1.3) * 16.0, 36 - hop), "party", 95.0, 7, "stand", false)
				for i in 3:
					var ph: float = fmod(at * 0.6 + i * 0.33, 1.0)
					note(ci, o + Vector2(52 + i * 24 + sin(at * 2.0 + i) * 4.0, 30 - ph * 18.0), Color(1, 1, 1, 1.0 - ph))
		"pool" when trimmings:
			for i in 3:
				var ph2: float = fmod(at * 0.35 + i * 0.33, 1.0)
				ci.draw_arc(o + Vector2(34 + i * 26, 70 - i * 14), 3.0 + ph2 * 9.0, 0.0, TAU, 14, Color(1, 1, 1, 0.5 * (1.0 - ph2)), 1.0)
			WeatherArt.slosh(ci, o, px.size, t, sea_state())
		"casino":
			if open:
				var a: float = at * 5.0
				ci.draw_circle(o + Vector2(22, 31) + Vector2(cos(a), sin(a)) * 5.5, 1.5, Color.WHITE)
				for k in 3:
					var on: bool = int(at * 3.0 + k) % 3 == 0
					ci.draw_circle(o + Vector2(65.5 + k * 13, 69), 1.8, Color(1, 0.9, 0.3) if on else Color(0.4, 0.1, 0.1))
		"buffet" when trimmings:
			if open:
				for i in 3:
					var ph3: float = fmod(at * 0.5 + i * 0.37, 1.0)
					ci.draw_arc(o + Vector2(24 + i * 30, 20 - ph3 * 7.0), 2.5, PI * 0.2, PI * 1.2, 6, Color(1, 1, 1, 0.55 * (1.0 - ph3)), 1.0)
		"toilet":
			for i in 2:
				var busy: bool = i < r.inside.size()
				var dp: Vector2 = o + Vector2(6 + i * 26, 46)
				if busy:
					ci.draw_rect(Rect2(dp, Vector2(22, 3)), INK)
					ci.draw_circle(dp + Vector2(11, 1.5), 2.5, Color(0.9, 0.2, 0.15))
				else:
					ci.draw_line(dp, dp + Vector2(9, 9), INK, 2.0)
					ci.draw_circle(dp + Vector2(20, 1.5), 2.0, Color(0.3, 0.8, 0.35))
	var pose: String = RoomArt.POSE.get(ty, "stand")
	if pose != "hide":
		for i in r.inside.size():
			var p = r.inside[i]
			var sp: Vector2 = o + RoomArt.seat(ty, i, px.size)
			person(ci, sp, p.type, p.happy, vid(p), pose, false)
			if p.ill:
				lurgy(ci, sp, pose, vid(p))
			if pose == "bed" and ty != "sickbay":
				zed(ci, sp + Vector2(4, -8))
	if ty == "sickbay" and open and not r.inside.is_empty():
		# the nurse's lamp is on while somebody is being seen
		ci.draw_circle(o + Vector2(71, 13.5), 2.6, INK)
		ci.draw_circle(o + Vector2(71, 13.5), 1.8, Color(1.0, 0.35, 0.3) if fmod(at * 2.0, 1.0) < 0.6 else Color(0.5, 0.15, 0.15))
	# Grime builds up; filthy rooms attract an audience.
	if r.dirt > 5.0:
		var n: int = mini(7, int(r.dirt / 12.0) + 1)
		for i in n:
			var hh: int = h2(vid(r) + i * 7, i * 13 + 3)
			var dpos: Vector2 = o + Vector2(8 + hh % int(px.size.x - 16), 18 + (hh / 7) % int(px.size.y - 26))
			ci.draw_rect(Rect2(dpos, Vector2(3 + hh % 4, 3 + hh % 3)), Color(0.36, 0.26, 0.12, 0.6))
		if r.dirt > g.FILTHY and trimmings:
			for i in 3:
				var fa: float = at * (3.0 + i) + i * 2.0
				ci.draw_circle(o + px.size / 2.0 + Vector2(cos(fa) * (10 + i * 5), sin(fa * 1.3) * (7 + i * 3)), 1.2, INK)
			for i in 2:
				var sx: float = o.x + px.size.x * (0.3 + 0.4 * i)
				var sy: float = o.y + px.size.y - 14 - fmod(at * 6.0 + i * 5.0, 12.0)
				ci.draw_polyline(PackedVector2Array([Vector2(sx, sy), Vector2(sx + 2, sy - 3), Vector2(sx - 2, sy - 6), Vector2(sx, sy - 9)]), Color(0.45, 0.6, 0.2, 0.8), 1.5)
	# Out of order: a hazard sign in place of the CLOSED one, and something smouldering.
	var bust: bool = r.wear >= 100.0
	if bust:
		var smid: Vector2 = o + Vector2(px.size.x / 2.0, px.size.y / 2.0 + 4.0)
		for i in 2:
			var sph: float = fmod(at * 0.5 + i * 0.5, 1.0)
			ci.draw_circle(o + Vector2(px.size.x * (0.22 + 0.56 * i) + sin(at * 1.7 + i * 2.0) * 2.0, px.size.y - 12.0 - sph * 16.0), 2.0 + sph * 3.0, Color(0.3, 0.3, 0.33, 0.5 * (1.0 - sph)))
		var sway: float = sin(t * 2.0 + vid(r)) * 0.06
		ci.draw_set_transform(off() + smid, sway)
		ci.draw_line(Vector2(-16, -16), Vector2(0, -24), INK, 1.0)
		ci.draw_line(Vector2(16, -16), Vector2(0, -24), INK, 1.0)
		RoomArt.box(ci, Rect2(-25, -16, 50, 27), Color(1.0, 0.82, 0.2), 3, INK, 2)
		ci.draw_string(font, Vector2(-25, -4), "OUT OF", HORIZONTAL_ALIGNMENT_CENTER, 50, 10, INK)
		ci.draw_string(font, Vector2(-25, 7), "ORDER", HORIZONTAL_ALIGNMENT_CENTER, 50, 10, INK)
		ci.draw_set_transform(off())
	# A hanging CLOSED sign when nobody is running the room.
	var event_shut: bool = float(g.closed_until.get(ty, 0.0)) > 0.0
	if ((g.STAFFED.has(ty) and r.worker == null) or event_shut) and sailing and not bust:
		if ty != "checkin" or g.phase == g.PH_BOARDING:
			var mid: Vector2 = o + Vector2(px.size.x / 2.0, px.size.y / 2.0 + 4.0)
			var swing: float = sin(t * 2.0 + vid(r)) * 0.06
			ci.draw_set_transform(off() + mid, swing)
			ci.draw_line(Vector2(-16, -12), Vector2(0, -20), INK, 1.0)
			ci.draw_line(Vector2(16, -12), Vector2(0, -20), INK, 1.0)
			RoomArt.box(ci, Rect2(-25, -12, 50, 17), Color(0.97, 0.96, 0.9), 3, Color(0.8, 0.15, 0.15), 2)
			ci.draw_string(font, Vector2(-25, 1), "CLOSED", HORIZONTAL_ALIGNMENT_CENTER, 50, 10, Color(0.8, 0.15, 0.15))
			ci.draw_set_transform(off())
	if r == g.selected:
		var sr: Rect2 = px.grow(3 + sin(t * 5.0))
		ci.draw_rect(sr, Color.WHITE, false, 2.0)


func lift_live(ci: CanvasItem, c: Vector2i) -> void:
	var sr: Rect2 = g.tile_rect(c)
	var L: Dictionary = g.lifts[g.lift_foot(c)]
	var here: bool = not L["moving"] and int(L["deck"]) == g.view_deck
	var nr: int = (L["riders"] as Array).size()
	var inner: Rect2 = sr.grow(-3)
	if here:
		# doors open: a lit car, and the tops of a few heads
		ci.draw_rect(inner, Color(0.98, 0.93, 0.7))
		ci.draw_rect(Rect2(inner.position, Vector2(4, inner.size.y)), Color(0.62, 0.66, 0.72))
		ci.draw_rect(Rect2(inner.position + Vector2(inner.size.x - 4, 0), Vector2(4, inner.size.y)), Color(0.62, 0.66, 0.72))
		for i in mini(nr, 4):
			ci.draw_circle(inner.position + Vector2(8 + (i % 2) * 9, 8 + int(i / 2.0) * 9), 3.5, INK)
			ci.draw_circle(inner.position + Vector2(8 + (i % 2) * 9, 8 + int(i / 2.0) * 9), 2.8, Color(0.95, 0.8, 0.6))
	else:
		ci.draw_rect(inner, Color(0.62, 0.66, 0.72))
		ci.draw_rect(Rect2(inner.position + Vector2(inner.size.x / 2.0 - 1, 0), Vector2(2, inner.size.y)), Color(0.3, 0.34, 0.42))
		if L["moving"]:
			# an arrow showing which way the car is heading
			var going_up: bool = int(L["deck"]) == 0
			var m: Vector2 = sr.position + Vector2(TILE / 2.0, TILE / 2.0 + (-1.0 if going_up else 1.0) * fmod(t * 14.0, 6.0))
			var dy: float = -1.0 if going_up else 1.0
			ci.draw_colored_polygon(PackedVector2Array([m + Vector2(-5, 3 * dy), m + Vector2(5, 3 * dy), m + Vector2(0, -5 * dy)]), Color(0.95, 0.75, 0.2))
	label(ci, sr.position + Vector2(4, -2), "LIFT", 8)


func ghosts(ci: CanvasItem) -> void:
	var tool: String = g.tool
	var hover: Vector2i = g.hover
	if (tool == "stairs" or tool == "lift") and g.is_deck(hover):
		var slo := Vector2i(hover.x, hover.y - g.deck_of(hover) * g.DECK_OFF)
		var shi: Vector2i = slo + Vector2i(0, g.DECK_OFF)
		var oks: bool = g.upper_deck and g.walkable(slo) and g.walkable(shi) and not g.reserved(slo) and not g.reserved(shi)
		ci.draw_rect(g.tile_rect(hover), Color(0.2, 0.9, 0.3, 0.5) if oks else Color(0.95, 0.2, 0.2, 0.5))
	elif tool == "bulldoze" and g.stairs.has(hover):
		ci.draw_rect(g.tile_rect(hover), Color(1, 0, 0, 0.4))
	elif (tool == "wall" or tool == "carpet") and g.is_deck(hover):
		var okp: bool = g.walkable(hover) and not (tool == "wall" and g.reserved(hover))
		ci.draw_rect(g.tile_rect(hover), Color(0.2, 0.9, 0.3, 0.5) if okp else Color(0.95, 0.2, 0.2, 0.5))
	elif tool != "" and tool != "bulldoze" and g.is_deck(hover) and g.DEFS.has(tool):
		var size: Vector2i = g.DEFS[tool]["size"]
		var bc: Vector2i = g.build_cell(hover)
		var rect := Rect2i(bc, size)
		var ok: bool = g.can_place(tool, bc, g.door)
		var gp: Rect2 = g.room_px(rect)
		door_mat(ci, rect, g.door, Color.WHITE)
		RoomArt.room(ci, tool, gp.position, gp.size, g.DEFS[tool]["color"], g.door)
		# Solid mint with a tick when it fits; dashed coral with a cross when it does not, or costs too much.
		var short: float = float(g.DEFS[tool]["cost"]) - g.money
		var good: bool = ok and short <= 0.0
		var tag: String = "Place %s" % g.DEFS[tool]["name"]
		if short > 0.0:
			tag = "$%s short" % ShelfButton.commas(ceili(short))
		elif not ok:
			tag = "Does not fit here"
		if good:
			RoomArt.box(ci, gp, Color(MINT, 0.22), 5, MINT, 3)
		else:
			RoomArt.box(ci, gp, Color(CORAL, 0.38), 5)
			ShelfButton.dashed(ci, gp, CORAL, 3.0, 5.0)
		var tw: float = font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var pill := Rect2(gp.position.x + gp.size.x / 2.0 - (tw + 34.0) / 2.0, gp.position.y - 30.0, tw + 34.0, 24.0)
		if pill.position.y + g.view_shift < 46.0:
			pill.position.y = gp.end.y + 6.0
		RoomArt.box(ci, pill, MINT if good else Color("ffb3a3"), 6, Color("122134"), 2)
		if good:
			ShelfButton.tick(ci, pill.position + Vector2(14, 12), 5.0, Color("122134"))
		else:
			ShelfButton.cross(ci, pill.position + Vector2(14, 12), 4.0, Color("122134"))
		ci.draw_string(font, pill.position + Vector2(25, 17), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("122134"))
	elif tool == "bulldoze" and g.grid_room.has(hover):
		ci.draw_rect(g.room_px(g.grid_room[hover].rect), Color(1, 0, 0, 0.4))


# ================================================================ little people
func person(ci: CanvasItem, pos: Vector2, kind: String, mood: float, id: int, pose: String, tired: bool) -> void:
	# One stamp from the sprite sheet. Until the sheet is baked, draw the long way.
	if atlas == null:
		person_vec(ci, off(), pos, kind, mood, id, pose, tired, at * 11.0 + id)
		ci.draw_set_transform(off())
		return
	var row: int = KINDS.find(kind)
	if row < 0:
		row = 0
	var b: int
	if mood < 0.0:
		b = id % 3 + (3 if tired else 0)
	else:
		b = clampi(int(mood / 16.67), 0, 5)
	var f := 2
	var shift := Vector2.ZERO
	if pose == "walk":
		f = int(at * 3.5 + id) % 2
		shift.y = -float(f)
	elif pose == "sit":
		f = 3
		shift.y = roundf(sin(at * 3.0 + id) * 0.6)
	elif pose == "swim":
		f = 4
		shift = Vector2(sin(at * 1.4 + id) * 2.5, cos(at * 1.1 + id) * 1.5).round()
	elif pose == "bed":
		f = 5
	ci.draw_texture_rect_region(atlas, Rect2((pos - CELL_O + shift).round(), CELL), Rect2(Vector2((b * 6 + f) * CELL.x, row * CELL.y), CELL))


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


func singing(ci: CanvasItem, pos: Vector2, id: int, held: bool) -> void:
	# Somebody three sheets to the wind: flushed, a bottle in one hand and the tune getting
	# out at the top. Once a Master-at-Arms has them by the elbow the tune stops. Drawn on
	# top of the stamp from the sprite sheet.
	var hc: Vector2 = (pos + Vector2(0, -3.0 * PS)).round()
	ci.draw_circle(hc + Vector2(-2.9, 1.3), 1.3, Color(1.0, 0.3, 0.35, 0.85))
	ci.draw_circle(hc + Vector2(2.9, 1.3), 1.3, Color(1.0, 0.3, 0.35, 0.85))
	var hand: Vector2 = pos + Vector2(7.0, 4.0)
	var tilt: float = 0.2 if held else sin(at * 4.0 + id) * 0.5
	var neck: Vector2 = hand + Vector2(0, -8.0).rotated(tilt)
	ci.draw_line(hand, neck, INK, 4.6)
	ci.draw_line(hand + (neck - hand) * 0.08, hand + (neck - hand) * 0.62, Color(0.3, 0.7, 0.35), 2.6)
	ci.draw_line(hand + (neck - hand) * 0.62, hand + (neck - hand) * 0.94, Color(0.3, 0.7, 0.35), 1.4)
	if held:
		return
	var cols := [Color(1.0, 0.85, 0.2), Color(1.0, 0.5, 0.75), Color(0.45, 0.9, 1.0)]
	for i in 3:
		var ph: float = fmod(at * 0.55 + i * 0.33 + id * 0.37, 1.0)
		var np: Vector2 = pos + Vector2(-9.0 + i * 8.0 + sin(at * 2.5 + i * 2.0 + id) * 2.0, -15.0 - ph * 15.0)
		var fade: float = clampf(1.6 - ph * 1.6, 0.0, 1.0)
		# a quaver: a head, a stem and a tail
		ci.draw_circle(np, 3.0, Color(INK, fade))
		ci.draw_line(np + Vector2(2.2, 0.5), np + Vector2(2.2, -8.5), Color(INK, fade), 3.0)
		ci.draw_line(np + Vector2(2.2, -8.0), np + Vector2(6.0, -5.5), Color(INK, fade), 3.0)
		ci.draw_circle(np, 2.0, Color(cols[i], fade))
		ci.draw_line(np + Vector2(2.2, 0.0), np + Vector2(2.2, -8.0), Color(cols[i], fade), 1.2)
		ci.draw_line(np + Vector2(2.2, -7.7), np + Vector2(5.5, -5.6), Color(cols[i], fade), 1.2)


func lurgy(ci: CanvasItem, pos: Vector2, pose: String, id: int) -> void:
	# Somebody with the lurgy. Happy passengers have green faces too, so this is a
	# different green all over: a pea-soup body with spots, a pale face with crossed
	# eyes and a mouth that cannot settle, and the odd unhappy bubble. Drawn on top of
	# the stamp from the sprite sheet.
	var hc: Vector2 = pos
	var upright: bool = pose == "walk" or pose == "sit" or pose == "stand"
	if pose == "walk":
		hc.y -= float(int(at * 3.5 + id) % 2)
	elif pose == "sit":
		hc.y += roundf(sin(at * 3.0 + id) * 0.6)
	elif pose == "swim":
		hc += Vector2(sin(at * 1.4 + id) * 2.5, cos(at * 1.1 + id) * 1.5).round()
	hc = hc.round()
	if upright:
		var bc: Vector2 = hc + Vector2(0, 2.5 * PS)
		hc.y -= 3.0 * PS
		ci.draw_circle(bc, 5.2 * PS, Color(0.42, 0.62, 0.2))
		ci.draw_circle(bc + Vector2(-2.6, 2.4), 1.3, Color(0.3, 0.46, 0.12))
		ci.draw_circle(bc + Vector2(2.9, 1.2), 1.0, Color(0.3, 0.46, 0.12))
		ci.draw_circle(bc + Vector2(0.4, 4.2), 0.9, Color(0.3, 0.46, 0.12))
	var green := Color(0.78, 0.9, 0.5)
	# the face below the hairline, so hats and hair still say who it is
	var chin := PackedVector2Array()
	var jaw := PackedVector2Array()
	for i in 15:
		var a: float = -0.5 + (PI + 1.0) * i / 14.0
		chin.append(hc + Vector2(cos(a), sin(a)) * 4.3 * PS)
		jaw.append(hc + Vector2(cos(a), sin(a)) * 5.2 * PS)
	ci.draw_colored_polygon(jaw, INK)
	ci.draw_colored_polygon(chin, green)
	if pose == "bed":
		ci.draw_multiline(PackedVector2Array([hc + Vector2(-3.1, -0.5), hc + Vector2(-1.2, -0.5), hc + Vector2(1.2, -0.5), hc + Vector2(3.1, -0.5)]), INK, 1.0)
	else:
		# eyes screwed up, and a mouth that cannot settle
		ci.draw_multiline(PackedVector2Array([hc + Vector2(-3.4, -2.2), hc + Vector2(-1.2, -0.8), hc + Vector2(1.2, -0.8), hc + Vector2(3.4, -2.2)]), INK, 1.0)
	ci.draw_polyline(PackedVector2Array([hc + Vector2(-3.0, 3.0), hc + Vector2(-1.5, 1.8), hc + Vector2(0, 3.0), hc + Vector2(1.5, 1.8), hc + Vector2(3.0, 3.0)]), INK, 1.0)
	for i in 2:
		var ph: float = fmod(at * 0.7 + i * 0.5 + id * 0.37, 1.0)
		var bp: Vector2 = hc + Vector2(-5.0 + i * 10.0 + sin(at * 2.0 + i + id) * 1.5, -8.0 - ph * 9.0)
		ci.draw_arc(bp, 1.6 + ph * 1.4, 0.0, TAU, 10, Color(0.1, 0.2, 0.05, 0.9 * (1.0 - ph)), 2.2)
		ci.draw_arc(bp, 1.6 + ph * 1.4, 0.0, TAU, 10, Color(0.6, 0.95, 0.3, 1.0 - ph), 1.0)


func face(mood: float) -> Color:
	# Green and grinning down to red and furious.
	if mood < 0.0:
		return SKIN[0]
	return g.mood_colour(mood).lightened(0.12)


func bubble(ci: CanvasItem, tip: Vector2, text: String) -> void:
	# Plain rectangles: they all reach the graphics card in one batch, and the width of
	# each thought is measured once, not every frame.
	if not widths.has(text):
		widths[text] = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var w: float = widths[text]
	var r := Rect2((tip + Vector2(-w / 2.0 - 5, -19)).round(), Vector2(w + 10, 15))
	ci.draw_rect(Rect2(tip + Vector2(-2, -5), Vector2(4, 3)), INK)
	ci.draw_rect(r.grow_individual(-2, 0, -2, 0), INK)
	ci.draw_rect(r.grow_individual(0, -2, 0, -2), INK)
	ci.draw_rect(r.grow_individual(-1, -1, -1, -1), INK)
	ci.draw_rect(r.grow_individual(-2, -1, -2, -1), Color(0.99, 0.97, 0.9))
	ci.draw_rect(r.grow_individual(-1, -2, -1, -2), Color(0.99, 0.97, 0.9))
	ci.draw_string(font, r.position + Vector2(5, 11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.55, 0.08, 0.08))


func zed(ci: CanvasItem, p: Vector2) -> void:
	var ph: float = fmod(at * 0.7 + p.x * 0.01, 1.0)
	var q: Vector2 = p + Vector2(ph * 4.0, -ph * 7.0)
	var s: float = 2.0 + ph * 2.0
	ci.draw_polyline(PackedVector2Array([q, q + Vector2(s, 0), q + Vector2(0, s), q + Vector2(s, s)]), Color(0.15, 0.2, 0.45, 1.0 - ph), 1.2)


func note(ci: CanvasItem, p: Vector2, col: Color) -> void:
	ci.draw_circle(p, 2.2, col)
	ci.draw_line(p + Vector2(1.8, 0), p + Vector2(1.8, -7), col, 1.2)
	ci.draw_line(p + Vector2(1.8, -7), p + Vector2(5, -5.5), col, 1.5)


func sparkle(ci: CanvasItem, p: Vector2, s: float, col: Color = Color(1, 1, 1, 0.9)) -> void:
	ci.draw_multiline(PackedVector2Array([p + Vector2(-s, 0), p + Vector2(s, 0), p + Vector2(0, -s), p + Vector2(0, s)]), col, 1.2)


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
				floaters.append([px.position + Vector2(px.size.x / 2.0 - 30, 8), "+$%d" % int(round(r.income - was)), 0.0, Color(0.55, 1.0, 0.6)])
		last_income[r] = r.income
