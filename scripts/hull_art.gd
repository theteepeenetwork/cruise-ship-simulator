extends Node2D
# Cruise Shipulator - what each hull looks like (scripts/hulls.gd says what each one does).
#
# Two views of the same four ships, both drawn by code. From above, over the ship on the main screen: PAINT gives the
# deck and the rails their colours (scripts/ship_view.gd), and this node adds the rest in the water beside her, a paddle
# box, a pair of bow doors, or a steel bow with the ice still on it. From the side, as a portrait: side(), for the
# Dry Dock's page and the frames in the Hall of Ships. The first ship has no extras and looks exactly as she did.
# Nothing here touches the game's random numbers.

const Hulls = preload("res://scripts/hulls.gd")
const RoomArt = preload("res://scripts/room_art.gd")

const INK := Color(0.07, 0.1, 0.16)
const CREAM := Color(0.96, 0.93, 0.82)
const BRASS := Color(0.89, 0.69, 0.29)
const STEEL := Color(0.56, 0.61, 0.67)
const ICE := Color(0.86, 0.95, 0.99)
const PAINT := {
	"duchess": {"hull": Color(0.36, 0.07, 0.15), "side": Color(0.97, 0.91, 0.76), "trim": Color(0.86, 0.64, 0.22), "wood_a": Color(0.78, 0.55, 0.36), "wood_b": Color(0.7, 0.47, 0.3)},
	"grimsby": {"hull": Color(0.11, 0.24, 0.42), "side": Color(0.93, 0.45, 0.16), "trim": Color(0.95, 0.95, 0.93), "wood_a": Color(0.68, 0.7, 0.68), "wood_b": Color(0.62, 0.64, 0.63)},
	"reluctant": {"hull": Color(0.12, 0.12, 0.15), "side": Color(0.78, 0.17, 0.14), "trim": Color(0.72, 0.76, 0.8), "wood_a": Color(0.62, 0.72, 0.66), "wood_b": Color(0.55, 0.66, 0.6)},
}

var g
var drawn := ""


static func dress(game) -> Node2D:
	var n = load("res://scripts/hull_art.gd").new()
	n.g = game
	return n


func _process(_delta: float) -> void:
	if g != null and (g.hull != "" or drawn != ""):
		queue_redraw()


func _draw() -> void:
	drawn = "" if g == null else g.hull
	if drawn == "":
		return
	var o: Vector2 = g.ORIGIN
	var end := Vector2(o.x + g.hull_w * g.TILE, o.y + g.GH * g.TILE)      # the bow's furthest square, and the starboard rail
	var sailing: bool = not g.view.at_quay()
	var t: float = g.view.t
	match drawn:
		"duchess":
			bunting(self, Vector2(o.x + 172, end.y + 8), Vector2(end.x - 236.0, end.y + 8))
			paddle_box(self, Vector2(o.x + 11.0 * g.TILE, end.y + 4.0), g.view.at * (5.0 if sailing else 0.0), sailing, t)
		"grimsby":
			for x in range(int(o.x) + 190, int(end.x) - 250, 62):
				tyre(self, Vector2(x, end.y + 11.0 + sin(t * 1.4 + x) * 0.8))
			bow_doors(self, o, end, g.TILE)
		"reluctant":
			ice_bow(self, o, end, g.TILE)
			floes(self, o, end, t, sailing)
	name_board(self, Vector2(o.x + 14.0, end.y + 7.0), Hulls.title(drawn).to_upper())


# ---------------------------------------------------------------- from above
static func name_board(ci: CanvasItem, at: Vector2, name: String) -> void:
	var font: Font = ThemeDB.fallback_font
	var w: float = font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 18.0
	RoomArt.box(ci, Rect2(at, Vector2(w, 18)), Color(0.1, 0.17, 0.26), 4, BRASS, 2)
	ci.draw_string(font, at + Vector2(9, 13), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, CREAM)


static func bunting(ci: CanvasItem, a: Vector2, b: Vector2) -> void:
	var cols := [Color("d8483f"), CREAM, Color("2a9d8f"), BRASS]
	var n: int = maxi(1, int((b.x - a.x) / 22.0))
	for i in n:
		var p := Vector2(a.x + i * 22.0, a.y)
		ci.draw_colored_polygon(PackedVector2Array([p, p + Vector2(18, 0), p + Vector2(9, 13)]), INK)
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(2.5, 0.5), p + Vector2(15.5, 0.5), p + Vector2(9, 10)]), cols[i % 4])
	ci.draw_line(a, Vector2(a.x + n * 22.0, a.y), INK, 2.5)


