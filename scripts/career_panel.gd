extends Control
# Cruise Shipulator - the career overlay: the company rank with an anchor bar to the next
# one, the rank ladder, then the goals in three columns (one per tier) with their bonus,
# anchors and progress. There are four tiers, so the columns are a window on them: a button
# over the last column turns the page between the first three and the last three. Built in code. Read-only: the panel changes nothing, and Done (or
# close()) hides it; Done also emits closed.

const Pennants = preload("res://scripts/pennants.gd")
const UITheme = preload("res://scripts/ui_theme.gd")

signal closed

const SCREEN := Vector2(1280, 764)
const LADDER_Y := 58.0
const LADDER_H := 24.0
const HEAD_Y := 88.0
const BODY_Y := 110.0
const COL_X := [16.0, 436.0, 856.0]
const ROW_W := 408.0
const ROW_H := 60.0
const ROW_PITCH := 63.0
const BAR := Rect2(904, 36, 360, 12)
const FOOT := Rect2(16, 686, 1248, 70)

const C_GOLD := UITheme.BRASS
const C_DIM := UITheme.MUTED
const C_FAINT := UITheme.FAINT
const C_GOOD := UITheme.TEAL_LT

var career = null              # the scripts/career.gd instance on show
var stats := {}

var lbl_title: Label
var lbl_sub: Label
var lbl_anchors: Label
var bar_fill: ColorRect
var lbl_summary: Label
var lbl_hint: Label
var btn_done: Button
var canvas: Control            # drawn on top: ticks and little anchors
var rows := {}                 # goal id -> Dictionary of that row's controls
var heads: Array = []          # tier header labels
var ladder: Array = []         # one Dictionary of controls per rank
var marks: Array = []          # what the canvas draws: {"kind", "pos", "on"/"count"/"dim"}
var sb := {}                   # shared styleboxes
var page := 0                  # the first tier on show: 0 for the first three, 1 for the last three
var btn_page: Button


func _init() -> void:
	position = Vector2.ZERO
	size = SCREEN
	mouse_filter = Control.MOUSE_FILTER_STOP     # swallow every click while open
	theme = UITheme.build()
	visible = false
	_build_frame()


# ---------------------------------------------------------------- public API
# `p_career` is a scripts/career.gd instance; `p_stats` is the game's stats Dictionary.
func open(p_career, p_stats: Dictionary) -> void:
	career = p_career
	stats = p_stats
	page = _first_page()
	_build_rows()
	visible = true
	_refresh()


# Call if the stats or the career change while the panel is open.
func refresh(p_stats: Dictionary) -> void:
	stats = p_stats
	_refresh()


func close() -> void:
	visible = false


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
	sb["row_done"] = UITheme.row("done")
	sb["rank"] = UITheme.row("well")
	sb["rank_held"] = UITheme.row("done")
	sb["rank_now"] = UITheme.row("now")
	sb["bar"] = UITheme.row("well")

	_rect(self, Vector2.ZERO, SCREEN, UITheme.BACKDROP)
	UITheme.header_strip(self, 56.0)
	lbl_title = _label(self, Vector2(16, 2), Vector2(700, 36), 22, C_GOLD)
	UITheme.heading(lbl_title, 22)
	lbl_title.text = "Career"
	lbl_sub = _label(self, Vector2(16, 36), Vector2(760, 18), 12, C_DIM)
	lbl_sub.text = "Head office sets the goals and pays the bonuses. Anchors earn rank. Rank earns a bigger hat."
	lbl_anchors = _label(self, Vector2(784, 6), Vector2(480, 24), 15)
	lbl_anchors.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var bar := Panel.new()
	bar.position = BAR.position
	bar.size = BAR.size
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("panel", sb["bar"])
	add_child(bar)
	bar_fill = _rect(bar, Vector2(2, 2), Vector2(0, BAR.size.y - 4.0), C_GOLD)

	var p := Panel.new()
	p.position = FOOT.position
	p.size = FOOT.size
	add_child(p)
	lbl_summary = _label(p, Vector2(16, 10), Vector2(1000, 24), 15)
	lbl_hint = _label(p, Vector2(16, 38), Vector2(1000, 18), 12, C_DIM)
	btn_done = _button(p, "Done", Vector2(1030, 10), Vector2(202, 50), _on_done, 18)
	UITheme.primary(btn_done)
	btn_page = _button(self, "", Vector2(1104, HEAD_Y - 3.0), Vector2(160, 22), _on_page, 12)

	canvas = Control.new()
	canvas.position = Vector2.ZERO
	canvas.size = SCREEN
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(_draw_marks)
	add_child(canvas)


