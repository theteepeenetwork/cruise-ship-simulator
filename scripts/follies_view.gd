extends Node2D
# Cruise Shipulator - the follies, drawn on the ship, and the fireworks over her.
#
# A child of the ship's view (scripts/ship_view.gd), drawn over the deck: the Solid Gold
# Funnel on a casing of its own in the notch of the port quarter, the Helipad on an outrigger off the port bow, the
# Fireworks Barge towed off the starboard bow, gold taps in every Toilets and the orchestra on
# every Theatre's stage. scripts/follies.gd says which of them the ship owns and when the
# fireworks go up. The drawing is all static functions, so the Dry Dock's page can use the
# same pictures. Nothing here touches the game's random numbers.

const RoomArt = preload("res://scripts/room_art.gd")

const INK := Color(0.07, 0.1, 0.16)
const CREAM := Color(0.96, 0.93, 0.82)
const GOLD := Color(0.98, 0.8, 0.25)
const GOLD_DARK := Color(0.72, 0.5, 0.12)
const GOLD_LIGHT := Color(1.0, 0.93, 0.6)
const SPARKS := [Color(1.0, 0.45, 0.4), Color(1.0, 0.85, 0.3), Color(0.5, 0.95, 0.8), Color(1.0, 0.6, 0.85), Color(0.55, 0.8, 1.0), Color(1.0, 1.0, 0.95)]
const BURSTS := 10              # shells in a display
const BURST_GAP := 0.68         # seconds between one going up and the next
const RISE := 0.7               # seconds a shell takes to get up there
const BLOOM := 1.7              # and how long it hangs in the sky
const VOLLEYS := [3.2, 6.3]     # when the sound is played again, the display being longer than one box of fireworks

var g
var drawn := false              # something was drawn last frame, and wants wiping when there is nothing to draw
var volley := 0


func setup(game) -> void:
	g = game


func _process(delta: float) -> void:
	if g == null:
		return
	var f = g.follies
	if f.show_t >= 0.0:
		var was: float = f.show_t
		f.show_t += delta * (1.5 if g.speed >= 4 else 1.0)      # at four times the speed the evening is short, and so is the display
		if g.phase != g.PH_SEA and g.phase != g.PH_DISEMBARK:      # nobody left to look up
			f.show_t = maxf(f.show_t, f.SHOW_SECS - 1.0)
		if volley < VOLLEYS.size() and was < float(VOLLEYS[volley]) and f.show_t >= float(VOLLEYS[volley]):
			volley += 1
			g.sfx("fireworks", 0.85)
		if f.show_t >= f.SHOW_SECS:
			f.show_t = -1.0
	else:
		volley = 0
	if f.count() > 0 or f.showing() or drawn:
		queue_redraw()


# ---------------------------------------------------------------- where things are
func funnel_at() -> Vector2:
	return Vector2(19, 72)      # the notch in the port quarter, by the stern rail


func pad_at() -> Vector2:
	return Vector2(g.ORIGIN.x + (g.hull_w - 2.25) * g.TILE, g.ORIGIN.y + 2.3 * g.TILE)      # off the bow, where the hull narrows


func barge_at() -> Vector2:
	return Vector2(g.ORIGIN.x + (g.hull_w - 1.9) * g.TILE, g.ORIGIN.y + 18.55 * g.TILE)      # and the same on the other side


