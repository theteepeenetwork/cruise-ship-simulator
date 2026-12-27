extends Control
# Cruise Shipulator - the entertainment booking overlay.
# Roster of acts on the left (click one to pick it up), a day-by-slot booking grid on the
# right (click a slot to book the act you are holding), the selected act's details and a
# forecast underneath, and the bill along the bottom. Built in code.
# The panel edits the booking sheet (the Entertainment instance) but never touches money:
# it emits booking_changed when the sheet changes, sign_requested when the player wants to
# pay a signing fee (the game pays and calls refresh()), and closed on Done.

const Entertainment = preload("res://scripts/entertainment.gd")
const Ports = preload("res://scripts/ports.gd")

const UITheme = preload("res://scripts/ui_theme.gd")

signal booking_changed
signal sign_requested(act_id: String, cost: float)
signal closed

const SCREEN := Vector2(1280, 764)
const LEFT := Rect2(16, 58, 600, 452)
const DETAIL := Rect2(16, 516, 600, 164)
const RIGHT := Rect2(628, 58, 636, 622)
const FOOT := Rect2(16, 686, 1248, 70)
const ROW_Y := 26.0            # first roster row, inside LEFT
const ROW_PITCH := 30.0
const GRID_Y := 30.0           # first grid row, inside RIGHT
const GRID_PITCH := 50.0
const MAX_ROWS := 10           # Ports.MAX_DAYS: the longest cruise the grid shows
const DAY_W := 140.0
const CELL_W := 236.0
const CELL_X := [154.0, 394.0]
const AUTO_SHARE := 0.5        # auto-book will commit at most this share of the funds
const TOOL_CLEAR := "#clear"

const C_GOLD := UITheme.BRASS
const C_DIM := UITheme.MUTED
const C_FAINT := UITheme.FAINT
const C_GOOD := UITheme.TEAL_LT
const C_BAD := UITheme.CORAL_LT
const TASTE_COL := {
	"nostalgia": Color(0.8, 0.66, 0.95), "family": Color(0.5, 0.85, 0.55), "party": Color(1.0, 0.55, 0.65),
	"glamour": Color(1.0, 0.85, 0.4), "culture": Color(0.5, 0.75, 1.0), "bargain": Color(0.76, 0.76, 0.7),
}

var ent = null                 # the Entertainment instance being edited
var money := 0.0
var reputation := 0.0
var signed: Array = []
var days: Array = []           # Ports.plan_days() output
var mix := {}                  # normalised taste mix of the passengers
var tool := ""                 # "", TOOL_CLEAR or the act id being booked
var hover := ""                # act id under the mouse, for the detail box
var now_day := 0               # mid-cruise: shows before this point are locked (0 = none)
var now_frac := 0.0
var note := ""                 # one-off message for the status line

var lbl_title: Label
var lbl_sub: Label
var lbl_funds: Label
var rows := {}                 # act id -> Dictionary of that roster row's controls
var btn_clear_tool: Button
var det := {}                  # the detail box's controls
var day_lbls: Array = []       # per grid row: [day label, place label]
var cells: Array = []          # per grid row: Array of per-slot Dictionaries
var aud_segs := {}             # taste tag -> ColorRect
var aud_lbls := {}             # taste tag -> Label
var lbl_total: Label
var lbl_pay: Label
var lbl_status: Label
var btn_auto: Button
var btn_clear_all: Button
var btn_done: Button
var sb := {}                   # shared styleboxes


func _init() -> void:
	position = Vector2.ZERO
	size = SCREEN
	mouse_filter = Control.MOUSE_FILTER_STOP     # swallow every click while open
	theme = UITheme.build()
	visible = false
	_build()


# ---------------------------------------------------------------- public API
# `p_ent` is a scripts/entertainment.gd instance; its sheet is resized to the cruise.
# `p_signed` is the Array of act ids whose signing fee has been paid. `p_days` is
# Ports.plan_days() output (each a Dictionary with "type" "sea"/"port", port days with a
# "port" id). `taste_mix` is {taste tag: share} for the passengers ({} = an even spread).
func open(p_ent, p_money: float, p_reputation: float, p_signed: Array, p_days: Array, taste_mix: Dictionary) -> void:
	ent = p_ent
	money = p_money
	reputation = p_reputation
	signed = p_signed
	days = p_days
	mix = Entertainment.normalise_mix(taste_mix)
	ent.set_day_kinds(days)
	now_day = 0
	now_frac = 0.0
	tool = ""
	hover = ""
	note = ""
	visible = true
	_refresh()


