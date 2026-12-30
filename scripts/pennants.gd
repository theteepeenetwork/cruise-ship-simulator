extends Node2D
# Cruise Shipulator - the pennants won in the Gazette's Season (scripts/season.gd), flying on the ship.
#
# A child of the ship's view, like the follies: a dressing line from the bow down the starboard side, over the water,
# between the Helipad's side and the Fireworks Barge. One little swallow-tailed flag for each card won, each with its own
# colour and badge. The drawing is all static, so Goals and the Season's own panel hang the same flags. Redrawn only while
# there are pennants to fly, and nothing here touches the game's random numbers.

const Season = preload("res://scripts/season.gd")

const INK := Color(0.07, 0.1, 0.16)
const CREAM := Color(0.96, 0.93, 0.82)
const BRASS := Color(0.89, 0.69, 0.29)
const SLOT := Color(0.35, 0.45, 0.55, 0.55)      # where one not won yet would hang
const COLOURS := {"tour": Color("2a9d8f"), "cold": Color("4f9fd8"), "dry": Color("2b5f9e"), "skeleton": Color("4a4458"), "people": Color("d8483f"), "quiet": Color("8a62b8"), "shipshape": Color("e08a2e"), "net": Color("d9a91f")}
const W := 15.0
const H := 24.0

var g
var drawn := false


func setup(game) -> void:
	g = game


func _process(_delta: float) -> void:
	if g != null and (drawn or (g.season.on and not g.season.pennants.is_empty())):
		queue_redraw()


func ends() -> Array:
	# Off the starboard bow, where the hull steps in: from the bow rail aft and down towards the barge.
	var x: float = g.ORIGIN.x + g.hull_w * g.TILE
	return [Vector2(x - 6.0, g.ORIGIN.y + 12.9 * g.TILE), Vector2(x - 134.0, g.ORIGIN.y + 18.2 * g.TILE)]


func _draw() -> void:
	drawn = false
	if g == null or not g.season.on or g.season.pennants.is_empty():
		return
	drawn = true
	var e: Array = ends()
	line(self, e[0], e[1], g.season.pennants, g.view.t)


# ---------------------------------------------------------------- the drawing
static func rope_at(a: Vector2, b: Vector2, k: float) -> Vector2:
	return a.lerp(b, k) + Vector2(0, 14.0 * 4.0 * k * (1.0 - k))      # it sags


static func line(ci: CanvasItem, a: Vector2, b: Vector2, ids: Array, t: float) -> void:
	var rope := PackedVector2Array()
	for i in 17:
		rope.append(rope_at(a, b, i / 16.0))
	ci.draw_polyline(rope, INK, 3.5, true)
	ci.draw_polyline(rope, CREAM, 1.5, true)
	for p in [a, b]:
		ci.draw_circle(p, 5.0, INK)
		ci.draw_circle(p, 3.4, BRASS)
	for i in ids.size():
		flag(ci, rope_at(a, b, (i + 0.5) / maxf(ids.size(), 4.0)), str(ids[i]), t + i * 0.7, 1.2)


static func flag(ci: CanvasItem, at: Vector2, id: String, t: float, s: float = 1.0, won: bool = true) -> void:
	# `at` is the middle of the top edge, on the rope. It leans in the wind, the tails more than the top.
	var lean: float = sin(t * 2.3) * 2.2 * s if won else 0.0
	var w: float = W * s
	var h: float = H * s
	var pts := PackedVector2Array([at + Vector2(-w / 2.0, 0), at + Vector2(w / 2.0, 0), at + Vector2(w / 2.0 + lean, h), at + Vector2(lean * 0.8, h - 5.5 * s), at + Vector2(-w / 2.0 + lean, h)])
	var edge: PackedVector2Array = pts.duplicate()
	edge.append(pts[0])
	if not won:
		ci.draw_colored_polygon(pts, Color(SLOT, 0.18))
		ci.draw_polyline(edge, SLOT, 1.2 * s, true)
		return
	var col: Color = COLOURS.get(id, BRASS)
	ci.draw_colored_polygon(pts, col)
	ci.draw_colored_polygon(PackedVector2Array([pts[0], pts[1], pts[1] + Vector2(lean * 0.1, 3.0 * s), pts[0] + Vector2(lean * 0.1, 3.0 * s)]), BRASS)
	ci.draw_polyline(edge, INK, 1.6 * s, true)
	badge(ci, at + Vector2(lean * 0.45, 10.8 * s), id, s)


