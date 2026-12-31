extends Control
# Cruise Shipulator - voyage planner overlay.
# A full-screen sea chart (left) and an info panel (right), all built in code.
# The planner never touches money: it emits unlock_requested and the game decides,
# then calls set_unlocked() to refresh the view.

const Hulls = preload("res://scripts/hulls.gd")
const Ports = preload("res://scripts/ports.gd")

const UITheme = preload("res://scripts/ui_theme.gd")

signal itinerary_confirmed(stops: Array)
signal unlock_requested(port_id: String, cost: float)
signal cancelled

const SCREEN := Vector2(1280, 764)
const MAP := Rect2(8, 44, 852, 712)        # where the chart is drawn
const PANEL := Rect2(868, 8, 404, 748)     # the side panel
const HIT_RADIUS := 17.0                   # how close a click must be to a port dot

const C_BACK := Color("081522")               # round the chart: covers the whole game
const C_SEA_NORTH := Color("185a7a")          # the chart shades from cold water...
const C_SEA_SOUTH := Color("1f84a0")          # ...to warm
const C_SEA_LINE := Color(1, 1, 1, 0.06)
const C_RHUMB := Color(0.96, 0.93, 0.82, 0.07)
const C_SHALLOW := Color(0.56, 0.83, 0.91, 0.16)
const C_WAVE := Color(0.96, 0.93, 0.82, 0.22)
const C_LAND_EDGE := Color(0.04, 0.10, 0.16, 0.55)
const C_OUTLINE := Color(0.04, 0.10, 0.16, 0.9)
const C_SERPENT := Color(0.16, 0.62, 0.56, 0.75)
const C_ROSE_DARK := Color("a87f2e")
const C_ROUTE := UITheme.BRASS
const C_RETURN := Color(0.96, 0.93, 0.82, 0.75)
const C_GOOD := UITheme.TEAL_LT
const ROSE_POS := Vector2(0.525, 0.895)       # the compass rose (normalised), in open water
const ROSE_R := 40.0
const SERPENT_POS := Vector2(0.455, 0.325)
const C_BAD := UITheme.CORAL_LT
const C_DIM := UITheme.MUTED

# Land colours per region: [fill, shore].
const LAND := {
	"tropics": [Color("5fae5a"), Color("f0dfa0")],
	"ruins": [Color("d3b47c"), Color("eedcab")],
	"fjords": [Color("cfdfe8"), Color("93adbc")],
}
# Blobby coastlines in normalised map space. Ports sit on the edges of these.
const FJORD_COAST := [Vector2(0.03, 0.0), Vector2(0.06, 0.20), Vector2(0.11, 0.31), Vector2(0.165, 0.275),
	Vector2(0.20, 0.13), Vector2(0.25, 0.21), Vector2(0.30, 0.165), Vector2(0.35, 0.05), Vector2(0.40, 0.13),
	Vector2(0.45, 0.095), Vector2(0.50, 0.04), Vector2(0.54, 0.19), Vector2(0.585, 0.195), Vector2(0.64, 0.08),
	Vector2(0.70, 0.0)]
const RUINS_COAST := [Vector2(1.0, 0.31), Vector2(0.88, 0.34), Vector2(0.81, 0.415), Vector2(0.71, 0.43),
	Vector2(0.625, 0.485), Vector2(0.60, 0.56), Vector2(0.68, 0.585), Vector2(0.745, 0.605), Vector2(0.71, 0.68),
	Vector2(0.685, 0.735), Vector2(0.73, 0.83), Vector2(0.85, 0.87), Vector2(1.0, 0.82)]
# Tropical islands: [centre (normalised), radius in pixels].
const ISLANDS := [
	[Vector2(0.125, 0.665), 42.0], [Vector2(0.095, 0.70), 26.0],      # Port Sunburn
	[Vector2(0.305, 0.865), 30.0], [Vector2(0.335, 0.845), 18.0],     # Flip-Flop Cay
	[Vector2(0.335, 0.585), 36.0], [Vector2(0.37, 0.615), 20.0],      # Sangria Sands
	[Vector2(0.065, 0.895), 26.0],                                    # Lilo Lagoon
	[Vector2(0.20, 0.93), 10.0], [Vector2(0.42, 0.74), 9.0], [Vector2(0.03, 0.57), 12.0],
]
# Where each region's name is written on the chart (normalised).
const REGION_LABEL_POS := {"tropics": Vector2(0.13, 0.52), "ruins": Vector2(0.80, 0.93), "fjords": Vector2(0.76, 0.15)}
# Ports whose name is written above the dot instead of underneath (to keep clear of routes and coasts).
const LABEL_ABOVE := ["sangria_sands", "crumblios"]