# Call after handling sign_requested (whether or not the fee was paid), or whenever the
# money changes while the panel is open.
func refresh(p_ent, p_money: float, p_signed: Array) -> void:
	ent = p_ent
	money = p_money
	signed = p_signed
	_refresh()


# Optional, for opening the panel mid-cruise: shows that have already started (or are
# over) are greyed out and cannot be changed. `day` is 1-based like game.gd's.
func set_progress(day: int, day_fraction: float) -> void:
	now_day = day
	now_frac = day_fraction
	_refresh()


func close() -> void:
	visible = false


# Pick up an act (or "" for nothing, TOOL_CLEAR for the eraser). Handy for tests.
# A locked act is not picked up, only shown in the detail box.
func select_act(act_id: String) -> void:
	var ok: bool = act_id == "" or act_id == TOOL_CLEAR or Entertainment.lock_reason(act_id, reputation, signed) == ""
	tool = act_id if ok else ""
	hover = "" if ok else act_id
	note = ""
	_refresh()


# ---------------------------------------------------------------- building
func _label(parent: Control, pos: Vector2, sz: Vector2, font_size: int, color: Color = UITheme.CREAM) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = sz
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", 0)
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, pos: Vector2, sz: Vector2, handler: Callable, font_size: int = 13) -> Button:
	var b := Button.new()
	b.clip_text = true           # before the text, so a long label cannot widen the button
	b.text = text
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


func _panel(r: Rect2) -> Panel:
	var p := Panel.new()
	p.position = r.position
	p.size = r.size
	add_child(p)
	return p


func _box(bg: Color, border: Color, width: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(3)
	return s


func _style(b: Button, normal: StyleBox, hovered: StyleBox) -> void:
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hovered)
	b.add_theme_stylebox_override("pressed", hovered)
	b.add_theme_stylebox_override("disabled", normal)


func _build() -> void:
	sb["row"] = UITheme.box(Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.0), 1, 5)
	sb["row_hover"] = UITheme.box(Color(1, 1, 1, 0.10), Color(UITheme.BRASS, 0.6), 1, 5)
	sb["row_sel"] = UITheme.row("now")
	sb["empty"] = UITheme.row("well")
	sb["empty_hover"] = UITheme.box(UITheme.BTN, UITheme.BRASS, 1, 5)
	sb["booked"] = UITheme.box(Color("5b2b3c"), Color("c9647a"), 1, 5)
	sb["booked_hover"] = UITheme.box(Color("75384c"), Color("ff9db0"), 1, 5)
	sb["past"] = UITheme.row("dim")

	_rect(self, Vector2.ZERO, SCREEN, UITheme.BACKDROP)
	UITheme.header_strip(self, 56.0)
	lbl_title = _label(self, Vector2(16, 2), Vector2(800, 36), 22, C_GOLD)
	UITheme.heading(lbl_title, 22)
	lbl_sub = _label(self, Vector2(16, 36), Vector2(960, 18), 12, C_DIM)
	lbl_funds = _label(self, Vector2(864, 8), Vector2(400, 30), 18)
	lbl_funds.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_build_roster()
	_build_detail()
	_build_grid()
	_build_foot()


