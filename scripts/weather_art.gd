extends RefCounted
# Cruise Shipulator - the weather, drawn. Like scripts/room_art.gd, every line of it is code.
#
# Four pictures: the white horses on a rough sea (under the ship), the rain and the
# lightning (over it), what a queasy passenger looks like, and the weather glass in
# the top bar. The sea state is a number from scripts/weather.gd: 0 calm, 1 choppy,
# 2 a storm. Nothing here knows any rules.

const INK := Color(0.07, 0.1, 0.16)
const BRASS := Color(0.89, 0.69, 0.29)
const CREAM := Color(0.96, 0.93, 0.82)
const CHOP_SEA := Color(0.13, 0.36, 0.5)
const STORM_SEA := Color(0.1, 0.22, 0.34)
const FLASH_EVERY := 7.3      # seconds between lightning, give or take


static func sea_colour(base: Color, state: int) -> Color:
	if state >= 2:
		return base.lerp(STORM_SEA, 0.8)
	return base.lerp(CHOP_SEA, 0.55) if state == 1 else base


static func scramble(i: int, k: int) -> float:
	# A fixed number between 0 and 1 for the i-th thing, so nothing flickers.
	return float(absi((i * 73856093) ^ (k * 19349663)) % 1000) / 1000.0


static func sea(ci: CanvasItem, t: float, state: int, low: bool = false) -> void:
	# White horses: crests that lean, break and leave a line of foam, running aft faster than the ordinary waves.
	if state <= 0:
		return
	var n: int = 22 if state == 1 else 44
	if low:      # a slow computer gets the same sea with fewer horses (scripts/detail.gd)
		n = int(n / 3.0)
	var run: float = 70.0 + 45.0 * state
	for i in n:
		var x: float = fposmod(scramble(i, 3) * 1420.0 - t * run * (0.8 + 0.4 * scramble(i, 5)), 1420.0) - 70.0
		var y: float = 44.0 + scramble(i, 7) * 664.0 + sin(t * 1.9 + i) * (2.0 + 2.5 * state)
		var w: float = 16.0 + scramble(i, 11) * 14.0 + 8.0 * state
		var h: float = 3.0 + 2.5 * state
		var life: float = 0.5 + 0.5 * sin(t * 0.9 + i * 1.7)      # they rise and they subside
		var white := Color(1, 1, 1, (0.35 + 0.2 * state) * life)
		ci.draw_polyline(PackedVector2Array([Vector2(x, y), Vector2(x + w * 0.3, y - h), Vector2(x + w * 0.55, y - h * 0.5), Vector2(x + w * 0.8, y - h * 0.9), Vector2(x + w, y)]), white, 2.0)
		ci.draw_line(Vector2(x + w * 0.1, y + 2.0), Vector2(x + w * 1.3, y + 2.0), Color(1, 1, 1, 0.22 * life), 1.0)
		if state >= 2:
			ci.draw_circle(Vector2(x + w * 0.3, y - h - 1.0), 1.6, Color(1, 1, 1, 0.6 * life))
			ci.draw_circle(Vector2(x + w * 0.5, y - h - 3.0), 1.1, Color(1, 1, 1, 0.45 * life))


static func flash(t: float) -> float:
	# How bright the lightning is right now: two quick flickers, then nothing for a while.
	var ph: float = fposmod(t, FLASH_EVERY)
	if ph < 0.07:
		return 1.0
	return 0.6 if (ph > 0.15 and ph < 0.21) else 0.0