static func paddle_box(ci: CanvasItem, c: Vector2, turn: float, sailing: bool, t: float) -> void:
	# Hung on the starboard rail: the top of the wheel in its drum, the blades going round underneath, and the wash.
	if sailing:
		for i in 7:
			var ph: float = fmod(t * 1.3 + i / 7.0, 1.0)
			ci.draw_circle(c + Vector2(-60.0 - ph * 90.0, 22.0 + sin(i * 2.1) * 14.0), 4.0 + 7.0 * ph, Color(1, 1, 1, 0.55 * (1.0 - ph)))
	RoomArt.box(ci, Rect2(c + Vector2(-58, -8), Vector2(116, 52)), Color(0.36, 0.07, 0.15), 10, INK, 2)
	RoomArt.box(ci, Rect2(c + Vector2(-51, -2), Vector2(102, 40)), Color(0.17, 0.1, 0.1), 6)
	var step := fposmod(turn * 6.0, 14.0)
	for i in 8:      # the blades, seen from above, sliding aft
		var x: float = 50.0 - i * 14.0 + step - 14.0
		if x > -50.0 and x < 44.0:
			ci.draw_rect(Rect2(c + Vector2(x, 0), Vector2(6, 36)), Color(0.84, 0.3, 0.22))
			ci.draw_rect(Rect2(c + Vector2(x, 0), Vector2(6, 3)), Color(0.96, 0.6, 0.45))
	for y in [7.0, 27.0]:      # and the two rims that hold them
		ci.draw_rect(Rect2(c + Vector2(-50, y), Vector2(100, 4)), BRASS)
	RoomArt.box(ci, Rect2(c + Vector2(-58, -8), Vector2(116, 11)), Color(0.97, 0.91, 0.76), 5, INK, 1)
	for i in 5:
		ci.draw_circle(c + Vector2(-44 + i * 22, -2.5), 3.2, BRASS)


static func tyre(ci: CanvasItem, c: Vector2) -> void:
	ci.draw_line(c + Vector2(0, -14), c, Color(0.93, 0.45, 0.16), 2.0)
	ci.draw_circle(c, 9.0, INK)
	ci.draw_circle(c, 7.4, Color(0.2, 0.21, 0.25))
	ci.draw_circle(c, 3.6, Color(0.13, 0.45, 0.6))
	ci.draw_arc(c, 6.0, PI, TAU, 10, Color(1, 1, 1, 0.25), 1.4)


static func hazard(ci: CanvasItem, a: Vector2, b: Vector2, wide: float) -> void:
	# A plank from a to b in black and yellow.
	var along: Vector2 = (b - a).normalized()
	var side := Vector2(-along.y, along.x) * wide / 2.0
	ci.draw_colored_polygon(PackedVector2Array([a - side * 1.3, b - side * 1.3, b + side * 1.3, a + side * 1.3]), INK)
	ci.draw_colored_polygon(PackedVector2Array([a - side, b - side, b + side, a + side]), Color(0.97, 0.79, 0.2))
	var length: float = (b - a).length()
	var k := 4.0
	while k < length - 12.0:
		var p: Vector2 = a + along * k
		ci.draw_colored_polygon(PackedVector2Array([p - side, p + along * 7.0 - side, p + along * 12.0 + side, p + along * 5.0 + side]), INK)
		k += 17.0


static func bow_doors(ci: CanvasItem, o: Vector2, end: Vector2, tile: int) -> void:
	# The bow opens. The two leaves stand folded back along her shoulders, and the ramp sticks out in front.
	for k in [1.0, -1.0]:
		var mid: float = o.y + 10.0 * tile
		var hinge := Vector2(end.x + 6.0, mid - k * (3.0 * tile + 14.0))
		var tip := Vector2(end.x - 118.0, mid - k * (7.4 * tile + 14.0))
		hazard(ci, hinge, tip, 17.0)
		ci.draw_circle(hinge, 7.0, INK)
		ci.draw_circle(hinge, 4.6, STEEL)
	RoomArt.box(ci, Rect2(end.x + 6.0, o.y + 7.6 * tile, 46, 4.8 * tile), Color(0.36, 0.4, 0.46), 3, INK, 2)
	for i in 6:
		ci.draw_rect(Rect2(end.x + 10.0, o.y + 7.9 * tile + i * 23.0, 38, 4), Color(0.55, 0.6, 0.66))


