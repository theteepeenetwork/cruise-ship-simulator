extends Control
# Cruise Shipulator - voyage planner overlay.
# A full-screen sea chart (left) and an info panel (right), all built in code.
# The planner never touches money: it emits unlock_requested and the game decides,
# then calls set_unlocked() to refresh the view.

const Ports = preload("res://scripts/ports.gd")

signal itinerary_confirmed(stops: Array)
signal unlock_requested(port_id: String, cost: float)
signal cancelled

const SCREEN := Vector2(1280, 764)
const MAP := Rect2(8, 44, 852, 712)        # where the chart is drawn
const PANEL := Rect2(868, 8, 404, 748)     # the side panel
const HIT_RADIUS := 17.0                   # how close a click must be to a port dot

const C_SEA := Color(0.10, 0.33, 0.50)
const C_SEA_LINE := Color(1, 1, 1, 0.05)
const C_ROUTE := Color(1.0, 0.92, 0.45)
const C_RETURN := Color(1.0, 0.92, 0.45, 0.5)
const C_BAD := Color(1.0, 0.45, 0.4)
const C_DIM := Color(0.75, 0.82, 0.88)

# Land colours per region: [fill, shore].
const LAND := {
	"tropics": [Color(0.36, 0.66, 0.36), Color(0.93, 0.85, 0.58)],
	"ruins": [Color(0.78, 0.66, 0.44), Color(0.90, 0.80, 0.58)],
	"fjords": [Color(0.72, 0.80, 0.85), Color(0.58, 0.68, 0.74)],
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
var beds := 0
var reputation := 0.0
var unlocked: Array = []
var stops: Array = []          # the route being planned: port ids, home excluded
var selected := ""             # port whose details the panel shows
var hovered := ""
var fee_mult := 1.0            # Harbour Pilot discount, set by the game before open()

var lbl_port: Label
var lbl_port_status: Label
var lbl_port_desc: Label
var lbl_port_stats: Label
var lbl_excursions: Label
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
	visible = false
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
func _label(parent: Control, pos: Vector2, sz: Vector2, font_size: int, color: Color = Color.WHITE) -> Label:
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
	lbl_port = _label(panel, Vector2(14, 10), Vector2(w, 28), 20, Color(1.0, 0.9, 0.5))
	lbl_port_status = _label(panel, Vector2(14, 40), Vector2(w, 18), 12, C_DIM)
	lbl_port_desc = _label(panel, Vector2(14, 62), Vector2(w, 38), 12)
	lbl_port_stats = _label(panel, Vector2(14, 104), Vector2(w, 18), 12, Color(0.7, 0.95, 0.75))
	lbl_excursions = _label(panel, Vector2(14, 126), Vector2(w, 124), 12)
	btn_unlock = _button(panel, "", Vector2(14, 256), Vector2(w, 30), _on_unlock)

	var head := _label(panel, Vector2(14, 304), Vector2(w, 22), 15, Color(1.0, 0.9, 0.5))
	head.text = "ITINERARY"
	lbl_days = _label(panel, Vector2(14, 328), Vector2(w, 176), 12)
	lbl_totals = _label(panel, Vector2(14, 508), Vector2(w, 54), 12, Color(0.7, 0.95, 0.75))
	lbl_problem = _label(panel, Vector2(14, 564), Vector2(w, 38), 12, C_BAD)
	btn_undo = _button(panel, "Undo last stop", Vector2(14, 608), Vector2(w / 2.0 - 4.0, 30), _on_undo)
	btn_clear = _button(panel, "Clear route", Vector2(14 + w / 2.0 + 4.0, 608), Vector2(w / 2.0 - 4.0, 30), _on_clear)
	btn_sail = _button(panel, "Use this itinerary", Vector2(14, 646), Vector2(w, 42), _on_sail)
	btn_sail.add_theme_font_size_override("font_size", 16)
	_button(panel, "Cancel", Vector2(14, 696), Vector2(w, 30), _on_cancel)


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
	var fee: float = float(p["fee"]) * fee_mult
	lbl_port.text = p["name"]
	var status := "Home port" if shown == Ports.HOME else ("Open to you" if is_unlocked else "LOCKED - berthing rights %s" % _money(unlock_cost))
	lbl_port_status.text = "%s  -  %s" % [Ports.REGION_NAMES[p["region"]], status]
	lbl_port_desc.text = p["desc"]
	var fits := "any ship" if max_beds >= 999 else "ships up to %d beds" % max_beds
	lbl_port_stats.text = "Berth fee %s   Appeal %d/10   Takes %s" % [_money(fee), int(p["appeal"]), fits]
	lbl_port_stats.add_theme_color_override("font_color", C_BAD if beds > max_beds else Color(0.7, 0.95, 0.75))
	var ex_text := "Excursions (ticket / your cost per head):\n"
	var excs: Array = p["excursions"]
	for e in excs:
		var ex: Dictionary = e
		var price: float = ex["price"]
		var cost: float = ex["cost"]
		var risk: float = ex["risk"]
		var dur: float = ex["duration"]
		ex_text += "%s\n     %s / %s, %d seats, fun %d/10, risk %d%%, %d%% of day\n" % [
			ex["name"], _money(price), _money(cost), int(ex["capacity"]), int(ex["appeal"]),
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
			what = str(dp["name"])
			port_days += 1
		elif i == days.size() - 1:
			what = "At sea, home by morning"
		text += "Day %d:  %s\n" % [i + 1, what]
	if stops.is_empty():
		text += "\nA cruise to nowhere. Click a port on the chart\nto give the brochure something to say."
	lbl_days.text = text
	var mult: float = Ports.suggested_ticket_multiplier(stops)
	lbl_totals.text = "%d days (%d in port, %d at sea)   Berth fees %s\nBrochure appeal %d/100\nSuggested ticket price x%.2f" % [
		days.size(), port_days, days.size() - port_days, _money(Ports.itinerary_fees(stops) * fee_mult),
		int(round(Ports.itinerary_appeal(stops))), mult]
	var problem: String = Ports.validate(stops, unlocked, beds)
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
	if Ports.validate(stops, unlocked, beds) == "":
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
	draw_string_outline(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0.03, 0.10, 0.16, 0.9))
	draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _coast(points: Array, region: String) -> void:
	var px := PackedVector2Array()
	for v in points:
		var n: Vector2 = v
		px.append(_to_px(n))
	var cols: Array = LAND[region]
	var fill: Color = cols[0]
	var shore: Color = cols[1]
	draw_colored_polygon(px, fill)
	px.append(px[0])
	draw_polyline(px, shore, 5.0)


func _draw() -> void:
	# Backdrop: covers the whole game, then the chart itself.
	draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(0.04, 0.09, 0.14))
	draw_rect(MAP, C_SEA)
	var x := MAP.position.x + 71.0
	while x < MAP.end.x:
		draw_line(Vector2(x, MAP.position.y), Vector2(x, MAP.end.y), C_SEA_LINE, 1.0)
		x += 71.0
	var y := MAP.position.y + 71.0
	while y < MAP.end.y:
		draw_line(Vector2(MAP.position.x, y), Vector2(MAP.end.x, y), C_SEA_LINE, 1.0)
		y += 71.0

	# Land.
	_coast(FJORD_COAST, "fjords")
	_coast(RUINS_COAST, "ruins")
	var tcols: Array = LAND["tropics"]
	var tfill: Color = tcols[0]
	var tshore: Color = tcols[1]
	for isl in ISLANDS:        # all the sand first so overlapping blobs merge into one island
		var c: Vector2 = isl[0]
		var r: float = isl[1]
		draw_circle(_to_px(c), r + 5.0, tshore)
	for isl in ISLANDS:
		var c: Vector2 = isl[0]
		var r: float = isl[1]
		draw_circle(_to_px(c), r, tfill)
	for region in REGION_LABEL_POS:
		var rp: Vector2 = REGION_LABEL_POS[region]
		var rname: String = Ports.REGION_NAMES[region]
		_text(_to_px(rp), rname.to_upper(), 15, Color(1, 1, 1, 0.45))
	draw_rect(MAP, Color(0.85, 0.75, 0.5), false, 3.0)

	# Header strip.
	draw_string(font, Vector2(14, 30), "VOYAGE PLANNER", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1.0, 0.9, 0.5))
	draw_string(font, Vector2(236, 29), "Funds %s    Ship: %d beds    Reputation %d" % [_money(money), beds, int(round(reputation))],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	_text(Vector2(MAP.end.x - 10.0 - font.get_string_size("Click a port to add it to the route.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, MAP.position.y + 20.0),
		"Click a port to add it to the route.", 12, C_DIM, false)
	_text(Vector2(MAP.end.x - 10.0 - font.get_string_size("Click the last stop again to remove it.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, MAP.position.y + 37.0),
		"Click the last stop again to remove it.", 12, C_DIM, false)

	_draw_route()
	_draw_ports()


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
		draw_dashed_line(a, mid, col, 3.0, 9.0)
		draw_dashed_line(mid, b, col, 3.0, 9.0)
		var n: int = Ports.sea_days_between(a_id, b_id)
		for k in range(1, n + 1):
			var t := float(k) / float(n + 1)
			# Walk along the two-segment path a -> mid -> b.
			var at := a.lerp(mid, t * 2.0) if t < 0.5 else mid.lerp(b, (t - 0.5) * 2.0)
			draw_circle(at, 6.0, Color(0.03, 0.10, 0.16))
			draw_circle(at, 4.0, Color.WHITE)


func _padlock(at: Vector2) -> void:
	draw_arc(at + Vector2(0, -3), 4.0, PI, TAU, 10, Color(0.95, 0.85, 0.4), 2.0)
	draw_rect(Rect2(at + Vector2(-5.5, -3), Vector2(11, 9)), Color(0.95, 0.85, 0.4))
	draw_rect(Rect2(at + Vector2(-1, 0), Vector2(2, 3)), Color(0.2, 0.2, 0.2))


func _draw_ports() -> void:
	for id in Ports.ids():
		var p: Dictionary = Ports.get_port(id)
		var at := _port_px(id)
		var open := unlocked.has(id)
		var max_beds: int = p["max_beds"]
		var too_small := beds > max_beds
		if id == hovered or id == selected:
			draw_arc(at, 15.0, 0.0, TAU, 28, Color.WHITE if id == hovered else Color(1.0, 0.9, 0.5), 2.0)
		draw_circle(at, 10.0, Color(0.03, 0.10, 0.16))
		if id == Ports.HOME:
			# Home: a gold dot with a little flag.
			draw_circle(at, 8.0, Color(1.0, 0.8, 0.25))
			draw_line(at + Vector2(0, 3), at + Vector2(0, -20), Color.WHITE, 2.0)
			draw_colored_polygon(PackedVector2Array([at + Vector2(1, -20), at + Vector2(13, -16), at + Vector2(1, -12)]), Color(0.9, 0.25, 0.25))
		elif open:
			draw_circle(at, 8.0, Color(0.95, 0.55, 0.3) if too_small else Color(0.35, 0.85, 0.95))
		else:
			draw_circle(at, 8.0, Color(0.45, 0.47, 0.5))
			_padlock(at + Vector2(0, 1))
		# Name, plus an optional second line (price / home / too big). Normally underneath
		# the dot; for LABEL_ABOVE ports the pair is stacked above it instead.
		var name_col := Color.WHITE if open else Color(0.72, 0.74, 0.78)
		var sub := ""
		var sub_col := C_DIM
		if not open:
			var cost: float = p["unlock"]
			sub = _money(cost)
			sub_col = Color(0.95, 0.85, 0.4) if money >= cost else C_BAD
		elif id == Ports.HOME:
			sub = "(home)"
		elif too_small:
			sub = "ship too big"
			sub_col = C_BAD
		if LABEL_ABOVE.has(id):
			_text(at + Vector2(0, -33 if sub != "" else -18), p["name"], 13, name_col)
			if sub != "":
				_text(at + Vector2(0, -18), sub, 12, sub_col)
		else:
			_text(at + Vector2(0, 26), p["name"], 13, name_col)
			if sub != "":
				_text(at + Vector2(0, 41), sub, 12, sub_col)
		# Order badge: which stop number(s) this port is on the route.
		var nums := PackedStringArray()
		for i in stops.size():
			if stops[i] == id:
				nums.append(str(i + 1))
		if not nums.is_empty():
			var badge := ",".join(nums)
			var bw := maxf(18.0, font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 8.0)
			var br := Rect2(at + Vector2(14, -8), Vector2(bw, 16))
			draw_rect(br, C_ROUTE)
			draw_string(font, br.position + Vector2(4, 12.5), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.1, 0.1, 0.1))