static func sky(ci: CanvasItem, t: float, state: int, low: bool = false) -> void:
	# Over the deck: a grey afternoon and flying spray in a chop; rain, gloom and lightning in a storm.
	if state <= 0:
		return
	var all := Rect2(-20, -80, 1320, 920)
	if state == 1:
		ci.draw_rect(all, Color(0.1, 0.16, 0.22, 0.07))
		for i in (8 if low else 26):
			var sx: float = fposmod(scramble(i, 13) * 1380.0 - t * 240.0, 1380.0) - 40.0
			var sy: float = 44.0 + scramble(i, 17) * 664.0 + sin(t * 3.0 + i) * 6.0
			ci.draw_line(Vector2(sx, sy), Vector2(sx - 7.0, sy + 1.5), Color(1, 1, 1, 0.3), 1.0)
		return
	ci.draw_rect(all, Color(0.03, 0.06, 0.14, 0.24))
	var rain := PackedVector2Array()
	for i in (40 if low else 130):
		var rx: float = fposmod(scramble(i, 19) * 1400.0 - t * 330.0, 1400.0) - 50.0
		var ry: float = fposmod(scramble(i, 23) * 760.0 + t * (640.0 + 160.0 * scramble(i, 29)), 760.0) - 30.0
		rain.append(Vector2(rx, ry))
		rain.append(Vector2(rx - 6.0, ry + 14.0))
	ci.draw_multiline(rain, Color(0.82, 0.9, 1.0, 0.38), 1.0)
	var f: float = flash(t)
	if f > 0.0:
		ci.draw_rect(all, Color(1.0, 1.0, 0.92, 0.2 * f))
		# the bolt itself, out over the bow
		var bx: float = 1180.0 + 60.0 * scramble(int(t / FLASH_EVERY), 31)
		ci.draw_colored_polygon(bolt(bx), Color(1.0, 0.97, 0.7, 0.9 * f))


static func bolt(bx: float) -> PackedVector2Array:
	# A fork of lightning coming down at bx: down the right-hand edge to the point, and back up the left.
	# The edges must not cross, or the engine cannot fill it and says so on every flash.
	return PackedVector2Array([Vector2(bx + 6, 40), Vector2(bx - 3, 80), Vector2(bx + 5, 84), Vector2(bx - 12, 128), Vector2(bx - 4, 92), Vector2(bx - 11, 88), Vector2(bx, 40)])


static func glass_bolt(glyph: Vector2) -> PackedVector2Array:
	# And the small one under the cloud on the weather glass.
	return PackedVector2Array([glyph + Vector2(0.6, 1.6), glyph + Vector2(-1.8, 4.6), glyph + Vector2(-0.2, 4.4), glyph + Vector2(-1.2, 7.0), glyph + Vector2(2.2, 3.2), glyph + Vector2(0.6, 3.4)])


static func queasy(ci: CanvasItem, pos: Vector2, id: int, at: float, ps: float) -> void:
	# Somebody the sea is not agreeing with: green about the gills, a hand to the mouth,
	# and a small wavy line overhead where the horizon keeps going. Drawn on top of the
	# stamp from the sprite sheet; not the pea-soup green of the lurgy, which is all over.
	var hc: Vector2 = (pos + Vector2(0, -3.0 * ps)).round()
	ci.draw_circle(hc + Vector2(-2.8, 1.6), 1.7, Color(0.5, 0.78, 0.36, 0.9))
	ci.draw_circle(hc + Vector2(2.8, 1.6), 1.7, Color(0.5, 0.78, 0.36, 0.9))
	ci.draw_line(hc + Vector2(-1.6, 3.2), hc + Vector2(1.6, 3.2), INK, 1.4)      # mouth firmly shut
	var wave := PackedVector2Array()
	for i in 7:
		wave.append(hc + Vector2(-7.0 + i * 2.4, -9.5 + sin(at * 5.0 + id + i * 1.1) * 1.8))
	ci.draw_polyline(wave, INK, 3.0)
	ci.draw_polyline(wave, Color(0.55, 0.85, 0.95), 1.4)


