extends Control
# Cruise Shipulator - the Dry Dock's second page: the follies.
#
# Laid over the rows of upgrades by scripts/refit_panel.gd, which keeps the header, the
# funds, the footer and Done. On top is what the Shipping Gazette thinks of the ship
# (scripts/stars.gd), since two of the five wait for its stars; then one row for each
# folly with its picture, what it does, what it costs and a Buy button.
# scripts/follies.gd owns the catalogue and does the buying; this only shows it.

const UITheme = preload("res://scripts/ui_theme.gd")
const ShelfButton = preload("res://scripts/shelf_button.gd")

const AT := Vector2(0, 58)
const SIZE := Vector2(1280, 627)
const STRIP := Rect2(16, 2, 1248, 58)
const ROW_X := 16.0
const ROW_Y := 68.0
const ROW_W := 1248.0
const ROW_H := 104.0
const ROW_PITCH := 110.0
const ICON := Rect2(8, 6, 150, 92)
const SUB := "Things no ship needs, fitted by people who quite agree. No refunds here either."

var g
var rows := {}                 # folly id -> Dictionary of that row's controls
var strip: Panel
var lbl_stars: Label
var lbl_next: Label
var star_row: Control
var sb := {}
var funds := -1.0               # the money the header was last told about


class Picture extends Control:
	# One folly, drawn as it is on the ship, on a square of sea.
	const FV = preload("res://scripts/follies_view.gd")
	const RoomArt = preload("res://scripts/room_art.gd")
	var id := ""
	var owned := false
	var t := 0.0

	func _process(delta: float) -> void:
		if is_visible_in_tree():
			t += delta
			queue_redraw()

	func _draw() -> void:
		RoomArt.box(self, Rect2(Vector2.ZERO, size), Color(0.13, 0.5, 0.64) if owned else Color(0.1, 0.3, 0.42), 6, Color(0.89, 0.69, 0.29) if owned else Color(0.25, 0.44, 0.6), 2)
		var mid: Vector2 = size / 2.0
		match id:
			"barge":
				draw_set_transform(mid + Vector2(0, 2), 0.0, Vector2(1.45, 1.45))
				FV.barge(self, Vector2.ZERO, t, owned, Vector2(-52, -20))
			"taps":
				# a Toilets, as seen by somebody who paid for the taps
				draw_set_transform(mid + Vector2(-63, -52), 0.0, Vector2(2.1, 2.1))
				RoomArt.room(self, "toilet", Vector2.ZERO, Vector2(60, 60), Color(0.55, 0.8, 0.85), 0)
				FV.taps(self, Vector2.ZERO, t)
			"helipad":
				draw_set_transform(mid + Vector2(8, -2), 0.0, Vector2(1.1, 1.1))
				FV.helipad(self, Vector2.ZERO, t, true, Vector2(-52, 44))
			"orchestra":
				# the stage end of a Theatre, with the band in the wings
				draw_set_transform(Vector2(mid.x - 66.0, -9), 0.0, Vector2(0.88, 0.88))
				RoomArt.room(self, "theatre", Vector2.ZERO, Vector2(150, 120), Color(0.6, 0.25, 0.55), 0)
				FV.orchestra(self, Vector2.ZERO, t, true)
			"funnel":
				draw_set_transform(mid + Vector2(0, 3), 0.0, Vector2(1.75, 1.75))
				FV.funnel(self, Vector2.ZERO, t)
		draw_set_transform(Vector2.ZERO)
		# the frame again, over whatever the picture ran up to the edge with
		RoomArt.box(self, Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0), 6, Color(0.89, 0.69, 0.29) if owned else Color(0.25, 0.44, 0.6), 2)


class StarRow extends Control:
	var g

	func _draw() -> void:
		if g != null:
			g.gazette.draw_stars(self, Vector2(10, 11), g.gazette.stars if g.gazette.on else 0, 9.5, 23.0)