var font: Font
var money := 0.0
var beds := 0                  # the ship's size as a port sees it: the people she can carry (the smaller of beds and lifeboat seats)
var reach := 0                 # how much too big for a port she may be and still call, by tender. Set by the game before open()
var ship_text := ""            # the header's words for the ship, when the game has better ones than a bare number
var reputation := 0.0
var unlocked: Array = []
var stops: Array = []          # the route being planned: port ids, home excluded
var selected := ""             # port whose details the panel shows
var hovered := ""
var fee_mult := 1.0            # Harbour Pilot discount, set by the game before open()
var hull := ""                 # and what she is: some hulls berth free in one region, or are not wanted in another (scripts/hulls.gd)

# Chart ornaments (pixel positions), scattered once by _make_decor().
var waves: Array = []
var peaks: Array = []
var pillars: Array = []
var palms: Array = []
var sb_plaque: StyleBoxFlat
var sb_badge: StyleBoxFlat

var lbl_port: Label
var lbl_port_status: Label
var lbl_port_desc: Label
var lbl_port_stats: Label
var lbl_excursions: Label
var lbl_hull: Label              # what this hull makes of the port, if anything
var btn_unlock: Button
var lbl_days: Label
var lbl_totals: Label
var lbl_problem: Label
var btn_undo: Button
var btn_clear: Button
var btn_sail: Button


func _init() -> void:
	font = ThemeDB.fallback_font
	position = Vector2.ZERO
	size = SCREEN
	mouse_filter = Control.MOUSE_FILTER_STOP     # swallow every click while open
	theme = UITheme.build()
	visible = false
	sb_plaque = UITheme.box(Color(UITheme.DEEP, 0.88), UITheme.BRASS, 1, 6)
	sb_badge = UITheme.box(UITheme.BRASS, UITheme.INK, 1, 8)
	_make_decor()
	_build_panel()


# ---------------------------------------------------------------- public API
func open(p_money: float, p_unlocked: Array, p_beds: int, p_reputation: float, current_stops: Array) -> void:
	money = p_money
	unlocked = p_unlocked.duplicate()
	beds = p_beds
	reputation = p_reputation
	stops = current_stops.duplicate()
	selected = str(stops.back()) if not stops.is_empty() else Ports.HOME
	hovered = ""
	visible = true
	_refresh()


func close() -> void:
	visible = false


# Call after handling unlock_requested (whether or not the purchase went through).
func set_unlocked(p_unlocked: Array, p_money: float) -> void:
	unlocked = p_unlocked.duplicate()
	money = p_money
	_refresh()


# The route as currently drawn (a copy).
func get_stops() -> Array:
	return stops.duplicate()


# Show a port's details in the side panel (also handy for tests and tutorials).
func select_port(id: String) -> void:
	if not Ports.get_port(id).is_empty():
		selected = id
		_refresh()


# ---------------------------------------------------------------- panel
func _label(parent: Control, pos: Vector2, sz: Vector2, font_size: int, color: Color = UITheme.CREAM) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = sz
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, pos: Vector2, sz: Vector2, handler: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = sz
	b.add_theme_font_size_override("font_size", 13)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(handler)
	parent.add_child(b)
	return b


func _build_panel() -> void:
	var panel := Panel.new()
	panel.position = PANEL.position
	panel.size = PANEL.size
	add_child(panel)
	var w := PANEL.size.x - 28.0
	lbl_port = _label(panel, Vector2(14, 10), Vector2(w, 28), 20, UITheme.BRASS)
	UITheme.heading(lbl_port, 20)
	lbl_port_status = _label(panel, Vector2(14, 40), Vector2(w, 18), 12, C_DIM)
	lbl_hull = _label(panel, Vector2(w - 176.0, 6), Vector2(190, 36), 12, UITheme.BRASS)
	lbl_hull.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_port_desc = _label(panel, Vector2(14, 62), Vector2(w, 38), 12)
	lbl_port_stats = _label(panel, Vector2(14, 104), Vector2(w, 36), 12, C_GOOD)      # two lines: the fee and appeal, then how big a ship it takes and how this one gets in
	lbl_excursions = _label(panel, Vector2(14, 142), Vector2(w, 124), 12)
	btn_unlock = _button(panel, "", Vector2(14, 268), Vector2(w, 30), _on_unlock)

	var rule := ColorRect.new()
	rule.position = Vector2(14, 303)
	rule.size = Vector2(w, 1)
	rule.color = Color(UITheme.BRASS, 0.55)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(rule)
	var head := _label(panel, Vector2(14, 308), Vector2(w, 22), 15, UITheme.BRASS)
	UITheme.heading(head, 15)
	head.text = "ITINERARY"
	lbl_days = _label(panel, Vector2(14, 332), Vector2(w, 174), 12)
	lbl_totals = _label(panel, Vector2(14, 508), Vector2(w, 54), 12, C_GOOD)
	lbl_problem = _label(panel, Vector2(14, 564), Vector2(w, 38), 12, C_BAD)
	btn_undo = _button(panel, "Undo last stop", Vector2(14, 608), Vector2(w / 2.0 - 4.0, 30), _on_undo)
	btn_clear = _button(panel, "Clear route", Vector2(14 + w / 2.0 + 4.0, 608), Vector2(w / 2.0 - 4.0, 30), _on_clear)
	btn_sail = _button(panel, "Use this itinerary", Vector2(14, 646), Vector2(w, 42), _on_sail)
	btn_sail.add_theme_font_size_override("font_size", 16)
	UITheme.primary(btn_sail)
	UITheme.quiet(_button(panel, "Cancel", Vector2(14, 696), Vector2(w, 30), _on_cancel))