func _build_roster() -> void:
	var p := _panel(LEFT)
	var heads := [["THE ACTS", 14.0, 250.0, false], ["FEE", 270.0, 60.0, true], ["TICKET", 334.0, 56.0, true],
		["JOY", 394.0, 44.0, true], ["BEST FOR", 452.0, 136.0, false]]
	for h in heads:
		var l := _label(p, Vector2(float(h[1]), 6), Vector2(float(h[2]), 16), 11, C_GOLD)
		l.text = str(h[0])
		if h[3]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var y := ROW_Y
	for a in Entertainment.acts():
		var act: Dictionary = a
		var id: String = act["id"]
		var b := _button(p, "", Vector2(6, y), Vector2(588, 28), _on_act.bind(id))
		b.mouse_entered.connect(_on_hover.bind(id))
		b.mouse_exited.connect(_on_hover.bind(""))
		var r := {"btn": b}
		r["name"] = _label(b, Vector2(8, 4), Vector2(258, 20), 13)
		r["fee"] = _label(b, Vector2(264, 4), Vector2(60, 20), 13)
		r["ticket"] = _label(b, Vector2(328, 4), Vector2(56, 20), 13)
		r["joy"] = _label(b, Vector2(388, 4), Vector2(44, 20), 13)
		for k in ["fee", "ticket", "joy"]:
			var num: Label = r[k]
			num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r["best"] = _label(b, Vector2(446, 6), Vector2(138, 18), 11)
		var sign := _button(b, "", Vector2(446, 3), Vector2(138, 22), _on_sign.bind(id), 11)
		sign.mouse_entered.connect(_on_hover.bind(id))
		r["sign"] = sign
		rows[id] = r
		y += ROW_PITCH
	btn_clear_tool = _button(p, "", Vector2(6, y), Vector2(588, 28), _on_act.bind(TOOL_CLEAR))
	var cl := _label(btn_clear_tool, Vector2(8, 4), Vector2(570, 20), 13, C_DIM)
	cl.text = "Clear a slot  (back to the house band: free, joy +%.1f, $%d a ticket)" % [float(Entertainment.HOUSE["joy"]), int(Entertainment.HOUSE["price"])]


func _build_detail() -> void:
	var p := _panel(DETAIL)
	det["name"] = _label(p, Vector2(12, 6), Vector2(576, 22), 15, C_GOLD)
	det["desc"] = _label(p, Vector2(12, 28), Vector2(576, 18), 12)
	det["stats"] = _label(p, Vector2(12, 47), Vector2(576, 18), 12, C_DIM)
	var bars := {}
	for i in Entertainment.TASTES.size():
		var t: String = Entertainment.TASTES[i]
		var x := 12.0 + float(i) * 97.0
		var col: Color = TASTE_COL[t]
		var c := {}
		var head := _label(p, Vector2(x, 70), Vector2(92, 16), 11, col)
		head.text = str(Entertainment.TASTE_NAMES[t])
		c["head"] = head
		c["bg"] = _rect(p, Vector2(x, 88), Vector2(88, 8), Color(1, 1, 1, 0.08))
		c["bar"] = _rect(p, Vector2(x, 88), Vector2(0, 8), col)
		c["val"] = _label(p, Vector2(x, 98), Vector2(92, 16), 11, C_DIM)
		bars[t] = c
	det["bars"] = bars
	var fc := _label(p, Vector2(12, 120), Vector2(576, 38), 12)
	fc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	det["forecast"] = fc


func _build_grid() -> void:
	var p := _panel(RIGHT)
	var hd := _label(p, Vector2(12, 6), Vector2(DAY_W, 16), 11, C_GOLD)
	hd.text = "THE CRUISE"
	for s in Entertainment.SLOTS.size():
		var slot: Dictionary = Entertainment.SLOTS[s]
		var h := _label(p, Vector2(float(CELL_X[s]), 6), Vector2(CELL_W, 16), 11, C_GOLD)
		h.text = "%s  (%d%% to %d%% of the day)" % [str(slot["name"]).to_upper(), int(round(float(slot["start"]) * 100.0)), int(round(float(slot["end"]) * 100.0))]
	for i in MAX_ROWS:
		var y := GRID_Y + float(i) * GRID_PITCH
		var dl := _label(p, Vector2(12, y + 4), Vector2(DAY_W - 4, 20), 14)
		var pl := _label(p, Vector2(12, y + 24), Vector2(DAY_W - 4, 16), 11, C_DIM)
		day_lbls.append([dl, pl])
		var row: Array = []
		for s in Entertainment.SLOTS.size():
			var b := _button(p, "", Vector2(float(CELL_X[s]), y), Vector2(CELL_W, GRID_PITCH - 4.0), _on_cell.bind(i + 1, s))
			b.mouse_entered.connect(_on_cell_hover.bind(i + 1, s))
			b.mouse_exited.connect(_on_hover.bind(""))
			var c := {"btn": b}
			c["l1"] = _label(b, Vector2(8, 4), Vector2(CELL_W - 16, 20), 13)
			c["l2"] = _label(b, Vector2(8, 24), Vector2(CELL_W - 16, 16), 11, C_DIM)
			row.append(c)
		cells.append(row)
	var ay := GRID_Y + float(MAX_ROWS) * GRID_PITCH + 8.0
	var ah := _label(p, Vector2(12, ay), Vector2(612, 16), 11, C_GOLD)
	ah.text = "WHO IS ABOARD, BY WHAT THEY WANT FROM A SHOW"
	_rect(p, Vector2(12, ay + 20), Vector2(612, 14), Color(1, 1, 1, 0.08))
	for i in Entertainment.TASTES.size():
		var t: String = Entertainment.TASTES[i]
		var col: Color = TASTE_COL[t]
		aud_segs[t] = _rect(p, Vector2(12, ay + 20), Vector2(0, 14), col)
		aud_lbls[t] = _label(p, Vector2(12.0 + float(i) * 102.0, ay + 40), Vector2(100, 16), 11, col)


