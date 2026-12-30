extends Node2D
# Way one: drawn in 2D by code, in isometric. The floor and hull are one still drawing. Everything that stands up is a
# node of its own, and Godot draws the nodes from the back of the picture to the front; people are stamps from a sheet
# baked once, as they are in the game today.

const Layout = preload("layout.gd")
const INK := Color("241d35")
const WALL := 1.12
const LOW := 0.3
const LILAC := Color("a893c4")
const CREAM := Color("eddcc0")
const WHITE := Color("fbf9f6")
const GOLD := Color("e0a64e")
const SKINS := [Color("f7cfa8"), Color("e8b287"), Color("c08a5e")]
const DRESS := {      # shirt, legs, hair, skin
	"regular": ["f4f6fb", "3f6fb5", "6b4226", 0], "pensioner": ["b9a1ec", "7c6f8f", "dfe6f5", 1], "family": ["ff9a3d", "3b5f94", "8a4b22", 0],
	"party": ["ff5fa8", "fdf0f6", "e9b44c", 0], "roller": ["33374a", "23263a", "2b2230", 1], "culture": ["2fae9f", "5b4a3e", "3a2a24", 2],
	"chef": ["fbfbfd", "3b3f52", "4a2f20", 2], "swimmer": ["2f6fd0", "2f6fd0", "3a2a24", 0],
}
const CELL := Vector2(96, 120)      # one stamp, baked at twice its size
const FOOT := Vector2(48, 106)


class Piece extends Node2D:
	var fn: Callable
	func _draw() -> void:
		fn.call(self)


var d
var iso
var low := false
var sorted := Node2D.new()
var stamps: Array = []
var sheet: ImageTexture
var z0 := Vector2.ZERO      # screen position of the piece being drawn


func setup(layout, view, simple: bool) -> void:
	d = layout
	iso = view
	low = simple
	get_viewport().msaa_2d = Viewport.MSAA_DISABLED if low else Viewport.MSAA_4X
	var still := Piece.new()
	still.fn = ground
	add_child(still)
	sorted.y_sort_enabled = true
	add_child(sorted)
	furniture()
	bake()


func S(x: float, y: float, up: float = 0.0) -> Vector2:
	return iso.to_view(Vector2(x, y) * 30.0, up) - z0


# ---------------------------------------------------------------- the drawing kit: x along the ship, y across her
func poly(ci: CanvasItem, pts: Array, col: Color, line: float = 1.3) -> void:
	var p := PackedVector2Array(pts)
	ci.draw_colored_polygon(p, col)
	if line > 0.0:
		p.append(p[0])
		ci.draw_polyline(p, INK, line, true)


func box(ci: CanvasItem, x: float, y: float, up: float, w: float, l: float, h: float, col: Color, line: float = 1.3) -> void:
	# x, y: the corner nearest the stern on the far side. Three faces show: the top, the one aft and the one to starboard.
	poly(ci, [S(x, y, up), S(x, y + l, up), S(x, y + l, up + h), S(x, y, up + h)], col.darkened(0.06), line)
	poly(ci, [S(x, y + l, up), S(x + w, y + l, up), S(x + w, y + l, up + h), S(x, y + l, up + h)], col.darkened(0.24), line)
	poly(ci, [S(x, y, up + h), S(x + w, y, up + h), S(x + w, y + l, up + h), S(x, y + l, up + h)], col.lightened(0.1), line)


func disc(ci: CanvasItem, x: float, y: float, up: float, r: float, col: Color, line: float = 1.3) -> void:
	var p := []
	for i in 24:
		p.append(S(x + cos(i * TAU / 24) * r, y + sin(i * TAU / 24) * r, up))
	poly(ci, p, col, line)


func drum(ci: CanvasItem, x: float, y: float, up: float, r: float, h: float, col: Color, r2: float = -1.0) -> void:
	if r2 < 0.0:
		r2 = r
	var a: Vector2 = S(x, y, up)
	var b: Vector2 = S(x, y, up + h)
	var z: float = iso.zoom
	var p := []
	for i in 13:
		p.append(a + Vector2(cos(i * PI / 12) * r * z, sin(i * PI / 12) * r * z * 0.577))
	for i in 13:
		p.append(b + Vector2(-cos(i * PI / 12) * r2 * z, sin(i * PI / 12) * r2 * z * 0.577))
	poly(ci, p, col.darkened(0.13))
	disc(ci, x, y, up + h, r2, col.lightened(0.08))


func egg(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color, line: float = 1.3) -> void:
	var p := []
	for i in 22:
		p.append(c + Vector2(cos(i * TAU / 22) * rx, sin(i * TAU / 22) * ry))
	poly(ci, p, col, line)


func shade(ci: CanvasItem, x: float, y: float, r: float) -> void:
	disc(ci, x + r * 0.25, y - r * 0.05, 0.0, r, Color(0.15, 0.1, 0.25, 0.22), 0.0)


# ---------------------------------------------------------------- the still part
func outline(grow: float) -> Array:
	var L: float = Layout.LENGTH
	var B: float = Layout.BEAM
	var r := 2.2
	var p := [Vector2(L, -grow)]
	for i in 13:
		var a: float = -PI / 2 - PI / 2 * i / 12.0
		p.append(Vector2(r + cos(a) * (r + grow), r + sin(a) * (r + grow)))
	for i in 13:
		var a2: float = PI - PI / 2 * i / 12.0
		p.append(Vector2(r + cos(a2) * (r + grow), B - r + sin(a2) * (r + grow)))
	p.append(Vector2(L, B + grow))
	return p


func skirt(ci: CanvasItem, o: Array, top: float, bottom: float, col: Color) -> void:
	# The ship's side, a strip at a time so that it darkens round the corner.
	for i in range(1, o.size() - 1):
		var a: Vector2 = o[i]
		var b: Vector2 = o[i + 1]
		var turn_by: float = clampf((b - a).normalized().x, 0.0, 1.0)
		var c: Color = col.darkened(0.03 + 0.13 * turn_by)
		ci.draw_colored_polygon(PackedVector2Array([S(a.x, a.y, top), S(b.x, b.y, top), S(b.x, b.y, bottom), S(a.x, a.y, bottom)]), c)