static func slosh(ci: CanvasItem, o: Vector2, size: Vector2, t: float, state: int) -> void:
	# The Pool in rough weather: the water has ideas of its own.
	if state <= 0:
		return
	for i in 2 + state * 2:
		var ph: float = fmod(t * (0.5 + 0.2 * state) + i * 0.29, 1.0)
		var edge: Vector2 = o + Vector2(size.x * (0.14 + 0.72 * scramble(i, 37)), size.y * (0.2 if i % 2 == 0 else 0.88))
		var up: float = -1.0 if i % 2 == 0 else 1.0
		ci.draw_arc(edge + Vector2(0, up * ph * 9.0), 2.0 + ph * 4.0, 0.0, TAU, 10, Color(0.75, 0.92, 1.0, 0.8 * (1.0 - ph)), 1.5)
		ci.draw_circle(edge + Vector2(sin(i * 2.0) * 6.0, up * ph * 14.0), 1.4, Color(0.75, 0.92, 1.0, 0.9 * (1.0 - ph)))


static func glass(ci: CanvasItem, size: Vector2, state: int, t: float) -> void:
	# The weather glass: a brass barometer whose needle swings from FAIR round to STORMY,
	# with a small sun, a wave or a thundercloud on the dial in case anybody cannot read a needle.
	var c: Vector2 = size / 2.0
	var r: float = minf(size.x, size.y) / 2.0 - 1.0
	ci.draw_circle(c, r, INK)
	ci.draw_circle(c, r - 1.5, BRASS)
	ci.draw_circle(c, r - 4.0, INK)
	var dial := CREAM
	if state == 1:
		dial = Color(0.82, 0.88, 0.9)
	elif state >= 2:
		dial = Color(0.62, 0.68, 0.76)
	ci.draw_circle(c, r - 5.0, dial)
	for i in 7:      # the scale, from stormy on the left round to fair on the right
		var a: float = PI + PI * i / 6.0
		ci.draw_line(c + Vector2(cos(a), sin(a)) * (r - 6.5), c + Vector2(cos(a), sin(a)) * (r - 8.5), INK, 1.0)
	var glyph: Vector2 = c + Vector2(0, 5.0)
	if state <= 0:
		ci.draw_circle(glyph, 2.6, Color(1.0, 0.78, 0.2))
		for i in 6:
			var sa: float = TAU * i / 6.0 + t * 0.4
			ci.draw_line(glyph + Vector2(cos(sa), sin(sa)) * 3.4, glyph + Vector2(cos(sa), sin(sa)) * 4.8, Color(0.95, 0.62, 0.1), 1.0)
	elif state == 1:
		var w := PackedVector2Array()
		for i in 9:
			w.append(glyph + Vector2(-5.0 + i * 1.25, sin(i * 1.2 + t * 4.0) * 1.6))
		ci.draw_polyline(w, Color(0.1, 0.4, 0.62), 1.6)
	else:
		ci.draw_circle(glyph + Vector2(-2.2, -0.6), 2.4, Color(0.2, 0.24, 0.32))
		ci.draw_circle(glyph + Vector2(1.6, -1.0), 2.9, Color(0.2, 0.24, 0.32))
		ci.draw_rect(Rect2(glyph + Vector2(-4.0, -0.4), Vector2(8.2, 2.4)), Color(0.2, 0.24, 0.32))
		ci.draw_colored_polygon(glass_bolt(glyph), Color(1.0, 0.85, 0.2) if flash(t) > 0.0 or fmod(t, 1.4) < 0.9 else Color(0.8, 0.62, 0.1))
	# The needle: fair points up and to the right, change straight up, stormy up and to the left. It never quite holds still.
	var want: float = [-PI * 0.22, -PI * 0.5, -PI * 0.8][clampi(state, 0, 2)]
	var na: float = want + sin(t * (2.0 + 3.0 * state)) * (0.02 + 0.05 * state)
	var tip: Vector2 = c + Vector2(cos(na), sin(na)) * (r - 6.5)
	ci.draw_line(c - Vector2(cos(na), sin(na)) * 2.0, tip, INK, 2.4)
	ci.draw_line(c, tip, Color(0.78, 0.16, 0.14), 1.2)
	ci.draw_circle(c, 1.8, INK)
	ci.draw_circle(c, 1.0, BRASS)