func _build_foot() -> void:
	var p := _panel(FOOT)
	lbl_total = _label(p, Vector2(16, 5), Vector2(530, 24), 17)
	lbl_pay = _label(p, Vector2(16, 30), Vector2(530, 16), 12, C_DIM)
	lbl_status = _label(p, Vector2(16, 48), Vector2(530, 16), 12, C_GOLD)
	btn_auto = _button(p, "", Vector2(560, 10), Vector2(300, 50), _on_auto, 14)
	btn_clear_all = _button(p, "Clear all", Vector2(870, 10), Vector2(130, 50), _on_clear_all, 14)
	btn_done = _button(p, "Done", Vector2(1010, 10), Vector2(222, 50), _on_done, 18)
	UITheme.primary(btn_done)


# ---------------------------------------------------------------- helpers
func _money(v: float) -> String:
	var s := str(int(round(absf(v))))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-$" if v < 0.0 else "$") + s + out


func _signed_money(v: float) -> String:
	return ("+" if v >= 0.0 else "") + _money(v)


func _n_days() -> int:
	return mini(days.size(), MAX_ROWS)


# Has this show already started (or finished)? Only ever true mid-cruise.
func _is_past(day: int, slot: int) -> bool:
	if now_day <= 0:
		return false
	if day != now_day:
		return day < now_day
	var s: Dictionary = Entertainment.SLOTS[slot]
	return now_frac >= float(s["start"])


# Fees for the shows that can still be changed (all of them before the cruise).
func _fees_open() -> float:
	var total := 0.0
	for d in range(1, _n_days() + 1):
		for s in Entertainment.SLOTS.size():
			if not _is_past(d, s):
				var a: Dictionary = Entertainment.get_act(ent.booked(d, s))
				if not a.is_empty():
					total += float(a["fee"])
	return total


func _ordinal(n: int) -> String:
	if n == 2:
		return "2nd"
	if n == 3:
		return "3rd"
	return "%dth" % n


func _place(i: int) -> String:
	var d: Dictionary = days[i]
	if str(d.get("type", "sea")) == "port":
		var port: Dictionary = Ports.get_port(str(d.get("port", "")))
		return str(port.get("name", "In port"))
	return "At sea"


