extends RefCounted
# Cruise Shipulator - the Shipping Gazette's stars.
#
# The Gazette rates the ship from one star to five on the mean rating of her last three
# cruises. The fourth star also wants somewhere to be pampered and very few furious; the
# fifth wants the lot, and nothing out of order when the gangway goes down. Fares rise for
# each star past three. The game (game.gd) hands in each cruise as it ends; the thresholds,
# the judging, the words and the little row of stars in the top bar live here.
# Off under --autotest unless --stars is given, so the saved test runs still match.

const Engineering = preload("res://scripts/engineering.gd")
const UITheme = preload("res://scripts/ui_theme.gd")

const RATE := [60.0, 75.0, 80.0, 88.0]      # the mean rating the second, third, fourth and fifth star want (the third was 70 until QA measured it: a plain 40 beds had it two times in three)
const OVER := 3                 # cruises the mean is taken over
const TOP := 5
const FARE_PER_STAR := 0.03     # what each star past the third adds to the fare
const FARE_FROM := 3
const FURIOUS_MAX := 0.05       # four stars and five: no more than this share of the last three cruises' passengers furious
const WORDS := ["no stars", "one star", "two stars", "three stars", "four stars", "five stars"]
const NTH := ["", "first", "second", "third", "fourth", "fifth"]

var on := true
var stars := 1                  # as last printed: it changes when a cruise ends, not when a room is built
var history: Array = []         # the last three cruises, oldest first: {r: rating, n: passengers, f: furious, b: rooms out of order at the gangway}
var moved := 0                  # what the last cruise did: a star gained (1), lost (-1) or neither


func setup(args: PackedStringArray, autotest: bool) -> void:
	on = not autotest or args.has("--stars")
	for a in args:
		if a.begins_with("--stars="):      # --stars=4: the test ship starts with four, as if three cruises had earned them
			on = true
			grant(int(a.get_slice("=", 1)))


func grant(n: int) -> void:
	# Tests and pictures: the stars, and three cruises behind them that would have earned them.
	stars = clampi(n, 1, TOP)
	history = []
	for i in OVER:
		history.append({"r": (float(RATE[stars - 2]) + 2.0) if stars > 1 else 55.0, "n": 100, "f": 0 if stars > 3 else 7, "b": 0})


# ---------------------------------------------------------------- the judging
func mean() -> float:
	if history.is_empty():
		return 0.0
	var sum := 0.0
	for h in history:
		sum += float(h["r"])
	return sum / history.size()


func furious_in_100() -> float:
	var n := 0
	var f := 0
	for h in history:
		n += int(h["n"])
		f += int(h["f"])
	return 100.0 * f / maxf(1.0, n)


func wanting(g, level: int) -> Array:
	# What stands between the ship and this star, as words. Empty when she has earned it.
	var out: Array = []
	if level < 2 or level > TOP:
		return out
	var need: float = float(RATE[level - 2])
	if history.is_empty():
		out.append("a cruise rated %d%% or better" % int(need))
	elif mean() < need:
		out.append("%d%% or better over her last %s (now %d%%)" % [int(need), "cruise" if history.size() == 1 else ("two cruises" if history.size() == 2 else "three cruises"), int(mean())])
	if level >= 4:
		var spa: bool = g.count_rooms("spa") > 0
		var table: bool = g.count_rooms("table") > 0
		if level == 4 and not spa and not table:
			out.append("a Spa or a Captain's Table")
		if level == TOP:
			if not spa:
				out.append("a Spa")
			if not table:
				out.append("a Captain's Table")
			if g.count_rooms("suite") == 0:
				out.append("a Suite")
		if furious_in_100() > 100.0 * FURIOUS_MAX:
			out.append("no more than 5 in 100 furious (now %d)" % ceili(furious_in_100()))
		if level == TOP and not history.is_empty() and int(history[-1]["b"]) > 0:
			out.append("nothing out of order at the gangway")
	return out


static func listed(bits: Array) -> String:
	if bits.size() <= 1:
		return "" if bits.is_empty() else str(bits[0])
	return ", ".join(PackedStringArray(bits.slice(0, bits.size() - 1))) + " and " + str(bits[-1])


func rate(g) -> int:
	# The stars she has earned as she stands: each star wants everything the one below it did.
	var n := 1
	for level in range(2, TOP + 1):
		if not wanting(g, level).is_empty():
			break
		n = level
	return n


func record(g) -> void:
	# A cruise has ended: the Gazette's correspondent goes down the gangway with everybody else.
	if not on:
		return
	history.append({"r": g.rating, "n": g.v_n, "f": g.v_furious, "b": Engineering.count_broken(g.rooms) if g.wear_on else 0})
	while history.size() > OVER:
		history.pop_front()
	var was: int = stars
	stars = mini(rate(g), was + 1)      # given out one at a time, however good the cruise; taken away as fast as they are lost
	moved = signi(stars - was)


# ---------------------------------------------------------------- what the stars do
func fare_mult() -> float:
	return 1.0 + FARE_PER_STAR * maxi(0, stars - FARE_FROM) if on else 1.0


func header_stars(plain: int) -> int:
	# The row of stars at the head of the cruise report: the Gazette's, when it is printing.
	return stars if on else plain


func stats() -> Dictionary:
	return {"stars": stars if on else 0}


