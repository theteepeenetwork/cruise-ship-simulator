extends Control
# Cruise Shipulator - the shore excursion planning overlay.
# One block per port on the itinerary: a row per excursion with an on-sale toggle, three
# price levels, three coaches and what that does to the price, cost, breakdown risk and
# seats, plus a forecast for the port. Built in code.
# The panel edits the Excursions instance directly and never touches money: it emits
# `changed` after every edit and `closed` when the player is done.

const Excursions = preload("res://scripts/excursions.gd")
const Ports = preload("res://scripts/ports.gd")

const UITheme = preload("res://scripts/ui_theme.gd")

signal changed
signal closed

const SCREEN := Vector2(1280, 764)
const HEAD_Y := 82.0                     # column headings
const LIST := Rect2(16, 106, 1248, 570)  # the scrolling list of ports
const FOOT := Rect2(16, 686, 1248, 66)
const PORT_H := 30.0                     # a port's title line
const ROW_H := 30.0
const PORT_GAP := 12.0
const TAKER_SHARE := 0.6                 # share of passengers assumed to fancy a trip (forecast only)
var taker_share := TAKER_SHARE            # the game passes its own estimate from the passenger mix

# Column x positions inside the list.
const X_NAME := 14.0
const X_OFFER := 284.0
const X_LEVEL := 386.0
const LEVEL_W := 78.0
const LEVEL_PITCH := 82.0
const X_COACH := 646.0
const COACH_W := 90.0
const COACH_PITCH := 94.0
const X_PRICE := 930.0
const X_COST := 990.0
const X_RISK := 1076.0
const X_SEATS := 1158.0

const C_GOLD := UITheme.BRASS
const C_DIM := UITheme.MUTED
const C_FAINT := UITheme.FAINT
const C_GOOD := UITheme.TEAL_LT
const C_BAD := UITheme.CORAL_LT

var exc = null                 # the Excursions instance being edited
var stops: Array = []          # the itinerary as given (port ids, repeats allowed)
var pax := 0
var has_desk := false

var lbl_title: Label
var lbl_desk: Label
var lbl_total: Label
var lbl_hint: Label
var btn_reset: Button
var btn_close: Button
var scroll: ScrollContainer
var content: Control
var port_rows: Array = []      # per listed port: {"id", "visits", "forecast": Label, "rows": Array}
var sb := {}


func _init() -> void:
	position = Vector2.ZERO
	size = SCREEN
	mouse_filter = Control.MOUSE_FILTER_STOP     # swallow every click while open
	theme = UITheme.build()
	visible = false
	_build()


# ---------------------------------------------------------------- public API
# `p_exc` is a scripts/excursions.gd instance. `p_stops` is the itinerary (port ids, home
# excluded; a port visited twice is listed once). `p_pax` is how many passengers are (or
# will be) aboard, for the forecast. `p_has_desk`: is there an Tour Desk on the ship?
func open(p_exc, p_stops: Array, p_pax: int, p_has_desk: bool) -> void:
	exc = p_exc
	stops = p_stops
	pax = p_pax
	has_desk = p_has_desk
	visible = true
	_build_list()
	refresh()


func close() -> void:
	visible = false


# Call whenever the Excursions instance changes behind the panel's back.
func refresh() -> void:
	if exc == null:
		return
	if has_desk:
		lbl_desk.text = "Tour Desk open: the whole ship can book a trip before the buffet runs out."
		lbl_desk.add_theme_color_override("font_color", C_GOOD)
	else:
		lbl_desk.text = "No Tour Desk aboard: only a few will buy on the quay"
		lbl_desk.add_theme_color_override("font_color", C_BAD)
	var total_sales := 0
	var total_margin := 0.0
	for pr in port_rows:
		var block: Dictionary = pr
		var port_id: String = block["id"]
		var visits: int = block["visits"]
		var by_name := {}
		for e in exc.all_for(port_id):
			var d: Dictionary = e
			by_name[str(d["name"])] = d
		var rows: Array = block["rows"]
		for r in rows:
			var row: Dictionary = r
			var ex: Dictionary = by_name[str(row["name"])]
			_refresh_row(row, ex)
		var f: Dictionary = exc.forecast(port_id, takers(), has_desk)
		var sales: int = f["sales"]
		var margin: float = f["margin"]
		total_sales += sales * visits
		total_margin += margin * visits
		var fl: Label = block["forecast"]
		if exc.offer(port_id).is_empty():
			fl.text = "Nothing on sale. The passengers will make their own fun, for free."
			fl.add_theme_color_override("font_color", C_FAINT)
		else:
			fl.text = "Forecast%s: about %d tickets, %s in, %s costs, %s margin" % [
				" per visit" if visits > 1 else "", sales, _money(float(f["income"])), _money(float(f["cost"])), _money(margin)]
			fl.add_theme_color_override("font_color", C_BAD if margin < 0.0 else C_DIM)
	if port_rows.is_empty():
		lbl_total.text = "A cruise to nowhere. Nobody gets off, nobody gets lost."
	else:
		lbl_total.text = "Whole cruise: about %d tickets and %s margin, if roughly %d of your %d passengers fancy a trip at each port." % [
			total_sales, _money(total_margin), takers(), pax]
	lbl_total.add_theme_color_override("font_color", C_BAD if total_margin < 0.0 else UITheme.CREAM)


