extends Control
# Cruise Shipulator - the dry dock overlay: one row per permanent ship upgrade, in two
# columns of six, with the bank balance on top and a Done button underneath. Built in code.
# Eleven upgrades leave one berth of the twelve empty, and the yard says so.
# The panel never changes money or levels: Buy emits buy_requested(id), the game checks
# the money, calls refit.buy(id), pays, and then calls refresh(new_money). Done (or
# close()) hides the panel; Done also emits closed.

const UITheme = preload("res://scripts/ui_theme.gd")

signal buy_requested(id: String)
signal closed

const SCREEN := Vector2(1280, 764)
const BODY_Y := 60.0
const COL_X := [16.0, 646.0]
const ROW_W := 618.0
const ROW_H := 100.0
const ROW_PITCH := 104.0
const PER_COL := 6
const FOOT := Rect2(16, 686, 1248, 70)
const MAX_PIPS := 5
const SUB := "Permanent improvements, fitted while the passengers are safely ashore. No refunds: the welders have gone home."

const C_GOLD := UITheme.BRASS
const C_DIM := UITheme.MUTED
const C_FAINT := UITheme.FAINT
const C_GOOD := UITheme.TEAL_LT
const C_BAD := UITheme.CORAL_LT

var refit = null               # the scripts/refit.gd instance on show
var money := 0.0

var lbl_title: Label
var lbl_sub: Label
var lbl_funds: Label
var lbl_spent: Label
var lbl_summary: Label
var lbl_hint: Label
var btn_done: Button
var rows := {}                 # upgrade id -> Dictionary of that row's controls
var spare: Panel = null        # the empty berth, when the catalogue does not fill the grid
var sb := {}                   # shared styleboxes
var pages: Array = []          # pages laid over the rows, after the upgrades themselves: the follies (scripts/follies_panel.gd)
var tabs: Array = []           # a button for each page, the upgrades first
var page_on := 0               # 0 is the upgrades


func _init() -> void:
	position = Vector2.ZERO
	size = SCREEN
	mouse_filter = Control.MOUSE_FILTER_STOP     # swallow every click while open
	theme = UITheme.build()
	visible = false
	_build_frame()


# ---------------------------------------------------------------- public API
# `p_refit` is a scripts/refit.gd instance; `p_money` is what the player can spend.
func open(p_refit, p_money: float) -> void:
	refit = p_refit
	money = p_money
	_build_rows()
	visible = true
	show_page(0)


# Another page for the dock, with a tab in the header to reach it. The page fills in the footer while it is up (footer()).
func add_page(title: String, page: Control) -> void:
	if tabs.is_empty():
		tabs.append(_button(self, "Upgrades", Vector2(300, 6), Vector2(120, 28), show_page.bind(0)))
	pages.append(page)
	page.visible = false
	add_child(page)
	tabs.append(_button(self, title, Vector2(300.0 + 126.0 * pages.size(), 6), Vector2(120, 28), show_page.bind(pages.size())))
	for b in tabs:
		b.toggle_mode = true


func show_page(i: int) -> void:
	page_on = clampi(i, 0, pages.size())
	for k in pages.size():
		pages[k].visible = k + 1 == page_on
	for id in rows:      # the rows are rebuilt each time the dock opens, so they would lie on top of a page
		rows[id]["panel"].visible = page_on == 0
	if spare != null:
		spare.visible = page_on == 0
	for k in tabs.size():
		tabs[k].set_pressed_no_signal(k == page_on)
	_refresh()


# Call after handling buy_requested (whether or not anything was bought), or whenever the
# money changes while the panel is open.
func refresh(p_money: float) -> void:
	money = p_money
	_refresh()


func close() -> void:
	visible = false


# Why the Buy button is off: "" (buyable), "Maxed out" or "Can't afford".
func block_reason(id: String) -> String:
	if refit == null:
		return "Maxed out"
	if refit.is_maxed(id):
		return "Maxed out"
	if refit.held.has(id):
		return str(refit.held[id])
	if not refit.can_buy(id, money):
		return "Can't afford"
	return ""


# Level pips as text, e.g. "●●○" (the panel itself draws them as little lamps).
func pips(id: String) -> String:
	if refit == null:
		return ""
	var lv: int = refit.level(id)
	return "●".repeat(lv) + "○".repeat(refit.max_level(id) - lv)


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