func _money(v: float) -> String:
	# 12345.0 -> "$12,345"
	var s := str(int(round(absf(v))))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-$" if v < 0.0 else "$") + s + out


func _refresh() -> void:
	# ---- port details: whatever the mouse is over, else the last port clicked
	var shown := hovered if hovered != "" else selected
	var p: Dictionary = Ports.get_port(shown)
	if p.is_empty():
		p = Ports.get_port(Ports.HOME)
		shown = Ports.HOME
	var is_unlocked := unlocked.has(shown)
	var unlock_cost: float = p["unlock"]
	var max_beds: int = p["max_beds"]
	var way: String = Ports.access(shown, beds, reach)      # berth, tender, or not at all
	var fee: float = Ports.berth_fee(shown, beds, reach, str(Hulls.find(hull)["free_region"])) * fee_mult
	lbl_port.text = p["name"]
	var status := "Home port" if shown == Ports.HOME else ("Open to you" if is_unlocked else "LOCKED - berthing rights %s" % _money(unlock_cost))
	lbl_port_status.text = "%s  -  %s" % [Ports.REGION_NAMES[p["region"]], status]
	lbl_hull.text = Hulls.port_note(hull, str(p["region"])) if shown != Ports.HOME else ""      # beside the port's name: the rest of the sheet is spoken for
	lbl_port_desc.text = str(p["desc"])
	var fits := "Takes any ship." if max_beds >= 999 else "Takes ships up to %d. Yours carries %d%s" % [max_beds, beds, ": too big." if way == "" else (": by tender." if way == "tender" else ".")]
	lbl_port_stats.text = "Berth fee %s%s   Appeal %d/10\n%s" % [_money(fee), " (double, by tender)" if way == "tender" else "", int(p["appeal"]), fits]
	lbl_port_stats.add_theme_color_override("font_color", C_BAD if way == "" else (UITheme.BRASS if way == "tender" else C_GOOD))
	var ex_text := "Excursions by tender, a quarter fewer seats (ticket / cost):\n" if way == "tender" else "Excursions (ticket / your cost per head):\n"
	var excs: Array = p["excursions"]
	for e in excs:
		var ex: Dictionary = e
		var price: float = ex["price"]
		var cost: float = ex["cost"]
		var risk: float = ex["risk"]
		var dur: float = ex["duration"]
		ex_text += "%s\n     %s / %s, %d seats, fun %d/10, risk %d%%, %d%% of day\n" % [
			ex["name"], _money(price), _money(cost), int(floor(float(ex["capacity"]) * (Ports.TENDER_SEATS if way == "tender" else 1.0))), int(ex["appeal"]),
			int(round(risk * 100.0)), int(round(dur * 100.0))]
	lbl_excursions.text = ex_text
	# The unlock button belongs to the clicked port, not the hovered one, so it cannot
	# change under the mouse on the way to pressing it.
	var sp: Dictionary = Ports.get_port(selected)
	btn_unlock.visible = not sp.is_empty() and not unlocked.has(selected) and shown == selected
	if btn_unlock.visible:
		var sc: float = sp["unlock"]
		btn_unlock.disabled = money < sc
		btn_unlock.text = "Unlock %s for %s" % [sp["name"], _money(sc)] if money >= sc \
			else "Unlock for %s (you have %s)" % [_money(sc), _money(money)]

	# ---- the route
	var days: Array = Ports.plan_days(stops)
	var text := ""
	var port_days := 0
	for i in days.size():
		var d: Dictionary = days[i]
		var what := "At sea"
		if d["type"] == "port":
			var dp: Dictionary = Ports.get_port(d["port"])
			what = str(dp["name"]) + {"berth": "", "tender": "  (by tender)", "": "  (TOO SMALL)"}[Ports.access(str(d["port"]), beds, reach)]
			port_days += 1
		elif i == days.size() - 1:
			what = "At sea, home by morning"
		text += "Day %d:  %s\n" % [i + 1, what]
	if stops.is_empty():
		text += "\nA cruise to nowhere. Click a port on the chart\nto give the brochure something to say."
	lbl_days.text = text
	var mult: float = Ports.suggested_ticket_multiplier(stops)
	lbl_totals.text = "%d days (%d in port, %d at sea)   Berth fees %s\nBrochure appeal %d/100\nSuggested ticket price x%.2f" % [
		days.size(), port_days, days.size() - port_days, _money(Ports.itinerary_fees(stops, beds, reach, str(Hulls.find(hull)["free_region"])) * fee_mult),
		int(round(Ports.itinerary_appeal(stops))), mult]
	var problem: String = Ports.validate(stops, unlocked, beds, reach)
	lbl_problem.text = problem
	btn_sail.disabled = problem != ""
	btn_undo.disabled = stops.is_empty()
	btn_clear.disabled = stops.is_empty()
	queue_redraw()