# ---------------------------------------------------------------- refresh
func _refresh() -> void:
	if ent == null:
		return
	var n := _n_days()
	lbl_title.text = "ENTERTAINMENT  -  what's on in the theatre"
	lbl_sub.text = "Click an act, then click the shows you want it for. Book acts that suit this cruise's crowd; repeats go stale; empty slots get the house band."
	lbl_funds.text = "Funds %s      Reputation %d%%" % [_money(money), int(reputation)]
	for a in Entertainment.acts():
		var act: Dictionary = a
		_refresh_row(act)
	_style(btn_clear_tool, sb["row_sel"] if tool == TOOL_CLEAR else sb["row"], sb["row_sel"] if tool == TOOL_CLEAR else sb["row_hover"])
	_refresh_detail()

	# ---- the grid
	for i in MAX_ROWS:
		var shown := i < n
		var pair: Array = day_lbls[i]
		var dl: Label = pair[0]
		var pl: Label = pair[1]
		dl.visible = shown
		pl.visible = shown
		var row: Array = cells[i]
		for s in row.size():
			var c: Dictionary = row[s]
			var b: Button = c["btn"]
			b.visible = shown
			if shown:
				_refresh_cell(i + 1, s, c)
		if shown:
			var d: Dictionary = days[i]
			var is_port: bool = str(d.get("type", "sea")) == "port"
			dl.text = "Day %d" % (i + 1)
			pl.text = _place(i)
			pl.add_theme_color_override("font_color", C_GOLD if is_port else C_DIM)

	# ---- who is aboard
	var x := 12.0
	for t in Entertainment.TASTES:
		var share: float = mix[t]
		var seg: ColorRect = aud_segs[t]
		seg.position.x = x
		seg.size.x = 612.0 * share
		x += 612.0 * share
		var l: Label = aud_lbls[t]
		l.text = "%s %d%%" % [Entertainment.TASTE_NAMES[t], int(round(share * 100.0))]

	# ---- the bill
	var fees: float = _fees_open()
	var count := 0
	var gain := 0.0
	for d in range(1, n + 1):
		for s in Entertainment.SLOTS.size():
			if ent.booked(d, s) != "" and not _is_past(d, s):
				count += 1
				gain += float(ent.expected(d, s, mix)["net"])
	lbl_total.text = "Fees booked: %s for %d %s" % [_money(fees), count, "show" if count == 1 else "shows"]
	lbl_total.add_theme_color_override("font_color", C_BAD if fees > money else UITheme.CREAM)
	if count == 0:
		lbl_pay.text = "Nothing booked: the house band plays all cruise. Cheap. You get what you pay for."
	else:
		lbl_pay.text = "Paid show by show; no-shows are free. Forecast against the house band: %s." % _signed_money(gain)
	if note != "":
		lbl_status.text = note
	elif tool == TOOL_CLEAR:
		lbl_status.text = "Clearing: click a booked show to send the act home."
	elif tool != "":
		lbl_status.text = "Booking %s: click a show on the right. Click it again to cancel." % str(Entertainment.get_act(tool).get("short", tool))
	else:
		lbl_status.text = "Pick an act on the left to start, or let Auto-book have a go."
	var budget := maxf(0.0, money * AUTO_SHARE)
	btn_auto.text = "Auto-book the empty slots\n(commits up to %s in fees)" % _money(budget)
	btn_auto.disabled = now_day > 0
	btn_clear_all.disabled = count == 0


func _refresh_row(act: Dictionary) -> void:
	var id: String = act["id"]
	var r: Dictionary = rows[id]
	var lock: String = Entertainment.lock_reason(id, reputation, signed)
	var b: Button = r["btn"]
	var sel: bool = tool == id
	_style(b, sb["row_sel"] if sel else sb["row"], sb["row_sel"] if sel else sb["row_hover"])
	var main_col: Color = C_FAINT if lock != "" else (C_GOLD if sel else UITheme.CREAM)
	var l_name: Label = r["name"]
	l_name.text = act["name"]
	l_name.add_theme_color_override("font_color", main_col)
	var l_fee: Label = r["fee"]
	l_fee.text = _money(float(act["fee"]))
	var l_ticket: Label = r["ticket"]
	l_ticket.text = _money(float(act["price"]))
	var l_joy: Label = r["joy"]
	l_joy.text = "+%.1f" % float(act["joy"])
	for k in ["fee", "ticket", "joy"]:
		var num: Label = r[k]
		num.add_theme_color_override("font_color", C_FAINT if lock != "" else UITheme.CREAM)
	var l_best: Label = r["best"]
	var sign: Button = r["sign"]
	sign.visible = lock == "sign"
	l_best.visible = lock != "sign"
	if lock == "sign":
		var cost: float = act["signing"]
		sign.text = "Sign for %s" % _money(cost)
		sign.disabled = cost > money
	elif lock == "rep":
		l_best.text = "Needs %d%% reputation" % int(float(act["rep"]))
		l_best.add_theme_color_override("font_color", C_BAD)
	else:
		var tags: Array = Entertainment.best_tastes(id, 2)
		var names := PackedStringArray()
		for t in tags:
			names.append(str(Entertainment.TASTE_NAMES[t]))
		l_best.text = ", ".join(names)
		var top: String = tags[0]
		var col: Color = TASTE_COL[top]
		l_best.add_theme_color_override("font_color", col)