static func ice_bow(ci: CanvasItem, o: Vector2, end: Vector2, tile: int) -> void:
	# Steel plate, riveted on, down both shoulders and round the nose.
	var mid: float = o.y + 10.0 * tile
	for k in [1.0, -1.0]:
		var a := Vector2(end.x + 7.0, mid - k * 3.2 * tile)
		var b := Vector2(end.x - 206.0, mid - k * (10.0 * tile + 9.0))
		var out: Vector2 = Vector2(b.y - a.y, a.x - b.x).normalized() * k * 15.0
		if out.x < 0.0:
			out = -out
		ci.draw_colored_polygon(PackedVector2Array([a, b, b + out * 0.5, a + out * 1.5]), INK)
		ci.draw_colored_polygon(PackedVector2Array([a + out * 0.15, b + out * 0.12, b + out * 0.36, a + out * 1.3]), STEEL)
		for i in 9:
			ci.draw_circle(a.lerp(b, 0.05 + i * 0.11) + out * lerpf(0.75, 0.25, i / 9.0), 2.0, Color(0.33, 0.37, 0.43))
	RoomArt.box(ci, Rect2(end.x + 4.0, mid - 3.2 * tile, 14, 6.4 * tile), STEEL, 6, INK, 2)


static func floes(ci: CanvasItem, o: Vector2, end: Vector2, t: float, sailing: bool) -> void:
	# What she has broken lately, bobbing. One of them has a passenger.
	var spots := [[end.x - 46.0, o.y + 41.0, 23.0], [end.x - 96.0, o.y + 14.0, 14.0], [end.x - 30.0, end.y - 66.0, 18.0], [o.x + 250.0, end.y + 30.0, 17.0], [o.x + 384.0, end.y + 34.0, 24.0], [o.x + 520.0, end.y + 30.0, 13.0]]
	for i in spots.size():
		var c := Vector2(spots[i][0], float(spots[i][1]) + sin(t * 1.1 + i * 1.7) * 2.0)
		var r: float = spots[i][2]
		var pts := PackedVector2Array()
		var shade := PackedVector2Array()
		for k in 7:
			var a: float = k * TAU / 7.0 + i
			var p := Vector2(cos(a) * r * (0.85 + 0.2 * float((i + k) % 3)), sin(a) * r * 0.55)
			pts.append(c + p)
			shade.append(c + p + Vector2(0, 4))
		ci.draw_colored_polygon(shade, Color(0.42, 0.68, 0.82))
		ci.draw_colored_polygon(pts, ICE)
		ci.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.55, 0.78, 0.9), 1.5)
		if i == 4:
			penguin(ci, c + Vector2(0, -3), t)
	if sailing:
		for i in 4:
			var ph: float = fmod(t * 0.9 + i * 0.25, 1.0)
			ci.draw_circle(Vector2(end.x - 20.0 - ph * 90.0, end.y - 110.0 + ph * 80.0), 3.0 + 3.0 * ph, Color(1, 1, 1, 0.6 * (1.0 - ph)))


static func penguin(ci: CanvasItem, p: Vector2, t: float) -> void:
	var lean: float = sin(t * 2.0) * 1.2
	ci.draw_circle(p + Vector2(0, -5), 6.2, INK)
	ci.draw_circle(p + Vector2(0, -4), 4.0, CREAM)
	ci.draw_circle(p + Vector2(lean, -13), 4.6, INK)
	ci.draw_circle(p + Vector2(lean + 1.6, -13.6), 1.2, CREAM)
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(lean + 3.5, -14), p + Vector2(lean + 9, -12.2), p + Vector2(lean + 3.5, -11)]), Color(0.96, 0.62, 0.18))
	for k in [-3.0, 3.0]:
		ci.draw_circle(p + Vector2(k, 1.5), 1.8, Color(0.96, 0.62, 0.18))