# ---------------------------------------------------------------- buttons
func _on_unlock() -> void:
	var p: Dictionary = Ports.get_port(selected)
	if p.is_empty() or unlocked.has(selected):
		return
	var cost: float = p["unlock"]
	unlock_requested.emit(selected, cost)


func _on_undo() -> void:
	if not stops.is_empty():
		stops.pop_back()
		_refresh()


func _on_clear() -> void:
	stops.clear()
	_refresh()


func _on_sail() -> void:
	if Ports.validate(stops, unlocked, beds, reach) == "":
		itinerary_confirmed.emit(stops.duplicate())


func _on_cancel() -> void:
	cancelled.emit()


# ---------------------------------------------------------------- mouse on the chart
func _to_px(norm: Vector2) -> Vector2:
	return MAP.position + norm * MAP.size


func _port_px(id: String) -> Vector2:
	var p: Dictionary = Ports.get_port(id)
	var pos: Vector2 = p["pos"]
	return _to_px(pos)


func _port_at(at: Vector2) -> String:
	var best := ""
	var best_d := HIT_RADIUS
	for id in Ports.ids():
		var d: float = _port_px(id).distance_to(at)
		if d <= best_d:
			best_d = d
			best = id
	return best


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var h := _port_at(e.position)
		if h != hovered:
			hovered = h
			_refresh()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var id := _port_at(e.position)
		if id != "":
			_click_port(id)
	accept_event()


func _click_port(id: String) -> void:
	selected = id
	if id != Ports.HOME and unlocked.has(id):
		if not stops.is_empty() and stops.back() == id:
			stops.pop_back()         # clicking the last stop again takes it off
		else:
			stops.append(id)
	_refresh()


# ---------------------------------------------------------------- drawing
func _text(at: Vector2, s: String, font_size: int, color: Color, centred: bool = true) -> void:
	# Outlined text so labels stay readable over land, sea and route lines.
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := at - Vector2(w / 2.0, 0) if centred else at
	draw_string_outline(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, C_OUTLINE)
	draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _coast_px(points: Array) -> PackedVector2Array:
	var px := PackedVector2Array()
	for v in points:
		var n: Vector2 = v
		px.append(_to_px(n))
	return px


# The pale shallows round a coast: drawn for every piece of land before any land is filled.
func _shallows(points: Array) -> void:
	var px := _coast_px(points)
	px.append(px[0])
	draw_polyline(px, C_SHALLOW, 34.0, true)
	draw_polyline(px, C_SHALLOW, 18.0, true)


func _coast(points: Array, region: String) -> void:
	var px := _coast_px(points)
	var cols: Array = LAND[region]
	var fill: Color = cols[0]
	var shore: Color = cols[1]
	var ring := px.duplicate()
	ring.append(px[0])
	draw_polyline(ring, C_LAND_EDGE, 8.0, true)
	draw_colored_polygon(px, fill)
	draw_polyline(ring, shore, 5.0, true)


# Scatter the chart's ornaments once, from a private generator with a fixed seed, so the
# chart looks the same every time and the game's own random numbers are left alone.
func _make_decor() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261227
	var fjord := _coast_px(FJORD_COAST)
	var ruins := _coast_px(RUINS_COAST)
	var port_px: Array = []
	for id in Ports.ids():
		port_px.append(_port_px(id))
	var rose := _to_px(ROSE_POS)
	# Little waves on open water.
	var tries := 0
	while waves.size() < 46 and tries < 2000:
		tries += 1
		var p := Vector2(rng.randf_range(MAP.position.x + 24.0, MAP.end.x - 24.0), rng.randf_range(MAP.position.y + 24.0, MAP.end.y - 20.0))
		if _near_land(p, fjord, ruins, 26.0) or _near_any(p, port_px, 46.0) or _near_any(p, waves, 62.0):
			continue
		if p.distance_to(rose) < ROSE_R + 30.0 or (p.x > MAP.end.x - 270.0 and p.y < MAP.position.y + 60.0):
			continue
		waves.append(p)
	# Snowy peaks on the Chilly Bits.
	tries = 0
	while peaks.size() < 16 and tries < 2000:
		tries += 1
		var p := Vector2(rng.randf_range(MAP.position.x + 30.0, MAP.position.x + MAP.size.x * 0.7), rng.randf_range(MAP.position.y + 16.0, MAP.position.y + MAP.size.y * 0.28))
		if not _well_inside(p, fjord, 16.0) or _by_label(p, port_px) or _near_any(p, peaks, 34.0):
			continue
		peaks.append(p)
	# Fallen columns on the Crumbling Coast.
	tries = 0
	while pillars.size() < 14 and tries < 2000:
		tries += 1
		var p := Vector2(rng.randf_range(MAP.position.x + MAP.size.x * 0.6, MAP.end.x - 16.0), rng.randf_range(MAP.position.y + MAP.size.y * 0.32, MAP.position.y + MAP.size.y * 0.86))
		if not _well_inside(p, ruins, 16.0) or _by_label(p, port_px) or _near_any(p, pillars, 44.0):
			continue
		pillars.append(p)
	# A palm or two on the bigger islands.
	for isl in ISLANDS:
		var c: Vector2 = isl[0]
		var r: float = isl[1]
		if r < 24.0:
			continue
		var n := 2 if r >= 36.0 else 1
		tries = 0
		var made := 0
		while made < n and tries < 200:
			tries += 1
			var p := _to_px(c) + Vector2(rng.randf_range(-r, r), rng.randf_range(-r, r)) * 0.55
			if _by_label(p, port_px) or _near_any(p, palms, 22.0):
				continue
			palms.append(p)
			made += 1