func setup(game) -> void:
	g = game
	position = AT
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	sb["row"] = UITheme.row()
	sb["row_done"] = UITheme.row("done")
	var back := ColorRect.new()
	back.color = Color(0.031, 0.082, 0.133)
	back.size = SIZE
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	strip = Panel.new()
	strip.position = STRIP.position
	strip.size = STRIP.size
	strip.add_theme_stylebox_override("panel", UITheme.row("well"))
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip)
	var head := _label(strip, Vector2(14, 6), Vector2(170, 22), 15, UITheme.BRASS)
	head.text = "The Shipping Gazette"
	star_row = StarRow.new()
	star_row.g = g
	star_row.position = Vector2(180, 6)
	star_row.size = Vector2(118, 22)
	star_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(star_row)
	lbl_stars = _label(strip, Vector2(306, 7), Vector2(920, 20), 13)
	lbl_next = _label(strip, Vector2(14, 31), Vector2(1220, 20), 13, UITheme.MUTED)
	var list: Array = g.follies.LIST
	for i in list.size():
		var f: Dictionary = list[i]
		var id: String = f["id"]
		var p := Panel.new()
		p.position = Vector2(ROW_X, ROW_Y + ROW_PITCH * i)
		p.size = Vector2(ROW_W, ROW_H)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(p)
		var r := {"panel": p}
		var pic := Picture.new()
		pic.id = id
		pic.position = ICON.position
		pic.size = ICON.size
		pic.clip_contents = true
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(pic)
		r["pic"] = pic
		var name_lbl := _label(p, Vector2(172, 6), Vector2(250, 28), 19, UITheme.BRASS)
		name_lbl.text = str(f["name"])
		r["gate"] = _label(p, Vector2(430, 12), Vector2(400, 20), 12, UITheme.FAINT)
		var blurb := _label(p, Vector2(172, 36), Vector2(890, 20), 13, UITheme.MUTED)
		blurb.text = str(f["blurb"])
		_label(p, Vector2(172, 62), Vector2(40, 20), 13, UITheme.FAINT).text = "Does"
		var does := _label(p, Vector2(216, 62), Vector2(850, 36), 13, UITheme.TEAL_LT)
		does.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		does.clip_text = false
		does.text = str(f["does"])
		r["does"] = does
		var rule := ColorRect.new()
		rule.position = Vector2(1078, 10)
		rule.size = Vector2(1, ROW_H - 20.0)
		rule.color = Color(1, 1, 1, 0.08)
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(rule)
		var cost := _label(p, Vector2(1088, 5), Vector2(148, 28), 19)
		cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cost.text = money(float(f["cost"]))
		r["cost"] = cost
		var b := Button.new()
		b.clip_text = true
		b.text = "Buy"
		b.position = Vector2(1088, 36)
		b.size = Vector2(148, 38)
		b.add_theme_font_size_override("font_size", 16)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_on_buy.bind(id))
		p.add_child(b)
		r["buy"] = b
		var why := _label(p, Vector2(1088, 78), Vector2(148, 20), 12, UITheme.CORAL_LT)
		why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		r["why"] = why
		rows[id] = r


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


static func money(v: float) -> String:
	return "$" + ShelfButton.commas(int(v))


func _process(_delta: float) -> void:
	# The funds in the header are the dock's; if the money moves while this page is up, it is told.
	if g != null and is_visible_in_tree() and g.money != funds:
		g.refit_panel.refresh(g.money)


func refresh() -> void:
	if g == null:
		return
	funds = g.money
	var gz = g.gazette
	lbl_stars.text = "gives her %s.%s" % [gz.name_of(gz.stars), gz.fare_words()] if gz.on else "is not printing today."
	lbl_next.text = (gz.next_wants(g) if gz.at_risk(g) == "" else gz.at_risk(g)) if gz.on else ""      # what she is about to lose comes before what she might gain
	lbl_next.add_theme_color_override("font_color", UITheme.MUTED if not gz.on or gz.at_risk(g) == "" else UITheme.CORAL_LT)
	star_row.queue_redraw()
	for id in rows:
		var r: Dictionary = rows[id]
		var f: Dictionary = g.follies.get_folly(id)
		var why: String = g.follies.block_reason(g, id)
		var have: bool = g.follies.has(id)
		(r["panel"] as Panel).add_theme_stylebox_override("panel", sb["row_done"] if have else sb["row"])
		r["pic"].owned = have
		var gate: Label = r["gate"]
		var need: int = int(f["stars"])
		gate.text = "" if need == 0 else "For a ship with %s" % gz.name_of(need)
		gate.add_theme_color_override("font_color", UITheme.FAINT if have or gz.stars >= need else UITheme.CORAL_LT)
		var cost: Label = r["cost"]
		cost.add_theme_color_override("font_color", UITheme.FAINT if have else (UITheme.CREAM if why == "" else UITheme.CORAL_LT))
		var b: Button = r["buy"]
		b.disabled = why != "" or not g.follies.on
		b.text = "Fitted" if have else "Buy"
		b.tooltip_text = why
		var why_lbl: Label = r["why"]
		why_lbl.text = why
		why_lbl.add_theme_color_override("font_color", UITheme.TEAL_LT if have else UITheme.CORAL_LT)


func spent_text() -> String:
	return "Spent on follies so far: %s" % money(g.follies.spent())


func footer(summary: Label, hint: Label) -> void:
	# What the Dry Dock's footer says while this page is up.
	var n: int = g.follies.count()
	var all: int = (g.follies.LIST as Array).size()
	summary.text = "No follies yet. The ship is, for the moment, entirely sensible." if n == 0 else "%d of %d follies fitted, for %s. Not one of them was necessary." % [n, all, money(g.follies.spent())]
	var can := 0
	for id in rows:
		if g.follies.block_reason(g, id) == "":
			can += 1
	if n == all:
		hint.text = "Every folly there is. The yard has started inventing new ones, and will be in touch."
	elif can == 0:
		hint.text = "Nothing here is within reach yet: some want money, and some want the Gazette's stars as well."
	else:
		hint.text = "%d within reach. A folly is for ever, like an upgrade, and about as refundable." % can


func _on_buy(id: String) -> void:
	if g.follies.buy(g, id):
		g.refit_panel.refresh(g.money)


func _gui_input(_e: InputEvent) -> void:
	accept_event()