func _draw() -> void:
	drawn = false
	if g == null:
		return
	var f = g.follies
	var t: float = g.view.t
	if f.count() > 0:
		drawn = true
		if f.has("funnel"):
			casing(self, funnel_at())
			funnel(self, funnel_at(), t)
			tag(self, funnel_at() + Vector2(-13, 37), "GOLD", 8)
		if f.has("helipad"):
			var pad: Vector2 = pad_at()
			var busy: bool = g.phase == g.PH_BOARDING or g.phase == g.PH_DISEMBARK
			var parked: bool = g.count_rooms("suite") > 0 and g.phase != g.PH_SEA      # it waits in port for the Suites, and goes home when she sails
			helipad(self, pad, t, parked, pad + Vector2(-30, 46), busy)
			tag(self, pad + Vector2(-22, -40), "HELIPAD", 8)
		if f.has("barge"):
			var b: Vector2 = barge_at()
			barge(self, b, t, f.lit and not f.fired, b + Vector2(-78, -40))
			tag(self, b + Vector2(-38, 30), "FIREWORKS", 8)
		if f.has("taps") or f.has("orchestra"):
			draw_set_transform(g.view.off())
			var playing: bool = g.phase == g.PH_SEA
			for r in g.rooms:
				if not g.seen(r.rect.position):
					continue
				if r.type == "toilet" and f.has("taps"):
					taps(self, g.room_px(r.rect).position, t + r.rect.position.x)
				elif r.type == "theatre" and f.has("orchestra"):
					orchestra(self, g.room_px(r.rect).position, g.view.at, playing and g.room_open(r))
			draw_set_transform(Vector2.ZERO)
	if f.showing():
		drawn = true
		fireworks(self, f.show_t, f.SHOW_SECS, barge_at() + Vector2(0, -8), Rect2(150, 90, 900, 430))


# ---------------------------------------------------------------- small helpers
static func oval(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color, edge: Color = Color(0, 0, 0, 0), w: float = 0.0) -> void:
	var pts := PackedVector2Array()
	for k in 28:
		var a: float = k * TAU / 28.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_colored_polygon(pts, col)
	if w > 0.0:
		pts.append(pts[0])
		ci.draw_polyline(pts, edge, w, true)


static func twinkle(ci: CanvasItem, p: Vector2, s: float, col: Color = Color(1, 1, 1, 0.95)) -> void:
	if s <= 0.3:
		return
	ci.draw_multiline(PackedVector2Array([p + Vector2(-s, 0), p + Vector2(s, 0), p + Vector2(0, -s), p + Vector2(0, s)]), col, 1.3)
	ci.draw_multiline(PackedVector2Array([p + Vector2(-s, -s) * 0.4, p + Vector2(s, s) * 0.4, p + Vector2(s, -s) * 0.4, p + Vector2(-s, s) * 0.4]), col, 1.0)


static func tag(ci: CanvasItem, at: Vector2, text: String, size: int) -> void:
	var font: Font = ThemeDB.fallback_font
	ci.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, INK)
	ci.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, CREAM)


static func hsh(i: int, k: int) -> float:
	# A fixed scramble from 0 to 1: the same display every time, and nobody's dice are borrowed.
	return float(absi((i * 73856093) ^ (k * 19349663) ^ ((i + k) * 83492791)) % 10007) / 10007.0


# ---------------------------------------------------------------- the Solid Gold Funnel
static func half_oval(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	# The near half of an oval, from its right-hand end round to its left.
	var pts := PackedVector2Array()
	for k in 13:
		var a: float = k * PI / 12.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


static func casing(ci: CanvasItem, c: Vector2) -> void:
	# What it stands on: a steel casing built out from the hull, since no deck was ever meant to carry this.
	var r := Rect2(c + Vector2(-17, -27), Vector2(38, 56))
	RoomArt.box(ci, Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.25), 5)
	RoomArt.box(ci, r, Color(0.5, 0.55, 0.62), 5, INK, 2)
	RoomArt.box(ci, Rect2(r.position + Vector2(3, 3), r.size - Vector2(6, 6)), Color(0.62, 0.67, 0.73), 3)
	for p in [Vector2(5, 5), Vector2(32, 5), Vector2(5, 50), Vector2(32, 50)]:
		ci.draw_circle(r.position + p, 1.2, Color(0.3, 0.34, 0.42))