func line_round(ci: CanvasItem, o: Array, up: float, col: Color, w: float, from: int = 0) -> void:
	var p := PackedVector2Array()
	for i in range(from, o.size()):
		p.append(S(o[i].x, o[i].y, up))
	ci.draw_polyline(p, col, w, true)


func ground(ci: CanvasItem) -> void:
	z0 = Vector2.ZERO
	var L: float = Layout.LENGTH
	var B: float = Layout.BEAM
	var I: float = Layout.INSIDE
	ci.draw_rect(Rect2(0, 0, 1280, 764), Color("0f5590"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 90:
		var c := Vector2(rng.randf() * 1280, rng.randf() * 764)
		var w: float = rng.randf_range(14, 30)
		ci.draw_polyline(PackedVector2Array([c, c + Vector2(w * 0.3, 3), c + Vector2(w * 0.7, 3), c + Vector2(w, 0)]), Color(0.55, 0.78, 0.92, 0.5), 1.5, true)
	var o: Array = outline(0.34)
	var dark := []
	for q in o:
		dark.append(S(q.x + 1.7, q.y - 0.3, -3.6))
	dark.append(S(L + 1.7, -0.6, -3.6))
	ci.draw_colored_polygon(PackedVector2Array(dark), Color(0.03, 0.12, 0.3, 0.5))
	skirt(ci, o, -2.75, -3.6, Color("24477f"))
	skirt(ci, o, -2.72, -3.0, Color("2f6fd0"))
	skirt(ci, o, 0.0, -2.75, Color("f1f0f8"))
	line_round(ci, o, -0.44, Color("b9bcd4"), 3.0, 8)
	line_round(ci, o, -2.72, INK, 1.2, 9)
	for row in 2:
		var up: float = -1.36 - row * 0.92
		var x := 2.9
		while x < L - 0.5:
			window(ci, Vector2(x - 0.5, B + 0.34), Vector2(x + 0.5, B + 0.34), up)
			x += 1.42
		for y in [3.0, 4.35, 5.7, 7.05]:
			window(ci, Vector2(-0.34, y - 0.48), Vector2(-0.34, y + 0.48), up)
	# the deck
	var top := []
	for q in o:
		top.append(S(q.x, q.y))
	poly(ci, top, WHITE, 0.0)
	line_round(ci, o, 0.0, INK, 1.6)
	line_round(ci, o, -3.6, INK, 1.6, 9)
	for i in [9, o.size() - 1]:      # the two ends of what you can see
		ci.draw_line(S(o[i].x, o[i].y), S(o[i].x, o[i].y, -3.6), INK, 1.4, true)
	var teak := PackedVector2Array()
	for q in outline(0.1):
		teak.append(S(q.x, q.y))
	ci.draw_colored_polygon(teak, Color("e6bb84"))
	var clip := PackedVector2Array()
	for q in outline(0.1):
		clip.append(q)
	for row in 30:
		var y0: float = row / 3.0
		var x := -rng.randf() * 2.0
		while x < I:
			var plank := PackedVector2Array([Vector2(x, y0), Vector2(minf(x + 2.4, I), y0), Vector2(minf(x + 2.4, I), y0 + 0.334), Vector2(x, y0 + 0.334)])
			for bit in Geometry2D.intersect_polygons(plank, clip):
				var q := PackedVector2Array()
				for e in bit:
					q.append(S(e.x, e.y))
				ci.draw_colored_polygon(q, Color("e6bb84").lerp(Color("d3a068"), rng.randf()))
				q.append(q[0])
				ci.draw_polyline(q, Color(0.55, 0.36, 0.2, 0.4), 1.0, true)
			x += 2.4
	# inside
	tiles(ci, Rect2(I, 0, L - I, B), Color("ecd8bb"), Color("dfc6a2"))
	rug(ci, Rect2(I, 4, L - I, 2), Color("b8323f"), Color("eebf57"))
	rug(ci, Rect2(Layout.CABINS), Color("7a5aa6"), Color("b79be0"))
	tiles(ci, Rect2(Layout.BUFFET), Color("fbeed6"), Color("eeb06a"))
	poly(ci, [S(I - 0.67, 4.25), S(I - 0.17, 4.25), S(I - 0.17, 5.75), S(I - 0.67, 5.75)], Color("2f6fd0"))
	for g in Layout.GLOWS:
		for ring in 6:
			disc(ci, g[0], g[1], 0.0, float(g[2]) * (1.0 - ring * 0.15), Color(1.0, 0.75, 0.35, 0.06), 0.0)
	# the pool goes down into the deck, so it is part of the floor
	var r := Rect2(Layout.POOL)
	var a: Vector2 = r.position
	poly(ci, [S(a.x, a.y, 0.2), S(a.x + 4, a.y, 0.2), S(a.x + 4, a.y + 4, 0.2), S(a.x, a.y + 4, 0.2)], WHITE)
	poly(ci, [S(a.x, a.y), S(a.x, a.y + 4), S(a.x, a.y + 4, 0.2), S(a.x, a.y, 0.2)], WHITE.darkened(0.08))
	poly(ci, [S(a.x, a.y + 4), S(a.x + 4, a.y + 4), S(a.x + 4, a.y + 4, 0.2), S(a.x, a.y + 4, 0.2)], WHITE.darkened(0.22))
	for i in 11:
		var k: float = 0.1 + i * 0.36
		for q in [Rect2(a.x + k, a.y + 0.02, 0.2, 0.24), Rect2(a.x + k, a.y + 3.74, 0.2, 0.24), Rect2(a.x + 0.02, a.y + k, 0.24, 0.2), Rect2(a.x + 3.74, a.y + k, 0.24, 0.2)]:
			poly(ci, [S(q.position.x, q.position.y, 0.2), S(q.end.x, q.position.y, 0.2), S(q.end.x, q.end.y, 0.2), S(q.position.x, q.end.y, 0.2)], Color("4a9be0"), 0.0)
	var w0: Vector2 = a + Vector2(0.27, 0.27)
	var w1: Vector2 = a + Vector2(3.73, 3.73)
	poly(ci, [S(w0.x, w0.y, 0.2), S(w1.x, w0.y, 0.2), S(w1.x, w1.y, 0.2), S(w0.x, w1.y, 0.2)], Color("35aee6"))
	poly(ci, [S(w0.x, w0.y, 0.2), S(w1.x, w0.y, 0.2), S(w1.x, w0.y + 0.14, 0.2), S(w0.x, w0.y + 0.14, 0.2)], Color("2384bd"), 0.0)
	poly(ci, [S(w1.x - 0.14, w0.y, 0.2), S(w1.x, w0.y, 0.2), S(w1.x, w1.y, 0.2), S(w1.x - 0.14, w1.y, 0.2)], Color("2a90c9"), 0.0)
	for i in 16:
		var c: Vector2 = Vector2(rng.randf_range(w0.x + 0.4, w1.x - 0.5), rng.randf_range(w0.y + 0.4, w1.y - 0.3))
		var pts := PackedVector2Array()
		for j in 9:
			pts.append(S(c.x + j * 0.06, c.y + sin(j * 1.1) * 0.06, 0.2))
		ci.draw_polyline(pts, Color(0.75, 0.95, 1.0, 0.8), 1.8, true)


func window(ci: CanvasItem, a: Vector2, b: Vector2, up: float) -> void:
	poly(ci, [S(a.x, a.y, up), S(b.x, b.y, up), S(b.x, b.y, up + 0.56), S(a.x, a.y, up + 0.56)], Color.WHITE)
	var e: Vector2 = (b - a) * 0.09
	a += e
	b -= e
	poly(ci, [S(a.x, a.y, up + 0.07), S(b.x, b.y, up + 0.07), S(b.x, b.y, up + 0.49), S(a.x, a.y, up + 0.49)], Color("2c6ea6"), 1.0)
	var m: Vector2 = a.lerp(b, 0.45)
	poly(ci, [S(a.x, a.y, up + 0.33), S(m.x, m.y, up + 0.33), S(m.x, m.y, up + 0.43), S(a.x, a.y, up + 0.43)], Color("7fc4e6"), 0.0)


func tiles(ci: CanvasItem, r: Rect2, a: Color, b: Color) -> void:
	for i in int(r.size.x * 2):
		for j in int(r.size.y * 2):
			var p: Vector2 = r.position + Vector2(i, j) * 0.5
			poly(ci, [S(p.x, p.y), S(p.x + 0.5, p.y), S(p.x + 0.5, p.y + 0.5), S(p.x, p.y + 0.5)], a if (i + j) % 2 else b, 0.0)


func rug(ci: CanvasItem, r: Rect2, a: Color, b: Color) -> void:
	for i in int(r.size.x):
		for j in int(r.size.y):
			var p: Vector2 = r.position + Vector2(i, j)
			poly(ci, [S(p.x, p.y), S(p.x + 1, p.y), S(p.x + 1, p.y + 1), S(p.x, p.y + 1)], a, 0.0)
			poly(ci, [S(p.x + 0.5, p.y + 0.05), S(p.x + 0.95, p.y + 0.5), S(p.x + 0.5, p.y + 0.95), S(p.x + 0.05, p.y + 0.5)], a.darkened(0.12), 0.0)
			poly(ci, [S(p.x + 0.5, p.y + 0.4), S(p.x + 0.6, p.y + 0.5), S(p.x + 0.5, p.y + 0.6), S(p.x + 0.4, p.y + 0.5)], b, 0.0)
	poly(ci, [S(r.position.x, r.position.y), S(r.end.x, r.position.y), S(r.end.x, r.end.y), S(r.position.x, r.end.y)], Color(0, 0, 0, 0), 1.6)


# ---------------------------------------------------------------- everything that stands up
func stand(x: float, y: float, fn: Callable) -> void:
	# x, y: the spot on the deck that decides who is in front.
	var p := Piece.new()
	z0 = Vector2.ZERO
	var at: Vector2 = S(x, y)
	p.position = at
	p.fn = func(ci: CanvasItem) -> void:
		z0 = at
		fn.call(ci)
	sorted.add_child(p)


func wall(x0: float, y0: float, x1: float, y1: float, h: float, col: Color, trim = null) -> void:
	# One square at a time, so that people can stand in front of one bit and behind the next.
	var n: int = maxi(1, int(round(maxf(absf(x1 - x0), absf(y1 - y0)))))
	var t := 0.14
	for i in n:
		var a := Vector2(lerpf(x0, x1, float(i) / n), lerpf(y0, y1, float(i) / n))
		var b := Vector2(lerpf(x0, x1, float(i + 1) / n), lerpf(y0, y1, float(i + 1) / n))
		var along: bool = absf(x1 - x0) > absf(y1 - y0)
		var mid: Vector2 = (a + b) * 0.5
		stand(mid.x, mid.y, func(ci: CanvasItem) -> void:
			var c: Vector2 = a - (Vector2(0, t / 2) if along else Vector2(t / 2, 0))
			var w: float = b.x - a.x if along else t
			var l: float = t if along else b.y - a.y
			box(ci, c.x, c.y, 0.0, w, l, h, col, 0.0)
			if trim != null:
				box(ci, c.x - 0.01, c.y, 0.0, w, l + 0.01, 0.34, trim, 0.0)
			box(ci, c.x - (0.0 if along else 0.05), c.y - (0.05 if along else 0.0), h, w + (0.0 if along else 0.1), l + (0.1 if along else 0.0), 0.08, WHITE, 0.0)
			for up in [0.0, h, h + 0.07]:      # lines along it but not between the squares
				if along:
					ci.draw_line(S(c.x, c.y + l, up), S(c.x + w, c.y + l, up), INK, 1.2, true)
				else:
					ci.draw_line(S(c.x, c.y, up), S(c.x, c.y + l, up), INK, 1.2, true)
			if along:
				ci.draw_line(S(c.x, c.y, h + 0.07), S(c.x + w, c.y, h + 0.07), INK, 1.2, true)
			else:
				ci.draw_line(S(c.x + w, c.y, h + 0.07), S(c.x + w, c.y + l, h + 0.07), INK, 1.2, true))


func porthole(x: float, y: float, along: bool) -> void:
	stand(x, y + 0.6 if along else y + 1.1, func(ci: CanvasItem) -> void:
		for q in [[0.2, Color("f2c25c")], [0.14, Color("8ed3f0")]]:
			var p := []
			for i in 20:
				var a: float = i * TAU / 20
				p.append(S(x + cos(a) * q[0], y, 0.74 + sin(a) * q[0]) if along else S(x, y + cos(a) * q[0], 0.74 + sin(a) * q[0]))
			poly(ci, p, q[1], 1.1))


func sign_board(x: float, y: float, col: Color, icon: String) -> void:
	stand(x, y + 0.5, func(ci: CanvasItem) -> void:
		var plate := func(x0: float, up: float, w: float, h: float, c: Color, line: float) -> void:
			poly(ci, [S(x + x0, y, up), S(x + x0 + w, y, up), S(x + x0 + w, y, up + h), S(x + x0, y, up + h)], c, line)
		plate.call(-0.28, 0.6, 0.56, 0.46, WHITE, 1.2)
		plate.call(-0.23, 0.65, 0.46, 0.36, col, 0.0)
		var bits := [[-0.17, 0.76, 0.34, 0.07], [-0.18, 0.71, 0.04, 0.22], [0.14, 0.71, 0.04, 0.1], [-0.12, 0.84, 0.1, 0.05]] if icon == "bed" else [[-0.12, 0.69, 0.045, 0.28], [0.08, 0.69, 0.045, 0.28], [-0.16, 0.87, 0.13, 0.05], [0.08, 0.83, 0.08, 0.14]]
		for b in bits:
			plate.call(b[0], b[1], b[2], b[3], Color.WHITE, 0.0))


func plant(x: float, y: float) -> void:
	stand(x, y, func(ci: CanvasItem) -> void:
		shade(ci, x, y, 0.3)
		box(ci, x - 0.18, y - 0.18, 0.0, 0.36, 0.36, 0.34, WHITE)
		var z: float = iso.zoom
		var c: Vector2 = S(x, y, 0.36)
		for i in 13:
			var a: float = lerpf(-1.4, 1.4, float((i * 5) % 13) / 12.0)
			var ln: float = z * (0.68 - absf(a) * 0.12)
			var dir := Vector2(sin(a), -cos(a))
			var side := Vector2(-dir.y, dir.x) * z * 0.075
			poly(ci, [c, c + dir * ln * 0.45 + side, c + dir * ln + Vector2(0, absf(a) * z * 0.1), c + dir * ln * 0.45 - side], [Color("3f9a46"), Color("5cb74f"), Color("2f8040")][i % 3], 1.0))


func lounger(x: float, y: float, away: bool) -> void:
	var s: float = -1.0 if away else 1.0      # which way the feet point
	stand(x, y, func(ci: CanvasItem) -> void:
		shade(ci, x, y, 0.5)
		var back := func() -> void:
			for q in [[-0.27, 0.54, Color.WHITE], [-0.19, 0.09, Color("3f78d8")], [-0.045, 0.09, Color("3f78d8")], [0.1, 0.09, Color("3f78d8")]]:
				poly(ci, [S(x + q[0], y - s * 0.3, 0.26), S(x + q[0] + q[1], y - s * 0.3, 0.26), S(x + q[0] + q[1], y - s * 0.68, 0.66), S(x + q[0], y - s * 0.68, 0.66)], q[2], 1.2 if q[0] < -0.2 else 0.0)
		if not away:
			back.call()
		box(ci, x - 0.27, y - 0.3 if not away else y - 0.62, 0.1, 0.54, 0.92, 0.1, Color("9a6238"))
		for q in [[-0.24, 0.48, Color.WHITE], [-0.17, 0.09, Color("3f78d8")], [-0.045, 0.09, Color("3f78d8")], [0.08, 0.09, Color("3f78d8")]]:
			var y0: float = y - 0.3 if not away else y - 0.62
			poly(ci, [S(x + q[0], y0, 0.24), S(x + q[0] + q[1], y0, 0.24), S(x + q[0] + q[1], y0 + 0.92, 0.24), S(x + q[0], y0 + 0.92, 0.24)], q[2], 1.0 if q[0] < -0.2 else 0.0)
		if away:
			back.call())


func parasol(x: float, y: float, col: Color) -> void:
	stand(x, y + 0.3, func(ci: CanvasItem) -> void:
		var z: float = iso.zoom
		disc(ci, x + 0.5, y - 0.1, 0.0, 0.75, Color(0.15, 0.1, 0.25, 0.2), 0.0)
		drum(ci, x, y, 0.0, 0.16, 0.06, WHITE)
		ci.draw_line(S(x, y), S(x, y, 1.4), INK, 5.0, true)
		ci.draw_line(S(x, y), S(x, y, 1.4), WHITE, 3.0, true)
		var tip: Vector2 = S(x, y, 1.62)
		var order := [6, 7, 5, 8, 4, 9, 3, 0, 2, 1]
		for i in order:
			var a: float = i * TAU / 10
			var b: float = (i + 1) * TAU / 10
			var p := []
			for k in [a, (a + b) / 2, b]:
				p.append(S(x, y, 1.22) + Vector2(cos(k) * 0.86 * z, sin(k) * 0.86 * z * 0.577))
			var ca: Vector2 = p[0].lerp(tip, 0.5) + Vector2(0, -z * 0.1)
			var cb: Vector2 = p[2].lerp(tip, 0.5) + Vector2(0, -z * 0.1)
			if not Geometry2D.triangulate_polygon(PackedVector2Array([tip, ca, p[0], p[1], p[2], cb])).is_empty():
				poly(ci, [tip, ca, p[0], p[1], p[2], cb], col if i % 2 else Color.WHITE, 1.1)
		egg(ci, tip, 3.0, 3.0, GOLD))


func bench(x: float, y: float, away: bool) -> void:
	stand(x, y, func(ci: CanvasItem) -> void:
		shade(ci, x, y, 0.55)
		var blue := Color("2f5fa8")
		if not away:
			box(ci, x - 0.6, y - 0.26, 0.0, 1.2, 0.12, 0.54, blue)
		box(ci, x - 0.6, y - 0.16, 0.0, 1.2, 0.4, 0.2, blue)
		box(ci, x - 0.5, y - 0.12, 0.2, 1.0, 0.36, 0.1, Color("4f86d8"))
		box(ci, x + 0.48, y - 0.18, 0.0, 0.13, 0.42, 0.38, blue)
		box(ci, x - 0.61, y - 0.18, 0.0, 0.13, 0.42, 0.38, blue)
		if away:
			box(ci, x - 0.6, y + 0.14, 0.0, 1.2, 0.12, 0.54, blue))


func lamp(x: float, y: float, up: float = 0.0, s: float = 1.0) -> void:
	stand(x, y, func(ci: CanvasItem) -> void:
		drum(ci, x, y, up, 0.13 * s, 0.05, GOLD)
		ci.draw_line(S(x, y, up), S(x, y, up + 0.7 * s), INK, 4.0, true)
		ci.draw_line(S(x, y, up), S(x, y, up + 0.7 * s), GOLD, 2.0, true)
		drum(ci, x, y, up + 0.62 * s, 0.2 * s, 0.26 * s, Color("ffe9a8"), 0.11 * s))


func bed(x: float, y: float, quilt: Color, asleep: bool) -> void:
	stand(x, y + 0.6, func(ci: CanvasItem) -> void:
		box(ci, x - 0.28, y + 0.12, 0.0, 0.56, 0.1, 0.68, Color("8a5228"))
		box(ci, x - 0.27, y + 0.2, 0.0, 0.54, 1.02, 0.2, Color("a8683a"))
		box(ci, x - 0.25, y + 0.2, 0.2, 0.5, 1.0, 0.13, Color.WHITE)
		box(ci, x - 0.18, y + 0.24, 0.33, 0.36, 0.24, 0.09, Color.WHITE)
		if asleep:
			var c: Vector2 = S(x, y + 0.38, 0.5)
			egg(ci, c, 8.5, 8.0, SKINS[0])
			egg(ci, c + Vector2(1, -3.5), 8.5, 5.0, Color("6b4226"), 1.0)
		box(ci, x - 0.28, y + 0.56, 0.21, 0.56, 0.66, 0.16 + (0.08 if asleep else 0.0), quilt)
		box(ci, x - 0.28, y + 0.5, 0.21, 0.56, 0.12, 0.17 + (0.08 if asleep else 0.0), Color.WHITE))


func table(x: float, y: float) -> void:
	stand(x, y, func(ci: CanvasItem) -> void:
		shade(ci, x, y, 0.42)
		drum(ci, x, y, 0.0, 0.15, 0.3, Color("8a5228"))
		drum(ci, x, y, 0.26, 0.38, 0.17, Color.WHITE)
		disc(ci, x + 0.1, y + 0.06, 0.44, 0.13, Color("dfe9f5"), 1.0)
		egg(ci, S(x + 0.1, y + 0.06, 0.49), 4.0, 2.8, Color("f4a03c"), 1.0)
		drum(ci, x - 0.13, y - 0.08, 0.43, 0.05, 0.12, Color("8ed3f0")))


func chair(x: float, y: float, back_aft: bool) -> void:
	stand(x, y - 0.02, func(ci: CanvasItem) -> void:
		if not back_aft:
			box(ci, x + 0.13, y - 0.18, 0.0, 0.07, 0.36, 0.62, Color("a8623a"))
		box(ci, x - 0.18, y - 0.18, 0.16, 0.36, 0.36, 0.1, Color("c2452f"))
		if back_aft:
			box(ci, x - 0.2, y - 0.18, 0.0, 0.07, 0.36, 0.62, Color("a8623a")))


func room(r: Rect2i, col: Color, trim: Color, door: int, slot: int) -> void:
	var a := Vector2(r.position)
	var b := Vector2(r.end)
	if door == 2:
		wall(a.x, a.y, a.x + slot, a.y, WALL, col, trim)
		wall(a.x + slot + 1, a.y, b.x, a.y, WALL, col, trim)
		for s in [0, 1]:
			stand(a.x + slot + s, a.y + 0.05, func(ci: CanvasItem) -> void: box(ci, a.x + slot + s - 0.08, a.y - 0.1, 0.0, 0.16, 0.2, WALL + 0.1, GOLD))
		stand(a.x + slot + 0.5, a.y + 0.56, func(ci: CanvasItem) -> void: box(ci, a.x + slot - 0.08, a.y - 0.1, WALL + 0.04, 1.16, 0.2, 0.13, GOLD))
	else:
		wall(a.x, a.y, b.x, a.y, WALL, col, trim)
	wall(b.x, a.y, b.x, b.y, WALL, col, trim)
	wall(a.x, a.y, a.x, b.y, LOW, LILAC)
	if door == 0:
		wall(a.x, b.y, a.x + slot, b.y, LOW, LILAC)
		wall(a.x + slot + 1, b.y, b.x, b.y, LOW, LILAC)
		for s in [0, 1]:
			stand(a.x + slot + s, b.y + 0.05, func(ci: CanvasItem) -> void:
				drum(ci, a.x + slot + s, b.y, 0.0, 0.08, 0.42, GOLD)
				egg(ci, S(a.x + slot + s, b.y, 0.5), 5.0, 5.0, GOLD))
	else:
		wall(a.x, b.y, b.x, b.y, LOW, LILAC)


func furniture() -> void:
	var L: float = Layout.LENGTH
	var B: float = Layout.BEAM
	var I: float = Layout.INSIDE
	wall(I, 0, L, 0, WALL, CREAM, Color("a9774f"))
	wall(L, 0, L, B, WALL, CREAM, Color("a9774f"))
	wall(I, B, L, B, LOW, LILAC)
	wall(I, 0, I, 4, LOW, LILAC)
	wall(I, 6, I, B, LOW, LILAC)
	for y in [4.0, 6.0]:
		stand(I, y, func(ci: CanvasItem) -> void: box(ci, I - 0.12, y - 0.1, 0.0, 0.24, 0.2, 1.3, WHITE))
	stand(I, 5.9, func(ci: CanvasItem) -> void:
		box(ci, I - 0.13, 3.85, 1.24, 0.26, 2.3, 0.16, WHITE)
		box(ci, I - 0.15, 4.15, 1.27, 0.03, 1.7, 0.09, Color("2f6fd0"), 0.8))
	for x in [8.6, 12.7, 14.65, 16.5]:
		porthole(x, 0.08, true)
	for y in [2.0, 5.0]:
		porthole(L - 0.08, y, false)
	bench(12.9, 3.55, false)
	bench(14.6, 3.55, false)
	bench(9.4, 6.5, true)
	lamp(13.75, 3.72)
	lamp(9.0, 6.3)
	for p in Layout.PLANTS:
		plant(p[0], p[1])
	for l in Layout.LOUNGERS:
		lounger(l[0], l[1], float(l[1]) > 5.0)
	for p in Layout.PARASOLS:
		parasol(p[0], p[1], Color(p[2]))
	# the Cabin Block
	var o := Vector2(Layout.CABINS.position)
	room(Layout.CABINS, Color("e9c79a"), Color("9a6238"), 0, 1)
	var quilts := [Color("3f78d8"), Color("e2617a"), Color("3f78d8"), Color("f0ad3a")]
	for i in 4:
		bed(o.x + [0.46, 1.12, 1.88, 2.54][i], o.y, quilts[i], i == 2)
	porthole(o.x + 0.62, o.y + 0.08, true)
	porthole(o.x + 2.38, o.y + 0.08, true)
	sign_board(o.x + 1.5, o.y + 0.1, Color("2f6fd0"), "bed")
	# the Buffet
	o = Vector2(Layout.BUFFET.position)
	room(Layout.BUFFET, Color("fbdcae"), Color("c2452f"), 2, 2)
	sign_board(o.x + 1.0, o.y + 0.1, Color("e0632f"), "food")
	var food := [["e8412f", "f4a03c"], ["f7d154", "f7d154"], ["5cb74f", "e8412f"], ["b5622b", "d98a45"]]
	stand(o.x + 3.1, o.y + 1.62, func(ci: CanvasItem) -> void:
		box(ci, o.x + 3.1, o.y + 0.46, 0.0, 0.62, 2.3, 0.44, Color("a8623a"))
		box(ci, o.x + 3.04, o.y + 0.4, 0.44, 0.74, 2.42, 0.07, Color("eef1f6"))
		for i in 4:
			var y: float = o.y + 0.52 + i * 0.58
			poly(ci, [S(o.x + 3.16, y, 0.51), S(o.x + 3.66, y, 0.51), S(o.x + 3.66, y + 0.46, 0.51), S(o.x + 3.16, y + 0.46, 0.51)], Color("9aa3b8"), 1.0)
			for j in 6:
				egg(ci, S(o.x + 3.26 + (j % 3) * 0.16, y + 0.13 + int(j / 3.0) * 0.2, 0.55), 4.2, 3.2, Color(food[i][j % 2]), 0.8)
		for y in [0.5, 2.7]:
			ci.draw_line(S(o.x + 3.42, o.y + y, 0.5), S(o.x + 3.42, o.y + y, 1.06), INK, 2.5, true)
		ci.draw_line(S(o.x + 3.42, o.y + 0.5, 1.06), S(o.x + 3.42, o.y + 2.7, 1.06), INK, 3.0, true)
		for i in 3:
			drum(ci, o.x + 3.42, o.y + 0.95 + i * 0.68, 0.9, 0.12, 0.13, Color("ffdf8a"), 0.05))
	for t in [[0.95, 1.0], [0.95, 2.15], [2.2, 1.95]]:
		table(o.x + t[0], o.y + t[1])
		chair(o.x + t[0] - 0.56, o.y + t[1], true)
		chair(o.x + t[0] + 0.56, o.y + t[1], false)
	for q in [["pensioner", 0.42, 1.0, 0.0, "sit"], ["party", 1.48, 1.0, PI, "sit"], ["regular", 0.42, 2.15, 0.0, "sit"], ["culture", 2.73, 1.95, PI, "sit"], ["chef", 2.72, 1.5, 0.0, "stand"]]:
		stand(o.x + float(q[1]), o.y + float(q[2]) + 0.02, func(ci: CanvasItem) -> void: person(ci, Vector2.ZERO, iso.zoom, q[0], q[3], q[4], 0.0))
	# swimmers
	var mid: Vector2 = Rect2(Layout.POOL).get_center()
	for s in [["swimmer", -0.95, -0.6, PI, "ffd83d"], ["party", 0.5, -0.85, PI * 0.5, "ff5fa8"], ["pensioner", -0.5, 0.95, PI * 0.5, "f0542d"]]:
		stand(mid.x + float(s[1]), mid.y + float(s[2]), func(ci: CanvasItem) -> void: person(ci, Vector2(0, -8), iso.zoom, s[0], s[3], "swim", 0.0, Color(s[4])))
	stand(mid.x + 0.35, mid.y + 0.5, func(ci: CanvasItem) -> void:
		var c: Vector2 = S(mid.x + 0.35, mid.y + 0.5, 0.35)
		egg(ci, c, 9.0, 9.0, Color.WHITE)
		egg(ci, c, 3.5, 9.0, Color("e8412f"), 0.8))
	rails()
	for x in [4.6, 9.2, 13.8]:
		lifeboat(x, B + 1.0)


func rails() -> void:
	var o: Array = outline(0.18)
	var draw_run := func(ci: CanvasItem, from: int, to: int) -> void:
		var run := 0.0
		var next := 0.4
		for i in range(from, to):
			var a: Vector2 = o[i]
			var b: Vector2 = o[i + 1]
			if from == 0 and a.x > Layout.INSIDE:
				a.x = Layout.INSIDE
			var ln: float = a.distance_to(b)
			while next < run + ln:
				var p: Vector2 = a.lerp(b, (next - run) / ln)
				ci.draw_line(S(p.x, p.y), S(p.x, p.y, 0.5), INK, 3.6, true)
				ci.draw_line(S(p.x, p.y), S(p.x, p.y, 0.5), Color.WHITE, 2.0, true)
				next += 0.72
			run += ln
			for q in [[0.18, 2.6, 1.2, Color.WHITE], [0.34, 2.6, 1.2, Color.WHITE], [0.52, 5.4, 3.4, GOLD]]:
				ci.draw_line(S(a.x, a.y, q[0]), S(b.x, b.y, q[0]), INK, q[1], true)
				ci.draw_line(S(a.x, a.y, q[0]), S(b.x, b.y, q[0]), q[3], q[2], true)
	stand(4.0, -0.5, func(ci: CanvasItem) -> void: draw_run.call(ci, 0, 13))
	stand(4.0, 14.0, func(ci: CanvasItem) -> void:
		draw_run.call(ci, 13, o.size() - 1)
		for x in [3.4, 7.0, 11.6]:
			var c: Vector2 = S(x, Layout.BEAM + 0.2, 0.27)
			egg(ci, c, 9.5, 11.0, Color("f0542d"))
			egg(ci, c, 4.0, 5.0, Color("cfc8e0"), 1.0))


func lifeboat(x: float, y: float) -> void:
	stand(x, y + 12.0, func(ci: CanvasItem) -> void:
		for s in [-0.95, 0.95]:
			ci.draw_line(S(x + s, Layout.BEAM + 0.36, -0.1), S(x + s, y, 0.12), INK, 6.0, true)
			ci.draw_line(S(x + s, Layout.BEAM + 0.36, -0.1), S(x + s, y, 0.12), Color.WHITE, 3.6, true)
			ci.draw_line(S(x + s, y, 0.12), S(x + s, y, -1.3), INK, 1.8, true)
		var hullp := []
		for i in 21:
			var a: float = PI * i / 20.0
			hullp.append(S(x - cos(a) * 1.38, y, -1.42 - sin(a) * 0.62))
		poly(ci, hullp, Color("f07a22"), 1.5)
		var deckp := []
		for i in 24:
			var a: float = TAU * i / 24.0
			deckp.append(S(x + cos(a) * 1.38, y + sin(a) * 0.4, -1.42))
		poly(ci, deckp, Color("ff9a4c"), 1.3)
		box(ci, x - 0.75, y - 0.26, -1.42, 1.5, 0.52, 0.32, Color("fff4e6"))
		for i in 4:
			var wx: float = x - 0.62 + i * 0.34
			poly(ci, [S(wx, y + 0.26, -1.34), S(wx + 0.22, y + 0.26, -1.34), S(wx + 0.22, y + 0.26, -1.2), S(wx, y + 0.26, -1.2)], Color("2c6ea6"), 0.8))


# ---------------------------------------------------------------- people
func person(ci: CanvasItem, at: Vector2, z: float, kind: String, face: float, pose: String, step: float, ring = null) -> void:
	# `face` is the way they are going on the flat deck. On the screen that is one of four diagonals.
	var w: Array = DRESS[kind]
	var shirt := Color(w[0])
	var legs := Color(w[1])
	var hair := Color(w[2])
	var skin: Color = SKINS[int(w[3])]
	var dir := Vector2.from_angle(face)
	var right: float = 1.0 if dir.x + dir.y >= 0.0 else -1.0
	var front: bool = dir.y - dir.x >= -0.01
	var u: float = z * 0.82      # one square of height
	var hip: Vector2 = at + Vector2(0, -0.36 * u)
	if pose == "sit":
		hip = at + Vector2(0, -0.36 * u)
	elif pose == "swim":
		hip = at + Vector2(0, 0.1 * u)
	var line: float = z / 38.0
	if pose != "swim":
		if pose != "sit":
			egg(ci, at + Vector2(z * 0.05, 0), z * 0.24, z * 0.12, Color(0.15, 0.1, 0.25, 0.25), 0.0)
		for s in [-1.0, 1.0]:
			var lift: float = maxf(0.0, step * s) * 0.09 * u
			var foot: Vector2 = at + Vector2(s * 0.08 * z + step * s * right * 0.05 * z, -lift - 0.03 * u)
			if pose == "sit":
				foot = at + Vector2(right * 0.2 * z + s * 0.05 * z, 0.02 * u)
			ci.draw_line(hip + Vector2(s * 0.07 * z, 0), foot, INK, 0.17 * z, true)
			ci.draw_line(hip + Vector2(s * 0.07 * z, 0), foot, legs, 0.17 * z - line * 2.2, true)
			egg(ci, foot + Vector2(right * 0.03 * z, 0), 0.09 * z, 0.055 * z, Color("3a2f3a"), line)
	var arm: Color = skin if kind == "regular" or kind == "party" or pose == "swim" else shirt
	var chest: Vector2 = hip + Vector2(0, -0.18 * u)
	var arms := func(s: float) -> void:
		var sh: Vector2 = chest + Vector2(s * 0.15 * z, -0.08 * u)
		var hand: Vector2 = chest + Vector2(s * 0.21 * z - step * s * right * 0.08 * z, 0.16 * u)
		if pose == "sit":
			hand = chest + Vector2(right * 0.24 * z, 0.04 * u + s * 0.03 * z)
		elif pose == "swim":
			hand = chest + Vector2(s * 0.36 * z, 0.1 * u)
		ci.draw_line(sh, hand, INK, 0.125 * z, true)
		ci.draw_line(sh, hand, arm, 0.125 * z - line * 2.0, true)
		egg(ci, hand, 0.055 * z, 0.055 * z, skin, line)
	arms.call(-right)
	var body := []
	for q in [[-0.13, -0.17], [0.13, -0.17], [0.175, 0.02], [0.165, 0.16], [0.1, 0.22], [-0.1, 0.22], [-0.165, 0.16], [-0.175, 0.02]]:
		body.append(chest + Vector2(q[0] * z, q[1] * u))
	poly(ci, body, shirt, line)
	if kind == "culture" and front:
		ci.draw_rect(Rect2(chest + Vector2(-0.07, 0) * z, Vector2(0.14, 0.1) * z), INK)
		ci.draw_circle(chest + Vector2(0, 0.05) * z, 0.03 * z, Color("8fd3e8"))
	if kind == "roller" and front:
		poly(ci, [chest + Vector2(-0.05, -0.15) * z, chest + Vector2(0.05, -0.15) * z, chest + Vector2(0, 0.08) * z], Color.WHITE, 0.0)
		ci.draw_circle(chest + Vector2(0, -0.13) * z, 0.035 * z, Color("d64545"))
	arms.call(right)
	if ring != null:
		for q in [[0.34, 0.19, INK], [0.34, 0.15, ring]]:
			ci.draw_set_transform(hip + Vector2(0, -0.1 * u), 0.0, Vector2(1, 0.6))
			ci.draw_arc(Vector2.ZERO, 0.26 * z, -0.2, PI + 0.2, 24, q[2], float(q[1]) * z, true)
			ci.draw_set_transform(Vector2.ZERO)
	# head
	var h: Vector2 = hip + Vector2(0, -0.58 * u)
	var hr: float = 0.205 * z
	egg(ci, h + Vector2(0, -0.02 * z), hr * 1.07, hr * 1.04, hair, line)
	if front:
		var f: Vector2 = h + Vector2(right * 0.045 * z, 0.035 * z)
		egg(ci, f, hr * 0.88, hr * 0.82, skin, 0.0)
		var fringe := []
		for i in 9:
			var a: float = PI + PI * i / 8.0
			fringe.append(h + Vector2(cos(a) * hr * 1.0, -0.02 * z + sin(a) * hr * 0.97))
		fringe.append(f + Vector2(hr * 0.75, -hr * 0.3))
		fringe.append(f + Vector2(-hr * 0.75, -hr * 0.3))
		ci.draw_colored_polygon(PackedVector2Array(fringe), hair)
		for s in [-1.0, 1.0]:
			egg(ci, f + Vector2(s * 0.07 * z + right * 0.02 * z, 0.0), 0.022 * z, 0.036 * z, INK, 0.0)
			egg(ci, f + Vector2(s * 0.115 * z + right * 0.01 * z, 0.06 * z), 0.03 * z, 0.018 * z, Color("f0998a"), 0.0)
		ci.draw_arc(f + Vector2(right * 0.02 * z, 0.05 * z), 0.035 * z, 0.3, PI - 0.3, 8, Color("8c3b3b"), line, true)
	var t: Vector2 = h + Vector2(0, -hr)
	match kind:
		"party":
			poly(ci, [t + Vector2(-0.12, 0.05) * z, t + Vector2(0.12, 0.05) * z, t + Vector2(0, -0.27) * z], Color("ffd83d"), line)
			egg(ci, t + Vector2(0, -0.27) * z, 0.045 * z, 0.045 * z, Color("4cc9f0"), line)
		"roller":
			egg(ci, t + Vector2(0, 0.06) * z, 0.25 * z, 0.09 * z, Color("23263a"), line)
			poly(ci, [t + Vector2(-0.15, 0.05) * z, t + Vector2(0.15, 0.05) * z, t + Vector2(0.16, -0.2) * z, t + Vector2(-0.16, -0.2) * z], Color("23263a"), line)
			poly(ci, [t + Vector2(-0.15, 0.05) * z, t + Vector2(0.15, 0.05) * z, t + Vector2(0.153, -0.02) * z, t + Vector2(-0.153, -0.02) * z], GOLD, 0.0)
			egg(ci, t + Vector2(0, -0.2) * z, 0.16 * z, 0.05 * z, Color("3a3e55"), line)
		"culture":
			egg(ci, t + Vector2(0.03, 0.03) * z, 0.23 * z, 0.09 * z, Color("c8324a"), line)
		"regular":
			egg(ci, t + Vector2(0, 0.09) * z, 0.28 * z, 0.1 * z, Color("f2d48a"), line)
			egg(ci, t + Vector2(0, 0.02) * z, 0.18 * z, 0.11 * z, Color("f2d48a"), line)
			ci.draw_arc(t + Vector2(0, 0.0) * z, 0.17 * z, 0.45, PI - 0.45, 12, Color("2f6fd0"), 0.05 * z, true)
		"pensioner":
			egg(ci, t + Vector2(0, 0.01) * z, 0.1 * z, 0.08 * z, hair, line)
		"chef":
			for q in [[-0.1, -0.12], [0.1, -0.12], [0, -0.18]]:
				egg(ci, t + Vector2(q[0], q[1]) * z, 0.11 * z, 0.1 * z, Color.WHITE, line)
			poly(ci, [t + Vector2(-0.14, 0.06) * z, t + Vector2(0.14, 0.06) * z, t + Vector2(0.15, -0.1) * z, t + Vector2(-0.15, -0.1) * z], Color.WHITE, line)
	if kind == "family" and pose == "walk":
		person(ci, at + Vector2(-right * 0.32, 0.06) * z, z * 0.62, "regular", face, "stand", step)


func bake() -> void:
	# Six kinds, four ways to face, two steps, at twice the size so that zooming in stays crisp.
	var vp := SubViewport.new()
	vp.size = Vector2i(int(CELL.x) * 8 * 2, int(CELL.y) * Layout.KINDS.size() * 2)
	vp.transparent_bg = true
	vp.msaa_2d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var p := Piece.new()
	p.scale = Vector2(2, 2)
	p.fn = func(ci: CanvasItem) -> void:
		for row in Layout.KINDS.size():
			for f in 8:
				person(ci, Vector2(f * CELL.x, row * CELL.y) + FOOT, iso.zoom, Layout.KINDS[row], PI / 2 * int(f / 2.0), "walk", 1.0 if f % 2 else -1.0)
	vp.add_child(p)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	sheet = ImageTexture.create_from_image(vp.get_texture().get_image())
	vp.queue_free()
	for w in d.people:
		var s := Sprite2D.new()
		s.texture = sheet
		s.region_enabled = true
		s.scale = Vector2(0.5, 0.5)
		s.centered = false
		s.offset = -FOOT * 2.0
		s.set_meta("row", Layout.KINDS.find(w["kind"]))
		sorted.add_child(s)
		stamps.append(s)
	show_people()


func show_people() -> void:
	for i in stamps.size():
		var p: Dictionary = d.people[i]
		var s: Sprite2D = stamps[i]
		s.position = iso.to_view(p["pos"])
		var way: int = posmod(int(round(float(p["face"]) / (PI / 2))), 4)
		var f: int = way * 2 + (1 if sin(float(p["phase"])) > 0.0 else 0)
		s.region_rect = Rect2(Vector2(f * CELL.x, int(s.get_meta("row")) * CELL.y) * 2.0, CELL * 2.0)