# ---------------------------------------------------------------- from the side: the portrait
static func side(ci: CanvasItem, hull: String, box: Rect2, t: float, framed: bool = false) -> void:
	# She steams to the right across a strip of sea, 360 by 150 in her own measure, scaled to the box.
	var s: float = minf(box.size.x / 360.0, box.size.y / 150.0)
	var o: Vector2 = box.position + (box.size - Vector2(360, 150) * s) / 2.0
	RoomArt.box(ci, box, Color(0.62, 0.84, 0.93) if hull != "reluctant" else Color(0.72, 0.82, 0.9), 6)
	ci.draw_set_transform(o, 0.0, Vector2(s, s))
	var left: float = (box.position.x - o.x) / s      # the sea and sky run to the edges of the box, whatever its shape
	var right: float = (box.end.x - o.x) / s
	for i in 3:
		var cx: float = left + fposmod(40.0 + i * 130.0 - t * 4.0, right - left)
		for k in 3:
			ci.draw_circle(Vector2(clampf(cx + k * 13.0, left + 12.0, right - 12.0), 24.0 + (i % 2) * 10.0 - (4.0 if k == 1 else 0.0)), 10.0, Color(1, 1, 1, 0.7))
	var bob: float = sin(t * 1.6) * 1.5
	ci.draw_set_transform(o + Vector2(0, bob) * s, 0.0, Vector2(s, s))
	match hull:
		"duchess":
			_duchess(ci, t)
		"grimsby":
			_grimsby(ci, t)
		"reluctant":
			_reluctant(ci, t)
		_:
			_adequate(ci, t)
	ci.draw_set_transform(o, 0.0, Vector2(s, s))
	var low: float = (box.end.y - o.y) / s
	ci.draw_rect(Rect2(left, 124, right - left, low - 124.0), Color(0.11, 0.45, 0.6))
	var x: float = left
	while x < right - 10.0:
		ci.draw_arc(Vector2(x + 7.0, 126.0 + sin(t * 2.0 + x) * 1.0), 7.0, PI, TAU, 8, Color(0.75, 0.92, 0.97), 2.0)
		x += 14.0
	if hull == "reluctant":
		for i in 4:
			var fx: float = [18.0, 316.0, 338.0, 70.0][i]
			ci.draw_colored_polygon(PackedVector2Array([Vector2(fx - 14, 126), Vector2(fx - 8, 118), Vector2(fx + 9, 117), Vector2(fx + 15, 126)]), ICE)
			ci.draw_line(Vector2(fx - 14, 126), Vector2(fx + 15, 126), Color(0.5, 0.75, 0.88), 2.0)
		penguin(ci, Vector2(18, 116), t)
	ci.draw_set_transform(Vector2.ZERO)
	RoomArt.box(ci, box, Color(0, 0, 0, 0), 6, BRASS if framed else Color(0.25, 0.44, 0.6), 3 if framed else 2)


static func _poly(ci: CanvasItem, pts: Array, col: Color, edge: float = 2.0) -> void:
	var p := PackedVector2Array(pts)
	ci.draw_colored_polygon(p, col)
	p.append(p[0])
	ci.draw_polyline(p, INK, edge, true)


static func _deck(ci: CanvasItem, r: Rect2, col: Color, windows: int, round_ones: bool = false, lit: Color = Color(0.98, 0.86, 0.5)) -> void:
	RoomArt.box(ci, r, col, 3, INK, 2)
	for i in windows:
		var c := Vector2(r.position.x + r.size.x * (i + 0.5) / windows, r.position.y + r.size.y * 0.5)
		if round_ones:
			ci.draw_circle(c, 3.6, INK)
			ci.draw_circle(c, 2.4, lit)
		else:
			RoomArt.box(ci, Rect2(c - Vector2(4, 4), Vector2(8, 8)), lit, 1, INK, 1)


static func _smoke(ci: CanvasItem, at: Vector2, t: float, col: Color = Color(1, 1, 1, 0.8)) -> void:
	for i in 4:
		var ph: float = fmod(t * 0.35 + i * 0.25, 1.0)
		ci.draw_circle(at + Vector2(-ph * 46.0, -ph * 16.0), 4.0 + ph * 7.0, Color(col, col.a * (1.0 - ph)))


static func _flag(ci: CanvasItem, at: Vector2, col: Color, t: float) -> void:
	ci.draw_line(at, at + Vector2(0, -20), INK, 2.0)
	var w: float = sin(t * 5.0) * 1.8
	ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-1, -20), at + Vector2(-16, -18 + w), at + Vector2(-12, -14.5 + w), at + Vector2(-16, -10 + w), at + Vector2(-1, -11)]), col)