static func funnel(ci: CanvasItem, c: Vector2, t: float) -> void:
	# A proper funnel, seen as the passengers are: standing up, raked a little aft, with two bands and a rim. c is its middle.
	var foot: Vector2 = c + Vector2(1, 16)
	var top: Vector2 = c + Vector2(-2, -15)
	oval(ci, foot + Vector2(5, 2), 15, 6, Color(0, 0, 0, 0.3))
	var body := PackedVector2Array([top + Vector2(-11.5, 0), top + Vector2(11.5, 0)])
	body.append_array(half_oval(foot, 13.0, 5.5))
	ci.draw_colored_polygon(body, GOLD)
	# the shady side, the bright side, and a streak down the front
	var shade := PackedVector2Array([top + Vector2(6, 0), top + Vector2(11.5, 0), foot + Vector2(13, 0), foot + Vector2(11.3, 2.8), foot + Vector2(7, 4.6)])
	ci.draw_colored_polygon(shade, GOLD_DARK)
	var shine := PackedVector2Array([top + Vector2(-8.5, 0), top + Vector2(-4.5, 0), foot + Vector2(-5, 5.1), foot + Vector2(-9.5, 3.8)])
	ci.draw_colored_polygon(shine, GOLD_LIGHT)
	for u in [0.3, 0.46]:      # two bands, as funnels have: these are a darker gold, there being no other colour to hand
		var mid: Vector2 = top.lerp(foot, u)
		ci.draw_polyline(half_oval(mid, lerpf(11.5, 13.0, u), lerpf(4.6, 5.5, u)), Color(0.5, 0.33, 0.06), 2.6, true)
	body.append(body[0])
	ci.draw_polyline(body, INK, 2.0, true)
	# the rim, and the dark down the middle of it
	oval(ci, top, 13.5, 5.6, GOLD, INK, 2.0)
	ci.draw_polyline(half_oval(top + Vector2(0, 0.6), 12.0, 4.4), GOLD_DARK, 1.4, true)
	oval(ci, top + Vector2(0, -0.3), 9.5, 3.4, Color(0.2, 0.12, 0.05))
	oval(ci, top + Vector2(0.5, 0.4), 6.5, 2.0, Color(0.08, 0.05, 0.03))
	ci.draw_line(top + Vector2(-11.2, -1.2), top + Vector2(-7.5, -3.2), GOLD_LIGHT, 1.4, true)
	for i in 3:
		# what little smoke there is goes up politely, and aft
		var ph: float = fmod(t * 0.28 + i * 0.33, 1.0)
		ci.draw_circle(top + Vector2(-ph * 9.0 + sin(t * 1.1 + i * 2.0) * 1.5, -2.0 - ph * 15.0), 2.6 + ph * 4.5, Color(1, 1, 1, 0.4 * (1.0 - ph)))
	for i in 3:
		var tw: float = sin(t * 2.3 + i * 2.1)
		twinkle(ci, c + [Vector2(-7, -6), Vector2(9, 3), Vector2(-5, 13)][i], 4.5 * maxf(0.0, tw))