# The ladder strip, the tier headings and one row per goal, a column per tier. Rebuilt on
# open() so the panel follows whatever catalogue the career instance carries.
func _build_rows() -> void:
	for id in rows:
		var old: Dictionary = rows[id]
		var old_panel: Panel = old["panel"]
		old_panel.queue_free()
	for h in heads:
		var old_head: Label = h
		old_head.queue_free()
	for cell in ladder:
		var old_cell: Panel = cell["panel"]
		old_cell.queue_free()
	rows = {}
	heads = []
	ladder = []
	if career == null:
		return
	var n: int = career.rank_count()
	var tight: bool = n > 6      # seven ranks across: closer together, and a size smaller
	var gap: float = 4.0 if tight else 6.0
	var cell_w: float = (SCREEN.x - 32.0 - gap * float(n - 1)) / float(n)
	for i in n:
		var c := Panel.new()
		c.position = Vector2(16.0 + (cell_w + gap) * float(i), LADDER_Y)
		c.size = Vector2(cell_w, LADDER_H)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
		var name_lbl := _label(c, Vector2(5, 2) if tight else Vector2(8, 2), Vector2(cell_w - (40.0 if tight else 56.0), 20), 11 if tight else 12)
		name_lbl.text = career.rank_name_at(i)
		var at_lbl := _label(c, Vector2(cell_w - (42.0 if tight else 50.0), 2), Vector2(20 if tight else 26, 20), 11 if tight else 12)
		at_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		at_lbl.text = str(career.rank_at(i))
		ladder.append({"panel": c, "name": name_lbl, "at": at_lbl})
	var tiers: Array = career.TIERS
	var placed := {}
	for g in career.goals_view(stats):
		var id: String = str(g["id"])
		var tier: int = maxi(tiers.find(g["tier"]), 0)
		var k: int = int(placed.get(tier, 0))
		placed[tier] = k + 1
		if k == 0:
			var head := _label(self, Vector2(0, HEAD_Y), Vector2(ROW_W - 170.0, 20), 14, C_GOLD)
			head.text = str(g["tier_name"])
			head.set_meta("tier", tier)
			heads.append(head)
		var p := Panel.new()
		p.position = Vector2(0, BODY_Y + ROW_PITCH * float(k))
		p.size = Vector2(ROW_W, ROW_H)
		p.set_meta("tier", tier)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(p)
		var r := {"panel": p}
		var title := _label(p, Vector2(32, 3), Vector2(262, 22), 15, C_GOLD)
		title.text = str(g["title"])
		while title.get_theme_font_size("font_size") > 10 and title.get_theme_font("font").get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title.get_theme_font_size("font_size")).x > title.size.x - 4.0:      # one of them runs on
			title.add_theme_font_size_override("font_size", title.get_theme_font_size("font_size") - 1)
		r["title"] = title
		var reward := _label(p, Vector2(296, 4), Vector2(104, 20), 14, C_GOOD)
		reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		reward.text = "+" + career.money_text(float(g["reward"]))
		r["reward"] = reward
		var desc := _label(p, Vector2(32, 25), Vector2(222, 32), 11, C_DIM)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.max_lines_visible = 2
		desc.text = str(g["desc"])
		r["desc"] = desc
		var prog := _label(p, Vector2(256, 40), Vector2(144, 17), 12)
		prog.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r["progress"] = prog
		rows[id] = r
	_turn()
	move_child(canvas, get_child_count() - 1)