# ---------------------------------------------------------------- words
func name_of(n: int) -> String:
	return str(WORDS[clampi(n, 0, TOP)])


func next_wants(g) -> String:
	if stars >= TOP:
		return "Next star wants: nothing. The Gazette has run out of stars, and has written to the printers."
	var bits: Array = wanting(g, stars + 1)
	if bits.is_empty():      # earned already: the Gazette gives them out one cruise at a time
		return "Next star wants: one more cruise like her last. The Gazette gives them out one at a time."
	return "Next star wants: %s." % listed(bits)


func fare_words() -> String:
	return "" if stars <= FARE_FROM else " Fares are up %d%% on the strength of it." % roundi(100.0 * (fare_mult() - 1.0))


func at_risk(g) -> String:
	# The stars are printed when a cruise ends. If something they were given for has gone since (a Spa pulled down in port),
	# say so before the next cruise does. "" while she still deserves what she has.
	var now: int = rate(g)
	if not on or now >= stars:
		return ""
	return "As she stands she will be down to %s after the next cruise: the %s wants %s." % [name_of(now), NTH[now + 1], listed(wanting(g, now + 1))]


static func wrapped(text: String, width: int = 72) -> String:
	# The engine's tooltip does not wrap, and the fifth star can want a great deal: break the line between words.
	var out := ""
	var line := ""
	for word in text.split(" "):
		if line != "" and line.length() + 1 + word.length() > width:
			out += line + "\n"
			line = word
		else:
			line = word if line == "" else line + " " + word
	return out + line


func tip(g) -> String:
	var risk: String = at_risk(g)
	return "%s\n%s%s" % [wrapped("The Shipping Gazette gives her %s.%s" % [name_of(stars), fare_words()]), wrapped(next_wants(g)), "" if risk == "" else "\n" + wrapped(risk)]


func report_line(g) -> String:
	# One paragraph for the cruise report, and a short one: the sheet is only so tall. What the Gazette printed, then what it wants for the next star.
	if not on:
		return ""
	var t: String = "Shipping Gazette: %s" % name_of(stars)
	if moved > 0:
		t += ", the %s new" % NTH[stars]
	elif moved < 0:
		t += ", one fewer than before"
	if stars > FARE_FROM:
		t += "; fares up %d%%" % roundi(100.0 * (fare_mult() - 1.0))
	return "%s. %s\n" % [t, next_wants(g)]


func summary(g) -> String:
	# For the test log.
	return "STARS: %d (mean %.1f%% over %d, %.1f in 100 furious, %d out of order, fares x%.2f). %s" % [stars, mean(), history.size(), furious_in_100(), int(history[-1]["b"]) if not history.is_empty() else 0, fare_mult(), next_wants(g)]


# ---------------------------------------------------------------- save / load
func save_state() -> Dictionary:
	return {"stars": stars, "history": history.duplicate(true)}


func load_state(d: Dictionary) -> void:
	# A save from before the Gazette took an interest has one star and no cruises on file.
	stars = 1
	history = []
	moved = 0
	var n = d.get("stars")
	if n is float or n is int:
		stars = clampi(int(n), 1, TOP)
	var list = d.get("history")
	if list is Array:
		for h in list:
			if h is Dictionary and (h.get("r") is float or h.get("r") is int):
				history.append({"r": clampf(float(h["r"]), 0.0, 100.0), "n": maxi(0, int(num(h, "n"))), "f": maxi(0, int(num(h, "f"))), "b": maxi(0, int(num(h, "b")))})
		while history.size() > OVER:
			history.pop_front()


static func num(d: Dictionary, key: String) -> float:
	var v = d.get(key)
	return float(v) if (v is float or v is int) else 0.0


# ---------------------------------------------------------------- the row of stars in the top bar
static func star_points(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 10:
		var a: float = -PI / 2.0 + k * TAU / 10.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if k % 2 == 0 else r * 0.46))
	return pts


static func draw_stars(ci: CanvasItem, at: Vector2, n: int, r: float, pitch: float, ink: Color = UITheme.INK) -> void:
	# Five stars in a row from `at` (the centre of the first): n of them brass, the rest hollow.
	for s in TOP:
		var pts: PackedVector2Array = star_points(at + Vector2(s * pitch, 0), r)
		ci.draw_colored_polygon(pts, UITheme.BRASS if s < n else Color(UITheme.DEEP, 0.9))
		pts.append(pts[0])
		ci.draw_polyline(pts, ink if s < n else UITheme.BTN_EDGE, 1.0, true)


class Badge extends Control:
	# Five small stars between the status line and the weather glass. Rest the pointer on them for the next star.
	var g
	var shown := -1

	func setup(game) -> void:
		g = game
		position = Vector2(752, 4)
		size = Vector2(72, 32)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _process(_delta: float) -> void:
		if g == null:
			return
		visible = g.gazette.on
		if not visible:
			return
		tooltip_text = g.gazette.tip(g)
		if shown != g.gazette.stars:
			shown = g.gazette.stars
			queue_redraw()

	func _draw() -> void:
		if g != null:
			g.gazette.draw_stars(self, Vector2(8, 16), g.gazette.stars, 6.5, 14.0)


func badge(game, bar: Control) -> Control:
	var b := Badge.new()
	bar.add_child(b)
	b.setup(game)
	return b