# ---------------------------------------------------------------- the Helipad, on its outrigger
static func helipad(ci: CanvasItem, c: Vector2, t: float, chopper: bool, strut: Vector2, spinning: bool = true) -> void:
	for d in [Vector2(-10, 0), Vector2(8, 6)]:
		ci.draw_line(c + d, strut + d, INK, 7.0)
		ci.draw_line(c + d, strut + d, Color(0.5, 0.55, 0.62), 4.0)
	ci.draw_circle(c + Vector2(3, 4), 35.0, Color(0, 0, 0, 0.25))
	ci.draw_circle(c, 35.0, INK)
	ci.draw_circle(c, 33.0, Color(0.38, 0.43, 0.5))
	ci.draw_arc(c, 26.0, 0.0, TAU, 40, Color(0.98, 0.82, 0.25), 2.5, true)
	for bar in [Rect2(-10, -12, 5, 24), Rect2(5, -12, 5, 24), Rect2(-10, -2.5, 20, 5)]:
		ci.draw_rect(Rect2(c + bar.position, bar.size), Color(0.97, 0.97, 0.95))
	for i in 4:
		var a: float = PI / 4.0 + i * PI / 2.0
		var lamp_on: bool = fmod(t * 1.5 + i * 0.25, 1.0) < 0.5
		ci.draw_circle(c + Vector2(cos(a), sin(a)) * 30.0, 2.4, INK)
		ci.draw_circle(c + Vector2(cos(a), sin(a)) * 30.0, 1.6, Color(0.4, 1.0, 0.5) if lamp_on else Color(0.12, 0.35, 0.18))
	if not chopper:
		return
	# The helicopter: plum, like the people in it. It never quite stops its rotor: the meter is running.
	var h: Vector2 = c + Vector2(1, 0)
	ci.draw_line(h + Vector2(-8, 0), h + Vector2(-30, -2), INK, 6.0)
	ci.draw_line(h + Vector2(-8, 0), h + Vector2(-30, -2), Color(0.46, 0.22, 0.62), 3.5)
	ci.draw_line(h + Vector2(-30, -8), h + Vector2(-30, 4), INK, 3.0)
	oval(ci, h, 15, 10, Color(0.46, 0.22, 0.62), INK, 1.5)
	oval(ci, h + Vector2(7, 0), 6, 7, Color(0.72, 0.9, 0.98), INK, 1.0)
	ci.draw_line(h + Vector2(-6, 12), h + Vector2(8, 12), INK, 2.0)
	ci.draw_line(h + Vector2(-6, -12), h + Vector2(8, -12), INK, 2.0)
	if spinning:
		ci.draw_circle(h, 27.0, Color(1, 1, 1, 0.13))
	for i in 2:
		var ra: float = (t * 23.0 if spinning else 0.5) + i * PI / 2.0
		var arm: Vector2 = Vector2(cos(ra), sin(ra)) * 27.0
		ci.draw_line(h - arm, h + arm, Color(0.1, 0.12, 0.18, 0.75), 2.5)
	ci.draw_circle(h, 2.5, INK)


# ---------------------------------------------------------------- the Fireworks Barge
static func barge(ci: CanvasItem, c: Vector2, t: float, lit: bool, rope: Vector2) -> void:
	var o: Vector2 = c + Vector2(0, sin(t * 1.4) * 1.5)
	var from: Vector2 = o + Vector2(-38, -4)
	ci.draw_polyline(PackedVector2Array([from, from.lerp(rope, 0.35) + Vector2(0, 7), from.lerp(rope, 0.7) + Vector2(0, 6), rope]), Color(0.9, 0.85, 0.7), 1.5, true)
	for i in 2:
		var ph: float = fmod(t * 0.5 + i * 0.5, 1.0)
		ci.draw_arc(o + Vector2(0, 2), 30.0 + ph * 16.0, 0.15, PI - 0.15, 18, Color(1, 1, 1, 0.3 * (1.0 - ph)), 1.5)
	RoomArt.box(ci, Rect2(o + Vector2(-39, -15), Vector2(78, 30)), Color(0.42, 0.18, 0.15), 8, INK, 2)
	RoomArt.box(ci, Rect2(o + Vector2(-34, -10), Vector2(68, 20)), Color(0.8, 0.62, 0.4), 4)
	for row in 2:
		for i in 5:
			var p: Vector2 = o + Vector2(-25 + i * 10.5, -4.5 + row * 9.5)
			ci.draw_circle(p, 3.8, INK)
			ci.draw_circle(p, 2.8, SPARKS[(i + row * 2) % 5])
			ci.draw_circle(p + Vector2(-0.8, -0.8), 1.0, Color(1, 1, 1, 0.8))
	# the man who lights them, in a tin hat, at the safe end
	ci.draw_circle(o + Vector2(29, 0), 4.6, INK)
	ci.draw_circle(o + Vector2(29, 0), 3.6, Color(0.6, 0.64, 0.7))
	ci.draw_circle(o + Vector2(28, -1), 1.3, Color(1, 1, 1, 0.6))
	if lit:
		var fl: float = 0.6 + 0.4 * sin(t * 17.0)
		ci.draw_circle(o + Vector2(22, 6), 2.6 * fl, Color(1.0, 0.6, 0.15, 0.9))
		twinkle(ci, o + Vector2(22, 6), 4.0 * fl, Color(1.0, 0.9, 0.5))