static func _adequate(ci: CanvasItem, t: float) -> void:
	_smoke(ci, Vector2(146, 34), t)
	_poly(ci, [Vector2(134, 60), Vector2(138, 36), Vector2(158, 36), Vector2(160, 60)], Color(0.86, 0.32, 0.26))
	ci.draw_rect(Rect2(137, 43, 22, 6), CREAM)
	_deck(ci, Rect2(84, 58, 150, 18), Color(0.96, 0.96, 0.94), 9)
	_deck(ci, Rect2(60, 74, 206, 18), Color(0.92, 0.93, 0.93), 13)
	_deck(ci, Rect2(214, 44, 40, 16), Color(0.96, 0.96, 0.94), 3)
	_flag(ci, Vector2(50, 92), Color("d8483f"), t)
	_poly(ci, [Vector2(34, 91), Vector2(334, 91), Vector2(300, 134), Vector2(52, 134)], Color(0.08, 0.19, 0.29))
	ci.draw_line(Vector2(38, 97), Vector2(328, 97), BRASS, 3.0)
	for i in 9:
		ci.draw_circle(Vector2(80 + i * 25, 109), 4.0, CREAM)
		ci.draw_circle(Vector2(80 + i * 25, 109), 2.6, Color(0.35, 0.6, 0.72))


static func _duchess(ci: CanvasItem, t: float) -> void:
	for x in [118.0, 226.0]:      # two tall thin funnels with crowns on
		_smoke(ci, Vector2(x + 5, 14), t + x, Color(0.88, 0.86, 0.9, 0.8))
		_poly(ci, [Vector2(x, 62), Vector2(x + 1, 20), Vector2(x + 11, 20), Vector2(x + 12, 62)], Color(0.42, 0.09, 0.17))
		_poly(ci, [Vector2(x - 4, 20), Vector2(x - 6, 11), Vector2(x - 1, 15), Vector2(x + 6, 9), Vector2(x + 13, 15), Vector2(x + 18, 11), Vector2(x + 16, 20)], BRASS, 1.5)
	var cream := Color(0.98, 0.93, 0.8)
	_deck(ci, Rect2(92, 56, 168, 16), cream, 10, false, Color(1.0, 0.8, 0.4))
	_deck(ci, Rect2(56, 73, 240, 18), cream, 15, false, Color(1.0, 0.8, 0.4))
	for i in 15:      # scalloped awning
		ci.draw_circle(Vector2(64 + i * 16, 73), 6.0, Color("d8483f") if i % 2 == 0 else CREAM)
	ci.draw_rect(Rect2(54, 65, 244, 7), Color(0.42, 0.09, 0.17))
	_flag(ci, Vector2(46, 92), BRASS, t)
	_poly(ci, [Vector2(30, 90), Vector2(336, 90), Vector2(312, 134), Vector2(48, 134)], Color(0.42, 0.09, 0.17))
	ci.draw_line(Vector2(34, 96), Vector2(332, 96), BRASS, 3.0)
	# the paddle box, with the wheel going round in it
	var c := Vector2(174, 112)
	ci.draw_circle(c, 38.0, INK)
	ci.draw_circle(c, 35.5, cream)
	ci.draw_circle(c, 30.0, Color(0.2, 0.1, 0.12))
	for i in 10:
		var a: float = i * TAU / 10.0 + t * 1.4
		var d := Vector2(cos(a), sin(a))
		ci.draw_line(c, c + d * 28.0, Color(0.84, 0.3, 0.22), 3.0)
		ci.draw_line(c + d * 25.0 + Vector2(-d.y, d.x) * 5.0, c + d * 25.0 - Vector2(-d.y, d.x) * 5.0, Color(0.96, 0.6, 0.45), 4.0)
	ci.draw_arc(c, 19.0, 0.0, TAU, 28, BRASS, 2.5)
	ci.draw_circle(c, 6.0, BRASS)