func _refresh_detail() -> void:
	var id := hover if hover != "" else tool
	var act: Dictionary = Entertainment.get_act(id)
	var l_name: Label = det["name"]
	var l_desc: Label = det["desc"]
	var l_stats: Label = det["stats"]
	var l_fc: Label = det["forecast"]
	var bars: Dictionary = det["bars"]
	var house: bool = act.is_empty()
	if house:
		l_name.text = "%s  (what you get for nothing)" % Entertainment.HOUSE["name"]
		l_desc.text = Entertainment.HOUSE["desc"]
		l_stats.text = "Fee $0.  Ticket %s.  Joy +%.1f.  Plays in every empty slot and between shows. Never improves." % [
			_money(float(Entertainment.HOUSE["price"])), float(Entertainment.HOUSE["joy"])]
		l_fc.text = "Point at an act to see who it suits and what it should earn with this crowd. A tall bar means that kind of passenger loves it; the percentage is how many of them are aboard."
		l_fc.add_theme_color_override("font_color", C_DIM)
	else:
		var lock: String = Entertainment.lock_reason(id, reputation, signed)
		l_name.text = act["name"]
		l_desc.text = act["desc"]
		l_stats.text = "Fee %s a show.  Ticket %s.  Joy +%.1f.  No-show %d%%, flop %d%%.  Each repeat is %d%% as good." % [
			_money(float(act["fee"])), _money(float(act["price"])), float(act["joy"]),
			int(round(float(act["noshow"]) * 100.0)), int(round(float(act["flop"]) * 100.0)), int(round(float(act["stale"]) * 100.0))]
		var f: Dictionary = Entertainment.forecast(id, mix)
		var text := "With this crowd: about %d seats a show at %s is %s (house band: %s). After the fee and the odd disaster: %s a show." % [
			int(round(float(f["good_visits"]))), _money(float(act["price"])), _money(float(f["good_income"])),
			_money(float(f["house_income"])), _signed_money(float(f["net"]))]
		if lock == "rep":
			text = "Needs %d%% reputation%s. " % [int(float(act["rep"])),
				(", then %s to sign" % _money(float(act["signing"]))) if float(act["signing"]) > 0.0 else ""] + text
		elif lock == "sign":
			text = "Wants a one-off %s signing fee. " % _money(float(act["signing"])) + text
		l_fc.text = text
		l_fc.add_theme_color_override("font_color", C_GOOD if float(f["net"]) >= 0.0 else C_BAD)
	for t in Entertainment.TASTES:
		var c: Dictionary = bars[t]
		var w := 1.0
		if not house:
			var weights: Dictionary = act["tastes"]
			w = weights[t]
		var bar: ColorRect = c["bar"]
		bar.size.x = 88.0 * clampf(w / 1.8, 0.0, 1.0)
		var col: Color = TASTE_COL[t]
		bar.color = col if w >= 0.75 else Color(col.r, col.g, col.b, 0.45)
		var val: Label = c["val"]
		var word := "loves it" if w >= 1.35 else ("likes it" if w >= 1.05 else ("shrugs" if w >= 0.75 else ("not keen" if w >= 0.5 else "hates it")))
		val.text = "%s (%d%%)" % [word if not house else "shrugs", int(round(float(mix[t]) * 100.0))]
		val.add_theme_color_override("font_color", C_GOOD if w >= 1.35 and not house else (C_BAD if w < 0.75 else C_DIM))