# ---------------------------------------------------------------- Gold Taps (o is the Toilets' corner)
static func taps(ci: CanvasItem, o: Vector2, t: float) -> void:
	for i in 2:
		var c: Vector2 = o + Vector2(6 + i * 26, 16)
		RoomArt.box(ci, Rect2(c + Vector2(6, 3), Vector2(10, 5)), GOLD, 2, INK, 1)
		ci.draw_rect(Rect2(c + Vector2(8, 4), Vector2(4, 1)), GOLD_LIGHT)
		ci.draw_arc(c + Vector2(11, 14), 5.0, 0.0, TAU, 20, GOLD, 1.6, true)
		twinkle(ci, c + Vector2(15, 4), 3.5 * maxf(0.0, sin(t * 2.0 + i * 2.4)))


# ---------------------------------------------------------------- the Ship's Orchestra (o is the Theatre's corner)
static func orchestra(ci: CanvasItem, o: Vector2, t: float, playing: bool) -> void:
	var seats := [Vector2(27, 42), Vector2(41, 37), Vector2(109, 37), Vector2(123, 42)]
	for i in seats.size():
		var p: Vector2 = o + seats[i] + Vector2(0, (absf(sin(t * 4.0 + i * 1.3)) * 1.5) if playing else 0.0)
		RoomArt.box(ci, Rect2(p + Vector2(-4.5, -1), Vector2(9, 8)), Color(0.1, 0.1, 0.14), 2, INK, 1)
		ci.draw_rect(Rect2(p + Vector2(-1, 0), Vector2(2, 4)), Color(0.97, 0.97, 0.95))      # a clean shirt front, for now
		ci.draw_circle(p + Vector2(0, -4.5), 3.6, INK)
		ci.draw_circle(p + Vector2(0, -4.5), 2.8, [Color(1.0, 0.86, 0.72), Color(0.8, 0.6, 0.44), Color(0.95, 0.76, 0.6), Color(0.6, 0.42, 0.3)][i])
		var side: float = 1.0 if i < 2 else -1.0
		match i:
			0:      # the tuba
				ci.draw_circle(p + Vector2(7, 1), 4.6, INK)
				ci.draw_circle(p + Vector2(7, 1), 3.7, GOLD)
				ci.draw_circle(p + Vector2(7, 1), 1.8, GOLD_DARK)
			1, 2:      # trumpets, pointed at the audience
				ci.draw_line(p + Vector2(2 * side, 2), p + Vector2(4 * side, 10), INK, 3.5)
				ci.draw_line(p + Vector2(2 * side, 2), p + Vector2(4 * side, 10), GOLD, 2.0)
				ci.draw_colored_polygon(PackedVector2Array([p + Vector2(4 * side - 3.5, 12), p + Vector2(4 * side + 3.5, 12), p + Vector2(4 * side, 7.5)]), GOLD)
			3:      # the cymbals
				var gap: float = (1.5 + 1.5 * sin(t * 4.0)) if playing else 2.0
				ci.draw_line(p + Vector2(-9 - gap, -2), p + Vector2(-9 - gap, 8), GOLD, 2.2)
				ci.draw_line(p + Vector2(-6 + gap, -2), p + Vector2(-6 + gap, 8), GOLD, 2.2)
	if playing:
		for i in 2:
			var ph: float = fmod(t * 0.5 + i * 0.5, 1.0)
			var n: Vector2 = o + Vector2(34 + i * 82 + sin(t * 2.0 + i) * 3.0, 30 - ph * 14.0)
			var col := Color(GOLD_LIGHT, 1.0 - ph)
			ci.draw_circle(n, 2.2, col)
			ci.draw_line(n + Vector2(1.8, 0), n + Vector2(1.8, -7), col, 1.2)
			ci.draw_line(n + Vector2(1.8, -7), n + Vector2(5, -5.5), col, 1.5)