# Which three tiers are on show: the first unfinished one on the left, as far along as there are three to show.
func _first_page() -> int:
	if career == null or career.TIERS.size() <= COL_X.size():
		return 0
	var last: int = career.TIERS.size() - COL_X.size()
	for i in last:
		for g in career.GOALS:
			if str(g["tier"]) == str(career.TIERS[i]) and not career.is_done(str(g["id"])):
				return i
	return last


func _turn() -> void:
	var last: int = career.TIERS.size() - COL_X.size()
	page = clampi(page, 0, maxi(0, last))
	for h in heads:
		var head: Label = h
		var col: int = int(head.get_meta("tier")) - page
		head.visible = col >= 0 and col < COL_X.size()
		head.position.x = COL_X[clampi(col, 0, COL_X.size() - 1)]
	for id in rows:
		var p: Panel = rows[id]["panel"]
		var col: int = int(p.get_meta("tier")) - page
		p.visible = col >= 0 and col < COL_X.size()
		p.position.x = COL_X[clampi(col, 0, COL_X.size() - 1)]
	btn_page.visible = last > 0
	btn_page.text = "Later goals  >" if page < last else "<  Earlier goals"


# Turn to a page: 0 for the first three tiers, one further along for each after that.
func show_page(n: int) -> void:
	page = n
	_turn()
	_refresh()


func _on_page() -> void:
	page = page + 1 if page < career.TIERS.size() - COL_X.size() else 0
	_turn()
	_refresh()


# ---------------------------------------------------------------- refresh
func _refresh() -> void:
	if career == null:
		return
	marks = []
	var have: int = career.anchors()
	var rk: int = career.rank()
	var next_at: int = career.next_rank_at()
	lbl_title.text = "Career: %s" % career.rank_name()
	var fill := 1.0
	if next_at < 0:
		lbl_anchors.text = "%d anchors. Top of the ladder: nobody left to salute." % have
	else:
		var need: int = next_at - have
		lbl_anchors.text = "%d anchor%s  -  %d more for %s" % [have, "" if have == 1 else "s", need, career.rank_name_at(rk + 1)]
		var base: int = career.rank_at(rk)
		fill = clampf(float(have - base) / maxf(1.0, float(next_at - base)), 0.0, 1.0)
	bar_fill.size.x = (BAR.size.x - 4.0) * fill
	for i in ladder.size():
		var cell: Dictionary = ladder[i]
		var c: Panel = cell["panel"]
		c.add_theme_stylebox_override("panel", sb["rank_now"] if i == rk else (sb["rank_held"] if i < rk else sb["rank"]))
		var col: Color = C_GOLD if i == rk else (C_GOOD if i < rk else C_FAINT)
		var name_lbl: Label = cell["name"]
		name_lbl.add_theme_color_override("font_color", col)
		var at_lbl: Label = cell["at"]
		at_lbl.add_theme_color_override("font_color", col)
		marks.append({"kind": "anchor", "pos": c.position + Vector2(c.size.x - 14.0, 12.0), "count": 1, "color": col})

	var total := 0
	var finished := 0
	for g in career.goals_view(stats):
		var id: String = str(g["id"])
		if not rows.has(id):
			continue
		total += 1
		var is_done: bool = bool(g["done"])
		if is_done:
			finished += 1
		var r: Dictionary = rows[id]
		var p: Panel = r["panel"]
		p.add_theme_stylebox_override("panel", sb["row_done"] if is_done else sb["row"])
		var title: Label = r["title"]
		title.add_theme_color_override("font_color", C_FAINT if is_done else C_GOLD)
		var desc: Label = r["desc"]
		desc.add_theme_color_override("font_color", C_FAINT if is_done else C_DIM)
		var reward: Label = r["reward"]
		reward.text = ("Paid " if is_done else "+") + career.money_text(float(g["reward"]))
		reward.add_theme_color_override("font_color", C_FAINT if is_done else C_GOOD)
		var prog: Label = r["progress"]
		prog.text = str(g["progress"])
		prog.add_theme_color_override("font_color", C_GOOD if is_done else UITheme.CREAM)
		if not p.visible:
			continue
		marks.append({"kind": "tick", "pos": p.position + Vector2(8, 6), "on": is_done})
		marks.append({"kind": "anchor", "pos": p.position + Vector2(ROW_W - 14.0, 32.0), "count": int(g["anchors"]), "color": C_FAINT if is_done else C_GOLD})

	lbl_summary.text = "%d of %d goals done. Bonuses paid so far: %s." % [finished, total, career.money_text(career.total_rewards())]
	if int(stats.get("charters_won", 0)) + int(stats.get("charters_lost", 0)) > 0:      # the running tally of commissions (scripts/charters.gd)
		lbl_summary.text += " Charters kept: %d of %d, for %s." % [int(stats["charters_won"]), int(stats["charters_won"]) + int(stats["charters_lost"]), career.money_text(float(stats["charters_fees"]))]
	var hints: PackedStringArray = PackedStringArray()
	for g in career.next_goals(stats, 3):
		hints.append("%s (%s)" % [str(g["title"]), str(g["progress"])])
	if hints.is_empty():
		lbl_hint.text = "Every goal done. Head office has run out of things to ask for, and is quietly alarmed."
	else:
		lbl_hint.text = "Within reach: " + ",  ".join(hints)
	lbl_summary.size.x = RACK_X - 44.0 if stats.has("pennants") else 1000.0
	lbl_hint.size.x = lbl_summary.size.x
	canvas.queue_redraw()