static func badge(ci: CanvasItem, c: Vector2, id: String, s: float) -> void:
	match id:
		"tour":      # a globe
			ci.draw_circle(c, 4.8 * s, CREAM)
			ci.draw_arc(c, 4.8 * s, 0.0, TAU, 18, INK, 0.9 * s, true)
			ci.draw_line(c + Vector2(-4.6, 0) * s, c + Vector2(4.6, 0) * s, INK, 0.8 * s)
			ci.draw_arc(c + Vector2(-4.0, 0) * s, 5.2 * s, -0.95, 0.95, 8, INK, 0.8 * s)
			ci.draw_arc(c + Vector2(4.0, 0) * s, 5.2 * s, PI - 0.95, PI + 0.95, 8, INK, 0.8 * s)
		"cold":      # a snowflake
			for k in 3:
				var d := Vector2.from_angle(k * PI / 3.0 + PI / 6.0) * 5.4 * s
				ci.draw_line(c - d, c + d, CREAM, 1.5 * s, true)
				for e in [d, -d]:
					ci.draw_circle(c + e * 0.95, 1.2 * s, CREAM)
		"dry":      # nothing but waves
			for y in [-3.4, 0.4, 4.2]:
				ci.draw_polyline(PackedVector2Array([c + Vector2(-5, y) * s, c + Vector2(-2.5, y - 2.0) * s, c + Vector2(0, y) * s, c + Vector2(2.5, y - 2.0) * s, c + Vector2(5, y) * s]), CREAM, 1.4 * s, true)
		"skeleton":
			ci.draw_circle(c + Vector2(0, -1.2) * s, 4.4 * s, CREAM)
			ci.draw_rect(Rect2(c + Vector2(-2.4, 2.0) * s, Vector2(4.8, 3.2) * s), CREAM)
			for x in [-1.8, 1.8]:
				ci.draw_circle(c + Vector2(x, -1.0) * s, 1.3 * s, INK)
			ci.draw_line(c + Vector2(0, 3.0) * s, c + Vector2(0, 5.2) * s, INK, 0.8 * s)
		"people":      # a heart
			for x in [-2.1, 2.1]:
				ci.draw_circle(c + Vector2(x, -1.6) * s, 2.6 * s, CREAM)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-4.5, -0.5) * s, c + Vector2(4.5, -0.5) * s, c + Vector2(0, 5.0) * s]), CREAM)
		"quiet":      # a note, crossed out
			ci.draw_circle(c + Vector2(-1.4, 3.0) * s, 2.1 * s, CREAM)
			ci.draw_line(c + Vector2(0.4, 3.0) * s, c + Vector2(0.4, -4.0) * s, CREAM, 1.4 * s)
			ci.draw_line(c + Vector2(0.4, -4.0) * s, c + Vector2(3.4, -2.4) * s, CREAM, 1.6 * s)
			ci.draw_line(c + Vector2(-4.8, -4.2) * s, c + Vector2(4.8, 5.0) * s, INK, 1.4 * s, true)
		"shipshape":      # a spanner
			ci.draw_line(c + Vector2(-3.2, 4.4) * s, c + Vector2(1.6, -1.6) * s, CREAM, 2.4 * s, true)
			ci.draw_arc(c + Vector2(2.4, -2.8) * s, 2.5 * s, -0.1, TAU - 1.7, 12, CREAM, 1.9 * s, true)
		"net":      # lightning
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(1.6, -5.6) * s, c + Vector2(-3.8, 0.8) * s, c + Vector2(-0.4, 0.8) * s, c + Vector2(-1.6, 5.8) * s, c + Vector2(3.8, -1.2) * s, c + Vector2(0.4, -1.2) * s]), CREAM)


static func rack(ci: CanvasItem, at: Vector2, won: Array, s: float, gap: float, t: float = 0.0) -> void:
	# All eight in a row on a rail, the ones not won yet as empty shapes. `at` is the left end of the rail.
	var n: int = Season.CARDS.size()
	ci.draw_line(at, at + Vector2(gap * n, 0), INK, 4.0)
	ci.draw_line(at, at + Vector2(gap * n, 0), BRASS, 2.0)
	for i in n:
		var id: String = str(Season.CARDS[i]["id"])
		flag(ci, at + Vector2(gap * (i + 0.5), 1), id, t + i * 0.7, s, won.has(id))