# ---------------------------------------------------------------- the display itself
static func fireworks(ci: CanvasItem, show_t: float, total: float, from: Vector2, sky: Rect2) -> void:
	# Dusk comes down for the length of it, then ten shells go up from the barge, one after another.
	var dusk: float = clampf(show_t / 0.8, 0.0, 1.0) * clampf((total - show_t) / 1.4, 0.0, 1.0)
	ci.draw_rect(Rect2(-20, -80, 1320, 920), Color(0.03, 0.04, 0.16, 0.6 * dusk))
	for i in BURSTS:
		var age: float = show_t - (0.25 + i * BURST_GAP)
		if age < 0.0 or age > RISE + BLOOM:
			continue
		var target: Vector2 = sky.position + Vector2(hsh(i, 1) * sky.size.x, hsh(i, 2) * sky.size.y)
		if i % 2 == 1:
			target.x = sky.position.x + sky.size.x - (target.x - sky.position.x) * 0.6      # every other one further forward: nearer the barge
		var col: Color = SPARKS[i % SPARKS.size()]
		if age < RISE:
			var u: float = age / RISE
			var eased: float = 1.0 - (1.0 - u) * (1.0 - u)
			var head: Vector2 = from.lerp(target, eased) + Vector2(sin(u * 9.0 + i) * 4.0, 0)
			for k in 6:
				var back: float = maxf(0.0, eased - 0.03 * (k + 1))
				ci.draw_circle(from.lerp(target, back), 3.4 - k * 0.45, Color(1.0, 0.9, 0.6, 0.75 - k * 0.11))
			ci.draw_circle(head, 4.0, Color(1, 1, 0.9))
			continue
		var b: float = (age - RISE) / BLOOM
		var reach: float = (84.0 + 58.0 * hsh(i, 3)) * (1.0 - pow(1.0 - b, 3.0))
		var fade: float = 1.0 - b * b
		if b < 0.12:
			ci.draw_circle(target, 44.0 * (1.0 - b / 0.12) + 10.0, Color(1, 1, 0.9, 0.6 * (1.0 - b / 0.12)))
		var n: int = 22 + (i % 3) * 4
		var willow: bool = i % 4 == 3
		for k in n:
			var a: float = k * TAU / n + hsh(i, 4) * TAU
			var r: float = reach * (0.86 + 0.28 * hsh(i * 31 + k, 5))
			var p: Vector2 = target + Vector2(cos(a), sin(a)) * r + Vector2(0, (70.0 if willow else 26.0) * b * b)
			var tail: Vector2 = target + Vector2(cos(a), sin(a)) * r * 0.82 + Vector2(0, (70.0 if willow else 26.0) * b * b * 0.8)
			var c2: Color = Color(1.0, 0.85, 0.35) if willow else (col if k % 2 == 0 or i % 3 != 0 else SPARKS[(i + 2) % SPARKS.size()])
			ci.draw_line(tail, p, Color(c2, 0.6 * fade), 2.6)
			ci.draw_circle(p, 8.0 - 3.0 * b, Color(c2, 0.22 * fade))
			if b > 0.55 and hsh(i * 17 + k, int(show_t * 12.0)) < 0.35:
				twinkle(ci, p, 6.0, Color(1, 1, 1, fade))      # the crackle at the end
			else:
				ci.draw_circle(p, 4.4 - 2.0 * b, Color(c2, fade))
				ci.draw_circle(p, 1.6, Color(1, 1, 1, 0.8 * fade))
		if i % 3 == 0:
			for k in 10:
				var a2: float = k * TAU / 10.0
				ci.draw_circle(target + Vector2(cos(a2), sin(a2)) * reach * 0.45 + Vector2(0, 26.0 * b * b), 3.2, Color(1, 1, 1, fade))