# Would an ornament at p sit under a port, its name or its price?
func _by_label(p: Vector2, ports: Array) -> bool:
	for o in ports:
		var q: Vector2 = o
		if absf(p.x - q.x) < 72.0 and p.y - q.y > -50.0 and p.y - q.y < 56.0:
			return true
	return false


func _near_any(p: Vector2, others: Array, dist: float) -> bool:
	for o in others:
		var q: Vector2 = o
		if p.distance_to(q) < dist:
			return true
	return false


func _well_inside(p: Vector2, poly: PackedVector2Array, margin: float) -> bool:
	for off in [Vector2.ZERO, Vector2(margin, 0), Vector2(-margin, 0), Vector2(0, margin), Vector2(0, -margin)]:
		var o: Vector2 = off
		if not Geometry2D.is_point_in_polygon(p + o, poly):
			return false
	return true


func _near_land(p: Vector2, fjord: PackedVector2Array, ruins: PackedVector2Array, margin: float) -> bool:
	for off in [Vector2.ZERO, Vector2(margin, 0), Vector2(-margin, 0), Vector2(0, margin), Vector2(0, -margin)]:
		var o: Vector2 = off
		if Geometry2D.is_point_in_polygon(p + o, fjord) or Geometry2D.is_point_in_polygon(p + o, ruins):
			return true
	for isl in ISLANDS:
		var c: Vector2 = isl[0]
		var r: float = isl[1]
		if p.distance_to(_to_px(c)) < r + margin:
			return true
	return false