# How many passengers the forecast assumes want an excursion at each port.
func takers() -> int:
	return int(roundf(float(pax) * taker_share))


# ---------------------------------------------------------------- building
func _label(parent: Control, pos: Vector2, sz: Vector2, font_size: int, color: Color = UITheme.CREAM) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = sz
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, pos: Vector2, sz: Vector2, handler: Callable, font_size: int = 13) -> Button:
	var b := Button.new()
	b.clip_text = true           # before the text, so a long label cannot widen the button
	b.text = text
	b.add_theme_stylebox_override("normal", sb["opt"])     # before sizing: the default style is taller
	b.position = pos
	b.size = sz
	b.add_theme_font_size_override("font_size", font_size)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(handler)
	parent.add_child(b)
	return b


func _rect(parent: Control, pos: Vector2, sz: Vector2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = sz
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _box(bg: Color, border: Color, width: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(3)
	return s


func _style(b: Button, normal: StyleBox, hovered: StyleBox, font: Color) -> void:
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hovered)
	b.add_theme_stylebox_override("pressed", hovered)
	b.add_theme_stylebox_override("disabled", sb["off"])
	b.add_theme_color_override("font_color", font)
	b.add_theme_color_override("font_hover_color", font)
	b.add_theme_color_override("font_pressed_color", font)
	b.add_theme_color_override("font_disabled_color", C_FAINT)


func _build() -> void:
	sb["opt"] = UITheme.chip()
	sb["opt_hover"] = UITheme.chip("hover")
	sb["sel"] = UITheme.chip("on")
	sb["on"] = UITheme.box(Color("143d44"), C_GOOD, 2, 6)
	sb["no"] = UITheme.box(Color("4a2228"), C_BAD, 1, 6)
	sb["off"] = UITheme.chip("off")

	_rect(self, Vector2.ZERO, SCREEN, UITheme.BACKDROP)
	UITheme.header_strip(self, 76.0)
	lbl_title = _label(self, Vector2(20, 10), Vector2(700, 36), 26, C_GOLD)
	UITheme.heading(lbl_title, 26)
	lbl_title.text = "Shore Excursions"
	var sub := _label(self, Vector2(22, 44), Vector2(560, 24), 14, C_DIM)
	sub.text = "Decide what the clipboard man sells, what he charges, and what he drives."
	lbl_desk = _label(self, Vector2(600, 16), Vector2(660, 26), 15, C_DIM)
	lbl_desk.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_hint = _label(self, Vector2(600, 44), Vector2(660, 24), 13, C_FAINT)
	lbl_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_hint.text = "Bargain tickets sell to more people, Premium to fewer. Cheap coaches break down more often."

	# Column headings (they line up with the rows inside the list).
	var hx: float = LIST.position.x
	var heads := [
		[X_NAME, 260.0, "Excursion"], [X_OFFER, 88.0, "On sale?"],
		[X_LEVEL, 242.0, "Ticket price"], [X_COACH, 266.0, "Transport"],
		[X_PRICE, 56.0, "Price"], [X_COST, 80.0, "Cost/head"],
		[X_RISK, 78.0, "Breakdown"], [X_SEATS, 60.0, "Seats"],
	]
	for h in heads:
		var col: Array = h
		var x: float = col[0]
		var w: float = col[1]
		var l := _label(self, Vector2(hx + x, HEAD_Y), Vector2(w, 22), 12, C_GOLD)
		l.text = str(col[2])
		if x >= X_PRICE:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		elif x >= X_OFFER:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	scroll = ScrollContainer.new()
	scroll.position = LIST.position
	scroll.size = LIST.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	content = Control.new()
	content.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(content)

	var foot := Panel.new()
	foot.position = FOOT.position
	foot.size = FOOT.size
	add_child(foot)
	lbl_total = _label(foot, Vector2(16, 8), Vector2(900, 50), 15)
	lbl_total.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn_reset = _button(foot, "All standard", Vector2(934, 14), Vector2(140, 38), _on_reset, 14)
	btn_reset.tooltip_text = "Everything on sale, standard price, standard coach. Keith approves."
	_style(btn_reset, sb["opt"], sb["opt_hover"], UITheme.CREAM)
	btn_close = _button(foot, "Done", Vector2(1088, 14), Vector2(144, 38), _on_close, 16)
	UITheme.primary(btn_close)


# One block per different port on the itinerary, in the order first visited.
func _build_list() -> void:
	for c in content.get_children():
		content.remove_child(c)
		c.queue_free()
	port_rows.clear()
	var order: Array = []
	var visits := {}
	for s in stops:
		var id: String = str(s)
		if Ports.get_port(id).is_empty():
			continue
		if not visits.has(id):
			order.append(id)
			visits[id] = 0
		visits[id] = int(visits[id]) + 1
	var w: float = LIST.size.x - 14.0      # leave room for the scroll bar
	var y := 0.0
	for o in order:
		var port_id: String = o
		var port: Dictionary = Ports.get_port(port_id)
		var n_visits: int = visits[port_id]
		var list: Array = exc.all_for(port_id)
		var block_h: float = PORT_H + ROW_H * float(maxi(list.size(), 1)) + 6.0
		_rect(content, Vector2(0, y), Vector2(w, block_h), Color(1, 1, 1, 0.035))
		_rect(content, Vector2(0, y), Vector2(w, PORT_H), Color(1, 1, 1, 0.05))
		var title := _label(content, Vector2(X_NAME, y), Vector2(400, PORT_H), 17, C_GOLD)
		title.text = str(port["name"]) + ("  (%d visits)" % n_visits if n_visits > 1 else "")
		var fl := _label(content, Vector2(420, y), Vector2(w - 434.0, PORT_H), 14, C_DIM)
		fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var rows: Array = []
		var ry: float = y + PORT_H + 3.0
		if list.is_empty():
			var none := _label(content, Vector2(X_NAME, ry), Vector2(600, ROW_H), 14, C_FAINT)
			none.text = "Nothing to do here. Not even a car park."
		for e in list:
			var ex: Dictionary = e
			rows.append(_build_row(port_id, str(ex["name"]), ry))
			ry += ROW_H
		port_rows.append({"id": port_id, "visits": n_visits, "forecast": fl, "rows": rows})
		y += block_h + PORT_GAP
	if order.is_empty():
		var l := _label(content, Vector2(X_NAME, 20), Vector2(900, 30), 16, C_DIM)
		l.text = "No ports on the itinerary, so no excursions. The sea is not for sale. Yet."
		y = 60.0
	content.custom_minimum_size = Vector2(w, maxf(y - PORT_GAP, 10.0))
	scroll.scroll_vertical = 0


func _build_row(port_id: String, ex_name: String, y: float) -> Dictionary:
	var row := {"name": ex_name}
	var bh: float = ROW_H - 4.0
	var by: float = y + 2.0
	var nl := _label(content, Vector2(X_NAME + 8.0, y), Vector2(X_OFFER - X_NAME - 16.0, ROW_H), 14)
	nl.text = ex_name
	row["lbl_name"] = nl
	row["offer"] = _button(content, "", Vector2(X_OFFER, by), Vector2(88, bh), _on_offer.bind(port_id, ex_name))
	var levels: Array = []
	for i in 3:
		var b := _button(content, str(Excursions.LEVEL_NAMES[i]), Vector2(X_LEVEL + LEVEL_PITCH * float(i), by),
			Vector2(LEVEL_W, bh), _on_level.bind(port_id, ex_name, i))
		levels.append(b)
	row["levels"] = levels
	var coaches: Array = []
	for i in 3:
		var cid: String = Excursions.COACH_IDS[i]
		var cd: Dictionary = Excursions.COACHES[cid]
		var b := _button(content, str(cd["name"]), Vector2(X_COACH + COACH_PITCH * float(i), by),
			Vector2(COACH_W, bh), _on_coach.bind(port_id, ex_name, cid))
		b.tooltip_text = str(cd["desc"])
		coaches.append(b)
	row["coaches"] = coaches
	var cols := [["price", X_PRICE, 56.0, 15], ["cost", X_COST, 80.0, 14], ["risk", X_RISK, 78.0, 14], ["seats", X_SEATS, 60.0, 14]]
	for c in cols:
		var col: Array = c
		var x: float = col[1]
		var cw: float = col[2]
		var fs: int = col[3]
		var l := _label(content, Vector2(x, y), Vector2(cw, ROW_H), fs)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row[str(col[0])] = l
	return row


# ---------------------------------------------------------------- refreshing
func _money(v: float) -> String:
	var n: int = int(roundf(absf(v)))
	var s: String = str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-$" if v < -0.5 else "$") + s + out


func _per_head(v: float) -> String:
	if absf(v - roundf(v)) < 0.005:
		return "$%d" % int(roundf(v))
	return "$%.2f" % v


func _refresh_row(row: Dictionary, ex: Dictionary) -> void:
	var on: bool = ex["offered"]
	var level: int = ex["level"]
	var coach: String = ex["coach"]
	var nl: Label = row["lbl_name"]
	nl.add_theme_color_override("font_color", UITheme.CREAM if on else C_FAINT)
	var ob: Button = row["offer"]
	ob.text = "On sale" if on else "Not sold"
	if on:
		_style(ob, sb["on"], sb["on"], C_GOOD)
	else:
		_style(ob, sb["no"], sb["no"], C_BAD)
	var levels: Array = row["levels"]
	for i in 3:
		var b: Button = levels[i]
		b.disabled = not on
		var mult: float = Excursions.PRICE_MULT[i]
		b.tooltip_text = "%s: %s a head." % [str(Excursions.LEVEL_NAMES[i]), _per_head(maxf(1.0, roundf(float(ex["base_price"]) * mult)))]
		if i == level:
			_style(b, sb["sel"], sb["sel"], UITheme.INK)
		else:
			_style(b, sb["opt"], sb["opt_hover"], UITheme.CREAM)
	var coaches: Array = row["coaches"]
	for i in 3:
		var b: Button = coaches[i]
		b.disabled = not on
		if str(Excursions.COACH_IDS[i]) == coach:
			_style(b, sb["sel"], sb["sel"], UITheme.INK)
		else:
			_style(b, sb["opt"], sb["opt_hover"], UITheme.CREAM)
	var risk: float = ex["risk"]
	var pl: Label = row["price"]
	var cl: Label = row["cost"]
	var rl: Label = row["risk"]
	var sl: Label = row["seats"]
	pl.text = _per_head(float(ex["price"]))
	cl.text = _per_head(float(ex["cost"]))
	rl.text = "%d%%" % int(roundf(risk * 100.0))
	sl.text = str(int(ex["capacity"]))
	var loss: bool = float(ex["price"]) < float(ex["cost"])
	pl.add_theme_color_override("font_color", C_FAINT if not on else (C_BAD if loss else C_GOLD))
	cl.add_theme_color_override("font_color", C_FAINT if not on else C_DIM)
	sl.add_theme_color_override("font_color", C_FAINT if not on else C_DIM)
	var rc: Color = C_DIM
	if risk >= 0.3:
		rc = C_BAD
	elif risk <= 0.06:
		rc = C_GOOD
	rl.add_theme_color_override("font_color", C_FAINT if not on else rc)


# ---------------------------------------------------------------- input
func _on_offer(port_id: String, ex_name: String) -> void:
	exc.set_offered(port_id, ex_name, not exc.is_offered(port_id, ex_name))
	refresh()
	changed.emit()


func _on_level(port_id: String, ex_name: String, level: int) -> void:
	exc.set_level(port_id, ex_name, level)
	refresh()
	changed.emit()


func _on_coach(port_id: String, ex_name: String, coach: String) -> void:
	exc.set_coach(port_id, ex_name, coach)
	refresh()
	changed.emit()


func _on_reset() -> void:
	exc.auto_plan(stops)
	refresh()
	changed.emit()


func _on_close() -> void:
	close()
	closed.emit()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