func _refresh_cell(day: int, slot: int, c: Dictionary) -> void:
	var b: Button = c["btn"]
	var l1: Label = c["l1"]
	var l2: Label = c["l2"]
	var id: String = ent.booked(day, slot)
	var act: Dictionary = Entertainment.get_act(id)
	var past := _is_past(day, slot)
	var f: Dictionary = ent.expected(day, slot, mix)
	var thin: bool = ent.attendance(day, slot) < 0.6
	b.disabled = past
	if act.is_empty():
		_style(b, sb["past"] if past else sb["empty"], sb["past"] if past else sb["empty_hover"])
		l1.text = "House band"
		l1.add_theme_color_override("font_color", C_FAINT)
		l2.text = "about %d seats at %s%s" % [int(round(float(f["visits"]))), _money(float(Entertainment.HOUSE["price"])), ": most are ashore" if thin else ""]
		l2.add_theme_color_override("font_color", C_FAINT)
		return
	_style(b, sb["past"] if past else sb["booked"], sb["past"] if past else sb["booked_hover"])
	l1.text = act["name"]
	l1.add_theme_color_override("font_color", C_FAINT if past else UITheme.CREAM)
	var reps: int = ent.repeats_before(day, slot)
	var text := "%s fee, ~%d seats, %s" % [_money(float(act["fee"])), int(round(float(f["good_visits"]))), _signed_money(float(f["net"]))]
	if reps > 0:
		text += "  (%s time)" % _ordinal(reps + 1)
	elif thin:
		text += "  (most ashore)"
	l2.text = text
	l2.add_theme_color_override("font_color", C_FAINT if past else (C_GOOD if float(f["net"]) >= 0.0 else C_BAD))


# ---------------------------------------------------------------- input
func _on_hover(id: String) -> void:
	if hover != id:
		hover = id
		if visible and ent != null:
			_refresh_detail()


func _on_cell_hover(day: int, slot: int) -> void:
	if ent != null:
		_on_hover(ent.booked(day, slot))


func _on_act(id: String) -> void:
	note = ""
	if id == TOOL_CLEAR:
		tool = "" if tool == TOOL_CLEAR else TOOL_CLEAR
		_refresh()
		return
	var act: Dictionary = Entertainment.get_act(id)
	var lock: String = Entertainment.lock_reason(id, reputation, signed)
	if lock == "rep":
		note = "%s will not take your calls until your reputation reaches %d%%." % [act["short"], int(float(act["rep"]))]
	elif lock == "sign":
		note = "%s wants a %s signing fee first. Use the Sign button." % [act["short"], _money(float(act["signing"]))]
	else:
		tool = "" if tool == id else id
	_refresh()


func _on_sign(id: String) -> void:
	var act: Dictionary = Entertainment.get_act(id)
	if act.is_empty() or Entertainment.lock_reason(id, reputation, signed) != "sign":
		return
	var cost: float = act["signing"]
	if cost > money:
		note = "You cannot afford to sign %s." % act["short"]
		_refresh()
		return
	note = ""
	sign_requested.emit(id, cost)


func _on_cell(day: int, slot: int) -> void:
	if ent == null or _is_past(day, slot):
		return
	note = ""
	var have: String = ent.booked(day, slot)
	if tool == "":
		note = "Pick an act on the left first (or the Clear tool to empty a slot)."
		_refresh()
		return
	if tool == TOOL_CLEAR or tool == have:
		if have == "":
			return
		ent.book(day, slot, "")
	else:
		if Entertainment.lock_reason(tool, reputation, signed) != "":
			tool = ""
			_refresh()
			return
		var act: Dictionary = Entertainment.get_act(tool)
		var old: Dictionary = Entertainment.get_act(have)
		var extra: float = float(act["fee"]) - (float(old["fee"]) if not old.is_empty() else 0.0)
		if _fees_open() + extra > money:
			note = "You cannot afford %s as well: the fees would come to more than your funds." % act["short"]
			_refresh()
			return
		ent.book(day, slot, tool)
	hover = ent.booked(day, slot)
	_refresh()
	booking_changed.emit()


func _on_auto() -> void:
	if ent == null or now_day > 0:
		return
	var before: int = ent.booked_count()
	ent.auto_book(days.size(), maxf(0.0, money * AUTO_SHARE), reputation, signed, mix)
	var added: int = ent.booked_count() - before
	if added > 0:
		note = "Auto-book added %d %s. Slots it left empty were not worth an act for this crowd." % [added, "show" if added == 1 else "shows"]
	else:
		note = "Auto-book found nothing worth adding for this crowd and budget."
	_refresh()
	if added > 0:
		booking_changed.emit()


func _on_clear_all() -> void:
	if ent == null:
		return
	var changed := false
	for d in range(1, _n_days() + 1):
		for s in Entertainment.SLOTS.size():
			if ent.booked(d, s) != "" and not _is_past(d, s):
				ent.book(d, s, "")
				changed = true
	note = ""
	_refresh()
	if changed:
		booking_changed.emit()


func _on_done() -> void:
	closed.emit()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