func _box(bg: Color, border: Color, width: int = 1, radius: int = 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	return s


func _build_frame() -> void:
	sb["row"] = UITheme.row()
	sb["row_max"] = UITheme.row("done")
	sb["pip_on"] = UITheme.box(UITheme.BRASS, UITheme.CREAM, 1, 7)
	sb["pip_off"] = UITheme.box(UITheme.DEEP, UITheme.BTN_EDGE, 1, 7)

	_rect(self, Vector2.ZERO, SCREEN, UITheme.BACKDROP)
	UITheme.header_strip(self, 56.0)
	lbl_title = _label(self, Vector2(16, 2), Vector2(500, 36), 22, C_GOLD)
	UITheme.heading(lbl_title, 22)
	lbl_title.text = "Dry Dock"
	lbl_sub = _label(self, Vector2(16, 36), Vector2(760, 18), 12, C_DIM)
	lbl_sub.text = SUB
	lbl_funds = _label(self, Vector2(784, 4), Vector2(480, 30), 18)
	lbl_funds.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_spent = _label(self, Vector2(784, 36), Vector2(480, 18), 12, C_DIM)
	lbl_spent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	var p := Panel.new()
	p.position = FOOT.position
	p.size = FOOT.size
	add_child(p)
	lbl_summary = _label(p, Vector2(16, 10), Vector2(1000, 24), 15)
	lbl_hint = _label(p, Vector2(16, 38), Vector2(1000, 18), 12, C_DIM)
	btn_done = _button(p, "Done", Vector2(1030, 10), Vector2(202, 50), _on_done, 18)
	UITheme.primary(btn_done)


# One row per upgrade, six to a column. Rebuilt on open() so the panel follows whatever
# catalogue the refit instance carries.
func _build_rows() -> void:
	for id in rows:
		var old: Dictionary = rows[id]
		var old_panel: Panel = old["panel"]
		old_panel.queue_free()
	if spare != null:
		spare.queue_free()
		spare = null
	rows = {}
	if refit == null:
		return
	var all: Array = refit.ids()
	for i in all.size():
		var id: String = all[i]
		var u: Dictionary = refit.get_upgrade(id)
		var p := Panel.new()
		p.position = Vector2(COL_X[(i / PER_COL) % 2], BODY_Y + ROW_PITCH * float(i % PER_COL))
		p.size = Vector2(ROW_W, ROW_H)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(p)
		var r := {"panel": p}
		var name_lbl := _label(p, Vector2(12, 6), Vector2(200, 26), 17, C_GOLD)
		name_lbl.text = str(u["name"])
		var pip_list: Array = []
		for k in mini(refit.max_level(id), MAX_PIPS):
			var pip := Panel.new()
			pip.position = Vector2(216.0 + 20.0 * float(k), 12)
			pip.size = Vector2(14, 14)
			pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			p.add_child(pip)
			pip_list.append(pip)
		r["pips"] = pip_list
		r["level"] = _label(p, Vector2(maxf(302.0, 222.0 + 20.0 * float(pip_list.size())), 9), Vector2(130, 20), 12, C_FAINT)
		var blurb := _label(p, Vector2(12, 30), Vector2(430, 18), 12, C_DIM)
		blurb.text = str(u["blurb"])
		_label(p, Vector2(12, 52), Vector2(40, 20), 13, C_FAINT).text = "Now"
		r["now"] = _label(p, Vector2(56, 52), Vector2(386, 20), 13)
		_label(p, Vector2(12, 74), Vector2(40, 20), 13, C_FAINT).text = "Next"
		r["next"] = _label(p, Vector2(56, 74), Vector2(386, 20), 13, C_GOOD)
		_rect(p, Vector2(448, 10), Vector2(1, ROW_H - 20.0), Color(1, 1, 1, 0.08))
		var cost := _label(p, Vector2(458, 4), Vector2(148, 28), 19)
		cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		r["cost"] = cost
		r["buy"] = _button(p, "Buy", Vector2(458, 34), Vector2(148, 38), _on_buy.bind(id), 16)
		var why := _label(p, Vector2(458, 75), Vector2(148, 20), 12, C_BAD)
		why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		r["why"] = why
		rows[id] = r
	if all.size() % PER_COL != 0 and all.size() < PER_COL * 2:
		# The grid has a berth left over. It is drawn as one, so the gap reads as room and not as a mistake.
		var at: int = all.size()
		spare = Panel.new()
		spare.position = Vector2(COL_X[(at / PER_COL) % 2], BODY_Y + ROW_PITCH * float(at % PER_COL))
		spare.size = Vector2(ROW_W, ROW_H)
		spare.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spare.add_theme_stylebox_override("panel", UITheme.row("dim"))
		add_child(spare)
		var head := _label(spare, Vector2(12, 28), Vector2(ROW_W - 24.0, 22), 15, C_FAINT)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.text = "This berth is empty"
		var note := _label(spare, Vector2(12, 52), Vector2(ROW_W - 24.0, 18), 12, C_FAINT)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.text = "The yard is thinking of something else to sell you."


# ---------------------------------------------------------------- helpers
func _money(v: float) -> String:
	var s := str(int(round(absf(v))))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-$" if v < 0.0 else "$") + s + out


# ---------------------------------------------------------------- refresh
func _refresh() -> void:
	if refit == null:
		return
	lbl_funds.text = "Funds: %s" % _money(money)
	lbl_spent.text = "Spent on refits so far: %s" % _money(refit.spent())
	lbl_summary.text = refit.summary() if refit.summary().length() <= 112 else refit.tally()
	var buyable := 0
	var cheapest := -1.0
	for id in rows:
		_refresh_row(id)
		var c: float = refit.next_cost(id)
		if c >= 0.0:
			if block_reason(id) == "":
				buyable += 1
			if cheapest < 0.0 or c < cheapest:
				cheapest = c
	if cheapest < 0.0:
		lbl_hint.text = "Everything is fitted. The shipyard has run out of things to sell you, and is as surprised as you are."
	elif buyable == 0:
		lbl_hint.text = "Nothing in the yard is within budget: the cheapest job is %s." % _money(cheapest)
	else:
		lbl_hint.text = "%d job%s within budget. Upgrades are permanent and take effect from the next cruise." % [buyable, "" if buyable == 1 else "s"]
	lbl_sub.text = SUB
	if page_on > 0:      # another page is up: the funds above are everybody's, the words are its own
		var page: Control = pages[page_on - 1]
		page.refresh()
		page.footer(lbl_summary, lbl_hint)
		lbl_sub.text = page.SUB
		lbl_spent.text = page.spent_text()


func _refresh_row(id: String) -> void:
	var r: Dictionary = rows[id]
	var lv: int = refit.level(id)
	var top: int = refit.max_level(id)
	var maxed: bool = refit.is_maxed(id)
	var why: String = block_reason(id)
	var panel: Panel = r["panel"]
	panel.add_theme_stylebox_override("panel", sb["row_max"] if maxed else sb["row"])
	var pip_list: Array = r["pips"]
	for k in pip_list.size():
		var pip: Panel = pip_list[k]
		pip.add_theme_stylebox_override("panel", sb["pip_on"] if k < lv else sb["pip_off"])
	var lvl_lbl: Label = r["level"]
	lvl_lbl.text = "Level %d of %d" % [lv, top]
	var now_lbl: Label = r["now"]
	now_lbl.text = refit.text_at(id, lv)
	var next_lbl: Label = r["next"]
	next_lbl.text = "Nothing left to bolt on" if maxed else refit.text_at(id, lv + 1)
	next_lbl.add_theme_color_override("font_color", C_FAINT if maxed else C_GOOD)
	var cost_lbl: Label = r["cost"]
	cost_lbl.text = "-" if maxed else _money(refit.next_cost(id))
	cost_lbl.add_theme_color_override("font_color", C_FAINT if maxed else (UITheme.CREAM if why == "" else C_BAD))
	var buy_btn: Button = r["buy"]
	buy_btn.disabled = why != ""
	buy_btn.text = "Fitted" if maxed else "Buy"
	buy_btn.tooltip_text = why
	var why_lbl: Label = r["why"]
	why_lbl.text = why
	why_lbl.add_theme_color_override("font_color", C_GOOD if maxed else C_BAD)


# ---------------------------------------------------------------- input
func _on_buy(id: String) -> void:
	if block_reason(id) == "":
		buy_requested.emit(id)


func _on_done() -> void:
	close()
	closed.emit()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