# Draw the part of the line a-b that lies inside the chart.
func _line_in_map(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	var p := [-d.x, d.x, -d.y, d.y]
	var q := [a.x - MAP.position.x, MAP.end.x - a.x, a.y - MAP.position.y, MAP.end.y - a.y]
	for i in 4:
		var pi: float = p[i]
		var qi: float = q[i]
		if is_zero_approx(pi):
			if qi < 0.0:
				return
			continue
		var r := qi / pi
		if pi < 0.0:
			t0 = maxf(t0, r)
		else:
			t1 = minf(t1, r)
	if t0 < t1:
		draw_line(a + d * t0, a + d * t1, color, width, true)


func _draw_rose(c: Vector2, r: float) -> void:
	draw_circle(c, r * 0.78, Color(UITheme.DEEP, 0.35))
	draw_arc(c, r * 0.78, 0.0, TAU, 48, Color(UITheme.BRASS, 0.9), 1.5, true)
	draw_arc(c, r * 0.62, 0.0, TAU, 40, Color(UITheme.CREAM, 0.5), 1.0, true)
	for k in 16:
		var a := TAU * float(k) / 16.0
		var dir := Vector2.UP.rotated(a)
		draw_line(c + dir * r * 0.62, c + dir * r * 0.78, Color(UITheme.CREAM, 0.6), 1.0, true)
	for pass_i in 2:
		# The four in-between points first, then the four big ones on top.
		var length := r * 0.6 if pass_i == 0 else r
		var half := r * 0.16 if pass_i == 0 else r * 0.2
		for k in 4:
			var dir := Vector2.UP.rotated(TAU * float(k) / 4.0 + (PI / 4.0 if pass_i == 0 else 0.0))
			var tip := c + dir * length
			draw_colored_polygon(PackedVector2Array([c, c + dir.rotated(PI / 4.0) * half, tip]), UITheme.CREAM)
			draw_colored_polygon(PackedVector2Array([c, c + dir.rotated(-PI / 4.0) * half, tip]), C_ROSE_DARK)
			draw_polyline(PackedVector2Array([c + dir.rotated(PI / 4.0) * half, tip, c + dir.rotated(-PI / 4.0) * half]), UITheme.INK, 1.0, true)
	draw_circle(c, 2.5, UITheme.INK)
	_text(c + Vector2(0, -r - 5.0), "N", 14, UITheme.BRASS)


func _draw_decor() -> void:
	for w in waves:
		var p: Vector2 = w
		var pts := PackedVector2Array()
		for k in 9:
			pts.append(p + Vector2(float(k) * 2.5 - 10.0, sin(float(k) * PI / 2.0) * 2.2))
		draw_polyline(pts, C_WAVE, 1.3, true)
	for m in peaks:
		var p: Vector2 = m
		draw_colored_polygon(PackedVector2Array([p + Vector2(-9, 6), p + Vector2(0, -8), p + Vector2(9, 6)]), Color("a9c0cd"))
		draw_colored_polygon(PackedVector2Array([p + Vector2(-3.4, -3), p + Vector2(0, -8), p + Vector2(3.4, -3), p + Vector2(1.2, -1.2), p + Vector2(-1, -2.4)]), Color.WHITE)
		draw_polyline(PackedVector2Array([p + Vector2(-9, 6), p + Vector2(0, -8), p + Vector2(9, 6)]), Color("6f8c9c"), 1.3, true)
	for i in pillars.size():
		var p: Vector2 = pillars[i]
		var col := Color("8c6d3f")
		# Two columns and a lintel; every third one has lost its lintel and half a column.
		var broken := i % 3 == 2
		draw_line(p + Vector2(-4, 5), p + Vector2(-4, -5), col, 2.0)
		draw_line(p + Vector2(4, 5), p + Vector2(4, 0 if broken else -5), col, 2.0)
		if not broken:
			draw_line(p + Vector2(-6.5, -6), p + Vector2(6.5, -6), col, 2.0)
		draw_line(p + Vector2(-7, 6), p + Vector2(7, 6), Color(col, 0.6), 1.0)
	for t in palms:
		var p: Vector2 = t
		draw_line(p + Vector2(0, 6), p + Vector2(1.5, -3), Color("7a5a35"), 2.0, true)
		for a in [-2.6, -2.0, -1.1, -0.5]:
			var ang: float = a
			var tip := p + Vector2(1.5, -3) + Vector2(cos(ang), sin(ang)) * 7.5 + Vector2(0, 2.5)
			draw_polyline(PackedVector2Array([p + Vector2(1.5, -3), p + Vector2(1.5, -3) + Vector2(cos(ang), sin(ang)) * 5.0, tip]), Color("2f7d46"), 2.0, true)
	# Something for the cartographer to be proud of.
	var sp := _to_px(SERPENT_POS)
	for k in 3:
		var hc := sp + Vector2(-20.0 + 20.0 * float(k), 0)
		draw_arc(hc, 7.0 - float(k), PI, TAU, 12, C_SERPENT, 3.0, true)
	draw_line(sp + Vector2(-27, 0), sp + Vector2(-30, -9), C_SERPENT, 3.0, true)
	draw_circle(sp + Vector2(-31, -10), 3.0, C_SERPENT)
	draw_string(font, sp + Vector2(-46, 18), "here be buffets", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(UITheme.CREAM, 0.55))


func _draw() -> void:
	# Backdrop: covers the whole game, then the chart itself.
	draw_rect(Rect2(Vector2.ZERO, SCREEN), C_BACK)
	draw_polygon(PackedVector2Array([MAP.position, Vector2(MAP.end.x, MAP.position.y), MAP.end, Vector2(MAP.position.x, MAP.end.y)]),
		PackedColorArray([C_SEA_NORTH, C_SEA_NORTH, C_SEA_SOUTH, C_SEA_SOUTH]))
	var x := MAP.position.x + 71.0
	while x < MAP.end.x:
		draw_line(Vector2(x, MAP.position.y), Vector2(x, MAP.end.y), C_SEA_LINE, 1.0)
		x += 71.0
	var y := MAP.position.y + 71.0
	while y < MAP.end.y:
		draw_line(Vector2(MAP.position.x, y), Vector2(MAP.end.x, y), C_SEA_LINE, 1.0)
		y += 71.0
	# Rhumb lines fanning out from the compass rose, as on any chart worth framing.
	var rose := _to_px(ROSE_POS)
	for k in 16:
		var dir := Vector2.UP.rotated(TAU * float(k) / 16.0)
		_line_in_map(rose + dir * ROSE_R, rose + dir * 1400.0, C_RHUMB, 1.0)

	# Shallows, then land.
	_shallows(FJORD_COAST)
	_shallows(RUINS_COAST)
	for isl in ISLANDS:
		var c: Vector2 = isl[0]
		var r: float = isl[1]
		draw_circle(_to_px(c), r + 19.0, C_SHALLOW)
	for isl in ISLANDS:
		var c: Vector2 = isl[0]
		var r: float = isl[1]
		draw_circle(_to_px(c), r + 11.0, C_SHALLOW)
	_coast(FJORD_COAST, "fjords")
	_coast(RUINS_COAST, "ruins")
	var tcols: Array = LAND["tropics"]
	var tfill: Color = tcols[0]
	var tshore: Color = tcols[1]
	for isl in ISLANDS:
		var c: Vector2 = isl[0]
		var r: float = isl[1]
		draw_circle(_to_px(c), r + 6.5, C_LAND_EDGE)
	for isl in ISLANDS:        # all the sand first so overlapping blobs merge into one island
		var c: Vector2 = isl[0]
		var r: float = isl[1]
		draw_circle(_to_px(c), r + 5.0, tshore)
	for isl in ISLANDS:
		var c: Vector2 = isl[0]
		var r: float = isl[1]
		draw_circle(_to_px(c), r, tfill)
	_draw_decor()
	_draw_rose(rose, ROSE_R)
	for region in REGION_LABEL_POS:
		var rp: Vector2 = REGION_LABEL_POS[region]
		var rname: String = Ports.REGION_NAMES[region]
		_text(_to_px(rp), rname.to_upper(), 15, Color(UITheme.CREAM, 0.6))

	# Trim whatever spilled over the edge of the chart, then frame it.
	draw_rect(Rect2(0, 0, SCREEN.x, MAP.position.y), C_BACK)
	draw_rect(Rect2(0, MAP.end.y, SCREEN.x, SCREEN.y - MAP.end.y), C_BACK)
	draw_rect(Rect2(0, 0, MAP.position.x, SCREEN.y), C_BACK)
	draw_rect(Rect2(MAP.end.x, 0, SCREEN.x - MAP.end.x, SCREEN.y), C_BACK)
	var inner := MAP.grow(-6.0)
	draw_rect(inner, Color(UITheme.CREAM, 0.45), false, 1.0)
	var tick := MAP.position.x + 35.5
	while tick < MAP.end.x - 6.0:
		draw_line(Vector2(tick, MAP.position.y), Vector2(tick, inner.position.y), Color(UITheme.CREAM, 0.45), 1.0)
		draw_line(Vector2(tick, inner.end.y), Vector2(tick, MAP.end.y), Color(UITheme.CREAM, 0.45), 1.0)
		tick += 35.5
	tick = MAP.position.y + 35.5
	while tick < MAP.end.y - 6.0:
		draw_line(Vector2(MAP.position.x, tick), Vector2(inner.position.x, tick), Color(UITheme.CREAM, 0.45), 1.0)
		draw_line(Vector2(inner.end.x, tick), Vector2(MAP.end.x, tick), Color(UITheme.CREAM, 0.45), 1.0)
		tick += 35.5
	draw_rect(MAP, UITheme.BRASS, false, 3.0)

	# Header strip.
	draw_rect(Rect2(0, 0, MAP.end.x + 4.0, 38), UITheme.DEEP)
	draw_string(font, Vector2(14, 29), "VOYAGE PLANNER", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0, 0, 0, 0.45))
	draw_string(font, Vector2(14, 27), "VOYAGE PLANNER", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UITheme.BRASS)
	draw_string(font, Vector2(236, 26), "Funds %s    %s    Reputation %d" % [_money(money), ship_text if ship_text != "" else "Ship carries %d" % beds, int(round(reputation))],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UITheme.CREAM)
	# How to use the chart, on a little plaque in the corner.
	var hint_w := font.get_string_size("Click the last stop again to remove it.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var plaque := Rect2(MAP.end.x - hint_w - 30.0, MAP.position.y + 12.0, hint_w + 18.0, 42.0)
	draw_style_box(sb_plaque, plaque)
	draw_string(font, plaque.position + Vector2(9, 17), "Click a port to add it to the route.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UITheme.CREAM)
	draw_string(font, plaque.position + Vector2(9, 34), "Click the last stop again to remove it.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_DIM)

	_draw_route()
	_draw_ports()


func _dashes(a: Vector2, b: Vector2, col: Color) -> void:
	draw_dashed_line(a, b, C_OUTLINE, 6.0, 9.0)
	draw_dashed_line(a, b, col, 3.0, 9.0)


func _draw_route() -> void:
	# Home -> each stop -> home, dashed, with one dot per sea day on every leg.
	if stops.is_empty():
		return
	var chain: Array = [Ports.HOME]
	chain.append_array(stops)
	chain.append(Ports.HOME)
	for i in chain.size() - 1:
		var a_id: String = chain[i]
		var b_id: String = chain[i + 1]
		if a_id == b_id:
			continue
		var a := _port_px(a_id)
		var b := _port_px(b_id)
		var going_home := i == chain.size() - 2
		# Bow the return leg sideways a little so it does not hide the outbound one.
		var mid := (a + b) / 2.0
		if going_home:
			mid += (b - a).orthogonal().normalized() * 26.0
		var col := C_RETURN if going_home else C_ROUTE
		_dashes(a, mid, col)
		_dashes(mid, b, col)
		var n: int = Ports.sea_days_between(a_id, b_id)
		for k in range(1, n + 1):
			var t := float(k) / float(n + 1)
			# Walk along the two-segment path a -> mid -> b.
			var at := a.lerp(mid, t * 2.0) if t < 0.5 else mid.lerp(b, (t - 0.5) * 2.0)
			draw_circle(at, 6.0, UITheme.INK)
			draw_circle(at, 4.0, UITheme.CREAM)
		# An arrowhead part of the way along, to show which way the ship is going.
		var dir := (mid - a).normalized()
		var tip := a.lerp(mid, 0.5) + dir * 7.0
		var side := dir.orthogonal() * 6.0
		var head := PackedVector2Array([tip, tip - dir * 13.0 + side, tip - dir * 13.0 - side])
		var rim := head.duplicate()
		rim.append(tip)
		draw_colored_polygon(head, col)
		draw_polyline(rim, UITheme.INK, 1.5, true)


func _padlock(at: Vector2) -> void:
	draw_arc(at + Vector2(0, -3), 3.5, PI, TAU, 10, UITheme.CREAM, 2.0, true)
	draw_rect(Rect2(at + Vector2(-5, -3), Vector2(10, 8)), UITheme.CREAM)
	draw_rect(Rect2(at + Vector2(-1, -1), Vector2(2, 4)), UITheme.INK)


func _draw_ports() -> void:
	for id in Ports.ids():
		var p: Dictionary = Ports.get_port(id)
		var at := _port_px(id)
		var open := unlocked.has(id)
		var way: String = Ports.access(id, beds, reach)
		var too_small := way == ""
		if id == hovered or id == selected:
			draw_arc(at, 17.0, 0.0, TAU, 32, UITheme.INK, 4.5, true)
			draw_arc(at, 17.0, 0.0, TAU, 32, Color.WHITE if id == hovered else UITheme.BRASS, 2.5, true)
		draw_circle(at, 12.0, UITheme.INK)
		if id == Ports.HOME:
			# Home: a brass dot with a little flag.
			draw_circle(at, 10.0, UITheme.CREAM)
			draw_circle(at, 7.5, UITheme.BRASS)
			draw_line(at + Vector2(0, 3), at + Vector2(0, -22), UITheme.INK, 4.0)
			draw_line(at + Vector2(0, 3), at + Vector2(0, -22), UITheme.CREAM, 2.0)
			var flag := PackedVector2Array([at + Vector2(1, -22), at + Vector2(14, -17.5), at + Vector2(1, -13)])
			draw_colored_polygon(flag, UITheme.CORAL)
			flag.append(flag[0])
			draw_polyline(flag, UITheme.INK, 1.0, true)
		elif open:
			draw_circle(at, 10.0, UITheme.CREAM)
			draw_circle(at, 7.5, UITheme.CORAL if too_small else (UITheme.BRASS if way == "tender" else UITheme.TEAL))
			draw_circle(at, 2.5, UITheme.CREAM)
			if way == "tender":      # a little boat beside the dot: this one is reached at anchor
				var bt := at + Vector2(-19, 2)
				draw_colored_polygon(PackedVector2Array([bt + Vector2(-6, 0), bt + Vector2(6, 0), bt + Vector2(4, 4), bt + Vector2(-4, 4)]), UITheme.INK)
				draw_colored_polygon(PackedVector2Array([bt + Vector2(-5, 0.5), bt + Vector2(5, 0.5), bt + Vector2(3.4, 3.2), bt + Vector2(-3.4, 3.2)]), UITheme.CREAM)
				draw_line(bt + Vector2(0, 0), bt + Vector2(0, -6), UITheme.INK, 1.5)
				draw_colored_polygon(PackedVector2Array([bt + Vector2(0.8, -6), bt + Vector2(5, -1.5), bt + Vector2(0.8, -1.5)]), UITheme.BRASS)
		else:
			draw_circle(at, 10.0, Color("5d7388"))
			_padlock(at + Vector2(0, 1))
		# Name, plus an optional second line (price / home / too big). Normally underneath
		# the dot; for LABEL_ABOVE ports the pair is stacked above it instead.
		var name_col := UITheme.CREAM if open else Color("c3d0dc")
		var sub := ""
		var sub_col := C_DIM
		if not open:
			var cost: float = p["unlock"]
			sub = _money(cost)
			sub_col = UITheme.BRASS if money >= cost else C_BAD
		elif id == Ports.HOME:
			sub = "(home)"
		elif too_small:
			sub = "too small: takes %d" % int(p["max_beds"])
			sub_col = C_BAD
		elif way == "tender":
			sub = "by tender"
			sub_col = UITheme.BRASS
		if LABEL_ABOVE.has(id):
			_text(at + Vector2(0, -35 if sub != "" else -20), p["name"], 13, name_col)
			if sub != "":
				_text(at + Vector2(0, -20), sub, 12, sub_col)
		else:
			_text(at + Vector2(0, 28), p["name"], 13, name_col)
			if sub != "":
				_text(at + Vector2(0, 43), sub, 12, sub_col)
		# Order badge: which stop number(s) this port is on the route.
		var nums := PackedStringArray()
		for i in stops.size():
			if stops[i] == id:
				nums.append(str(i + 1))
		if not nums.is_empty():
			var badge := ",".join(nums)
			var bw := maxf(18.0, font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10.0)
			var br := Rect2(at + Vector2(15, -9), Vector2(bw, 18))
			draw_style_box(sb_badge, br)
			var tw := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			draw_string(font, br.position + Vector2((bw - tw) / 2.0, 13.5), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UITheme.INK)