static func _grimsby(ci: CanvasItem, t: float) -> void:
	_smoke(ci, Vector2(74, 26), t, Color(0.45, 0.45, 0.48, 0.7))
	_poly(ci, [Vector2(58, 56), Vector2(60, 30), Vector2(88, 30), Vector2(92, 56)], Color(0.93, 0.45, 0.16))
	ci.draw_rect(Rect2(61, 37, 27, 7), Color(0.11, 0.24, 0.42))
	ci.draw_string(ThemeDB.fallback_font, Vector2(69, 54), "SG", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, CREAM)
	_deck(ci, Rect2(216, 34, 62, 20), Color(0.95, 0.95, 0.93), 5, false, Color(0.6, 0.85, 0.95))
	_deck(ci, Rect2(46, 52, 252, 20), Color(0.95, 0.95, 0.93), 14)
	# a slab side: she is a shed that floats
	_poly(ci, [Vector2(28, 71), Vector2(300, 71), Vector2(300, 134), Vector2(40, 134)], Color(0.93, 0.45, 0.16))
	_poly(ci, [Vector2(33, 106), Vector2(300, 106), Vector2(300, 134), Vector2(40, 134)], Color(0.11, 0.24, 0.42))
	ci.draw_string(ThemeDB.fallback_font, Vector2(64, 96), "GRIMSBY  -  MOSTLY  ON  TIME", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, CREAM)
	for r in 4:      # rust, in the usual places
		ci.draw_rect(Rect2(52.0 + r * 66.0, 106, 3, 9 + (r % 3) * 5), Color(0.6, 0.3, 0.14, 0.8))
	# the bow: the visor up, the ramp down, and a small car wondering about it
	_poly(ci, [Vector2(300, 76), Vector2(300, 60), Vector2(338, 42), Vector2(346, 56)], Color(0.93, 0.45, 0.16))
	ci.draw_rect(Rect2(292, 78, 9, 44), Color(0.1, 0.11, 0.14))
	hazard(ci, Vector2(298, 121), Vector2(348, 110.0 + sin(t * 1.6) * 1.0), 7.0)
	RoomArt.box(ci, Rect2(304, 101, 26, 9), Color("2a9d8f"), 3, INK, 1)
	RoomArt.box(ci, Rect2(309, 94, 14, 9), Color(0.75, 0.92, 0.97), 3, INK, 1)
	for x in [310.0, 324.0]:
		ci.draw_circle(Vector2(x, 111), 3.4, INK)


static func _reluctant(ci: CanvasItem, t: float) -> void:
	_smoke(ci, Vector2(132, 26), t, Color(0.6, 0.62, 0.66, 0.8))
	_poly(ci, [Vector2(118, 60), Vector2(122, 28), Vector2(144, 28), Vector2(146, 60)], Color(0.12, 0.12, 0.15))
	ci.draw_rect(Rect2(121, 35, 23, 7), Color(0.95, 0.78, 0.2))
	_deck(ci, Rect2(158, 28, 74, 18), Color(0.96, 0.94, 0.88), 6, false, Color(0.6, 0.85, 0.95))
	_deck(ci, Rect2(150, 45, 90, 17), Color(0.96, 0.94, 0.88), 6)
	_deck(ci, Rect2(74, 60, 180, 18), Color(0.93, 0.9, 0.84), 11)
	ci.draw_line(Vector2(196, 28), Vector2(196, 8), INK, 3.0)
	ci.draw_circle(Vector2(196, 8), 4.0, Color(0.95, 0.78, 0.2))
	for k in 5:      # icicles, where the heating is supposed to be
		_poly(ci, [Vector2(82 + k * 36, 78), Vector2(90 + k * 36, 78), Vector2(86 + k * 36, 88 + (k % 2) * 4)], ICE, 1.0)
	_flag(ci, Vector2(60, 80), Color("4f9fd8"), t)
	# a deep red hull, a cutaway bow to ride up on the ice, and steel along the waterline
	_poly(ci, [Vector2(38, 78), Vector2(326, 70), Vector2(320, 96), Vector2(272, 134), Vector2(54, 134)], Color(0.78, 0.17, 0.14))
	_poly(ci, [Vector2(320, 96), Vector2(272, 134), Vector2(210, 134), Vector2(262, 108)], STEEL)
	for i in 6:
		ci.draw_circle(Vector2(228 + i * 14, 128 - i * 4.5), 1.8, INK)
	ci.draw_line(Vector2(42, 85), Vector2(322, 78), CREAM, 3.0)
	for i in 7:
		ci.draw_circle(Vector2(78 + i * 24, 102), 4.4, INK)
		ci.draw_circle(Vector2(78 + i * 24, 102), 2.8, Color(0.98, 0.86, 0.5))
	# and a face, if you look at it that way
	ci.draw_circle(Vector2(292, 88), 4.0, INK)
	ci.draw_arc(Vector2(292, 102), 6.0, PI + 0.4, TAU - 0.4, 8, INK, 2.0)