# ---------------------------------------------------------------- drawing
const RACK_X := 812.0            # the rail of pennants, in the foot of the page


func _draw_marks() -> void:
	if stats.has("pennants"):      # the Gazette's Season (scripts/season.gd): the ones won in their colours, the rest as empty places
		Pennants.rack(canvas, Vector2(RACK_X, 699), stats["pennants"], 1.0, 27.0)
		canvas.draw_string(ThemeDB.fallback_font, Vector2(RACK_X, 744), "Pennants: %d of 8" % (stats["pennants"] as Array).size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UITheme.MUTED)
	for m in marks:
		var pos: Vector2 = m["pos"]
		if m["kind"] == "tick":
			var on: bool = m["on"]
			var box := Rect2(pos, Vector2(16, 16))
			canvas.draw_rect(box, UITheme.TEAL if on else UITheme.DEEP)
			canvas.draw_rect(box, C_GOOD if on else UITheme.BTN_EDGE, false, 1.0)
			if on:
				canvas.draw_polyline(PackedVector2Array([pos + Vector2(3.5, 8.5), pos + Vector2(6.5, 11.5), pos + Vector2(12.5, 4.5)]), UITheme.CREAM, 2.0)
		else:
			var color: Color = m["color"]
			var count: int = m["count"]
			for k in count:
				_draw_anchor(pos - Vector2(14.0 * float(k), 0.0), color)


# A little anchor, about 11 px wide and 12 tall, centred on `c`.
func _draw_anchor(c: Vector2, color: Color) -> void:
	canvas.draw_arc(c + Vector2(0, -4.5), 1.6, 0.0, TAU, 12, color, 1.2)
	canvas.draw_line(c + Vector2(0, -3), c + Vector2(0, 5.5), color, 1.4)
	canvas.draw_line(c + Vector2(-3, -1), c + Vector2(3, -1), color, 1.4)
	canvas.draw_arc(c + Vector2(0, 1), 4.5, 0.15, PI - 0.15, 12, color, 1.4)


# ---------------------------------------------------------------- input
func _on_done() -> void:
	close()
	closed.emit()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
