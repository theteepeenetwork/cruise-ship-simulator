extends Control
# Cruise Shipulator - the Dry Dock's third page: a new command.
#
# Laid over the rows of upgrades by scripts/refit_panel.gd, like the follies. On top is how far off a new command is, in
# money and in stars, from the first day; under it the three hulls the yard has, with what each gives and what each takes.
# Choosing one turns the page into the handover: what comes along, what stays, and which three of the crew. "Retire her" is
# the first yes and the card over it is the second; only that one does anything, by scripts/hall.gd's hand_over().

const UITheme = preload("res://scripts/ui_theme.gd")
const Hulls = preload("res://scripts/hulls.gd")
const HullArt = preload("res://scripts/hull_art.gd")
const Roster = preload("res://scripts/roster.gd")

const AT := Vector2(0, 58)
const SIZE := Vector2(1280, 627)
const SUB := "One ship at a time. The next one starts empty, and so does her till."
const CARD_W := 405.0

var g
var hull := ""                  # the one chosen: "" while the three are on show
var picked: Array = []          # the crew coming along
var funds := -1.0
var problem := ""               # why the last handover did not happen
var lbl_far: Label
var bar_money: ProgressBar
var lbl_money: Label
var stars_row: Control
var lbl_stars: Label
var btn_hall: Button
var shelf: Control              # the three hulls
var cards := {}                 # hull -> {btn, why, panel}
var sheet: Control              # the handover
var old_pic
var new_pic
var lbl_sheet: Label
var lbl_new: Label
var lbl_comes: Label
var lbl_stays: Label
var lbl_also: Label
var lbl_hands: Label
var hands_box: GridContainer
var hand_buttons := {}          # crew -> Button
var btn_retire: Button
var btn_back: Button
var lbl_problem: Label
var ask: ColorRect              # the second yes
var lbl_ask: Label
var btn_yes: Button
var btn_no: Button


class Portrait extends Control:
	const Art = preload("res://scripts/hull_art.gd")
	var hull := ""
	var framed := false
	var t := 0.0

	func _process(delta: float) -> void:
		if is_visible_in_tree():
			t += delta
			queue_redraw()

	func _draw() -> void:
		Art.side(self, hull, Rect2(Vector2.ZERO, size), t, framed)


class Stars extends Control:
	const Paint = preload("res://scripts/ui_theme.gd")
	var g
	var wanted := 4      # a line under as many as it takes

	func _draw() -> void:
		if g != null:
			g.gazette.draw_stars(self, Vector2(10, 11), g.gazette.stars if g.gazette.on else 0, 9.5, 23.0)
			draw_line(Vector2(1, 23), Vector2(19.0 + 23.0 * (wanted - 1), 23), Paint.BRASS, 2.0)


static func portrait(parent: Control, id: String, at: Rect2, framed: bool = false) -> Control:
	var p := Portrait.new()
	p.hull = id
	p.framed = framed
	p.position = at.position
	p.size = at.size
	p.clip_contents = true
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


func setup(game) -> void:
	g = game
	position = AT
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	var back := ColorRect.new()
	back.color = Color(0.031, 0.082, 0.133)
	back.size = SIZE
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	_build_strip()
	_build_shelf()
	_build_sheet()
	_build_ask()
	visibility_changed.connect(func():      # the page was turned or the dock closed: nothing is half agreed to next time
		if not visible:
			hull = ""
			picked = []
			problem = ""
			ask.visible = false)


# ---------------------------------------------------------------- building
func _label(parent: Control, pos: Vector2, sz: Vector2, font_size: int, color: Color = UITheme.CREAM, wrap: bool = false) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = sz
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", 1)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, at: Rect2, handler: Callable, font_size: int = 15) -> Button:
	var b := Button.new()
	b.clip_text = true
	b.text = text
	b.position = at.position
	b.size = at.size
	b.add_theme_font_size_override("font_size", font_size)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(handler)
	parent.add_child(b)
	return b


func _panel(parent: Control, at: Rect2, kind: String = "") -> Panel:
	var p := Panel.new()
	p.position = at.position
	p.size = at.size
	p.add_theme_stylebox_override("panel", UITheme.row(kind))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


func _build_strip() -> void:
	var strip := _panel(self, Rect2(16, 2, 1248, 74), "well")
	_label(strip, Vector2(14, 6), Vector2(260, 24), 17, UITheme.BRASS).text = "Your next command"
	lbl_far = _label(strip, Vector2(14, 34), Vector2(380, 36), 12, UITheme.MUTED, true)
	_label(strip, Vector2(410, 8), Vector2(110, 20), 13, UITheme.FAINT).text = "In the till"
	bar_money = ProgressBar.new()
	bar_money.position = Vector2(500, 10)
	bar_money.size = Vector2(300, 16)
	bar_money.show_percentage = false
	bar_money.max_value = 1.0
	bar_money.step = 0.0
	bar_money.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(bar_money)
	lbl_money = _label(strip, Vector2(812, 8), Vector2(260, 20), 13)
	_label(strip, Vector2(410, 42), Vector2(110, 20), 13, UITheme.FAINT).text = "The Gazette"
	stars_row = Stars.new()
	stars_row.g = g
	stars_row.position = Vector2(500, 40)
	stars_row.size = Vector2(118, 22)
	stars_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(stars_row)
	lbl_stars = _label(strip, Vector2(630, 42), Vector2(440, 20), 13)
	btn_hall = _button(strip, "Hall of Ships", Rect2(1088, 18, 148, 38), _on_hall)


func _build_shelf() -> void:
	shelf = Control.new()
	shelf.size = SIZE
	shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shelf)
	for i in Hulls.FOR_SALE.size():
		var id: String = Hulls.FOR_SALE[i]
		var h: Dictionary = Hulls.find(id)
		var p := _panel(shelf, Rect2(16.0 + i * (CARD_W + 16.5), 86, CARD_W, 530))
		portrait(p, id, Rect2(12, 12, CARD_W - 24.0, 172))
		_label(p, Vector2(14, 192), Vector2(CARD_W - 28.0, 30), 21, UITheme.BRASS).text = str(h["name"])
		_label(p, Vector2(14, 222), Vector2(CARD_W - 28.0, 20), 13, UITheme.MUTED).text = str(h["kind"])
		_label(p, Vector2(14, 250), Vector2(CARD_W - 28.0, 40), 13, UITheme.CREAM, true).text = str(h["line"])
		_label(p, Vector2(14, 304), Vector2(100, 20), 13, UITheme.FAINT).text = "Gives"
		_label(p, Vector2(70, 304), Vector2(CARD_W - 84.0, 44), 14, UITheme.TEAL_LT, true).text = "\n".join(PackedStringArray(h["gives"]))
		_label(p, Vector2(14, 364), Vector2(100, 20), 13, UITheme.FAINT).text = "Takes"
		_label(p, Vector2(70, 364), Vector2(CARD_W - 84.0, 66), 14, UITheme.CORAL_LT, true).text = "\n".join(PackedStringArray(h["takes"]))
		var b := _button(p, "Choose her", Rect2(14, 440, CARD_W - 28.0, 44), choose.bind(id), 17)
		var why := _label(p, Vector2(14, 492), Vector2(CARD_W - 28.0, 22), 13, UITheme.CORAL_LT)
		why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cards[id] = {"btn": b, "why": why, "panel": p}


func _build_sheet() -> void:
	sheet = Control.new()
	sheet.size = SIZE
	sheet.visible = false
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sheet)
	var left := _panel(sheet, Rect2(16, 86, 300, 530))
	_label(left, Vector2(14, 8), Vector2(272, 20), 13, UITheme.FAINT).text = "Retires to the Hall"
	old_pic = portrait(left, "", Rect2(14, 30, 272, 136), true)
	lbl_sheet = _label(left, Vector2(14, 172), Vector2(272, 62), 13, UITheme.CREAM, true)
	_label(left, Vector2(14, 246), Vector2(272, 20), 13, UITheme.FAINT).text = "Takes her place"
	new_pic = portrait(left, "", Rect2(14, 268, 272, 136))
	lbl_new = _label(left, Vector2(14, 410), Vector2(272, 80), 13, UITheme.CREAM, true)
	var mid := _panel(sheet, Rect2(326, 86, 436, 440))
	_label(mid, Vector2(16, 10), Vector2(400, 24), 17, UITheme.TEAL_LT).text = "Comes with you"
	lbl_comes = _label(mid, Vector2(16, 38), Vector2(404, 130), 14, UITheme.CREAM, true)
	_label(mid, Vector2(16, 180), Vector2(400, 24), 17, UITheme.CORAL_LT).text = "Stays with her, for good"
	lbl_stays = _label(mid, Vector2(16, 208), Vector2(404, 130), 14, UITheme.CREAM, true)
	lbl_also = _label(mid, Vector2(16, 348), Vector2(404, 80), 13, UITheme.CORAL_LT, true)
	var right := _panel(sheet, Rect2(772, 86, 492, 440))
	lbl_hands = _label(right, Vector2(16, 10), Vector2(460, 24), 17, UITheme.BRASS)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(12, 42)
	scroll.size = Vector2(470, 388)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	hands_box = GridContainer.new()
	hands_box.columns = 2
	hands_box.add_theme_constant_override("h_separation", 6)
	hands_box.add_theme_constant_override("v_separation", 6)
	scroll.add_child(hands_box)
	var foot := _panel(sheet, Rect2(326, 536, 938, 80), "well")
	lbl_problem = _label(foot, Vector2(16, 10), Vector2(520, 62), 13, UITheme.MUTED, true)
	btn_back = _button(foot, "Keep her", Rect2(556, 18, 160, 44), back_to_shelf, 16)
	btn_retire = _button(foot, "Retire her...", Rect2(730, 18, 192, 44), _on_retire, 16)


func _build_ask() -> void:
	# The second yes: a card in the middle of the screen, and nothing else to press.
	ask = ColorRect.new()
	ask.color = Color(0, 0, 0, 0.72)
	ask.position = -AT
	ask.size = Vector2(1280, 764)
	ask.mouse_filter = Control.MOUSE_FILTER_STOP
	ask.visible = false
	add_child(ask)
	var p := Panel.new()
	p.position = Vector2(340, 240)
	p.size = Vector2(600, 270)
	ask.add_child(p)
	var head := _label(p, Vector2(24, 16), Vector2(552, 32), 21, UITheme.BRASS)
	head.text = "Hand her over?"
	lbl_ask = _label(p, Vector2(24, 56), Vector2(552, 130), 15, UITheme.CREAM, true)
	btn_no = _button(p, "No, keep her", Rect2(24, 206, 260, 46), _on_no, 16)
	btn_yes = _button(p, "Yes, hand her over", Rect2(316, 206, 260, 46), _on_yes, 16)
	UITheme.primary(btn_yes)


# ---------------------------------------------------------------- what is on show
func _process(_delta: float) -> void:
	if g == null:
		return
	if is_visible_in_tree() and g.money != funds:
		g.refit_panel.refresh(g.money)


static func money(v: float) -> String:
	return preload("res://scripts/hall.gd").money(v)


func refresh() -> void:
	if g == null:
		return
	var hall = g.hall
	funds = g.money
	if hull != "" and hall.block_reason(g) != "":
		hull = ""
	bar_money.value = clampf(g.money / hall.PRICE, 0.0, 1.0)
	lbl_money.text = "%s of %s" % [money(minf(maxf(0.0, floorf(g.money)), hall.PRICE)), money(hall.PRICE)]
	lbl_money.add_theme_color_override("font_color", UITheme.TEAL_LT if g.money >= hall.PRICE else UITheme.CREAM)
	var stars: int = g.gazette.stars
	var wanted: int = hall.stars_wanted()
	var of_them: String = g.gazette.name_of(wanted)
	lbl_stars.text = "She has %s of the %s it takes" % [g.gazette.name_of(stars).get_slice(" ", 0), of_them.get_slice(" ", 0)] if stars < wanted else "She has %s: enough" % g.gazette.name_of(stars)
	lbl_stars.add_theme_color_override("font_color", UITheme.TEAL_LT if stars >= wanted else UITheme.CREAM)
	stars_row.wanted = wanted
	stars_row.queue_redraw()
	var ready: bool = hall.ready(g)
	lbl_far.text = "The yard will hand one over today. There is no hurry, and no need: she sails on for as long as you like." if ready else "%s and %s, both on the same day. Optional: a career is quite complete without one." % [of_them.capitalize().replace(" S", " s"), money(hall.PRICE)]
	btn_hall.disabled = hall.ships.is_empty()
	btn_hall.tooltip_text = "Nobody has retired yet." if hall.ships.is_empty() else ""
	var why: String = hall.block_reason(g)
	for id in cards:
		var here: bool = id == g.hull
		cards[id]["btn"].disabled = here or why != ""
		cards[id]["btn"].text = "You are standing on her" if here else "Choose her"
		cards[id]["why"].text = "" if here else why
	shelf.visible = hull == ""
	sheet.visible = hull != ""
	if hull == "":
		ask.visible = false
	else:
		_fill_sheet()


func _fill_sheet() -> void:
	var hall = g.hall
	var e: Dictionary = hall.entry(g)
	old_pic.hull = g.hull
	new_pic.hull = hull
	lbl_sheet.text = "%s, after %d cruises. Best rating %d, %s, %d pennant%s." % [Hulls.title(g.hull), int(e["cruises"]), roundi(float(e["rating"])), g.gazette.name_of(int(e["stars"])), (e["pennants"] as Array).size(), "" if (e["pennants"] as Array).size() == 1 else "s"]
	var rep: float = minf(100.0, float(Hulls.find(hull)["rep"]) + (hall.NAME_HELPS if hall.owed_after(g) else 0.0))
	lbl_new.text = "%s. Starts at %d reputation%s, with an empty deck%s." % [Hulls.title(hull), int(rep), ", five of it for the five stars in the Hall" if hall.owed_after(g) else "", " on each floor and two lifts between them" if bool(Hulls.find(hull)["fitted"]) else ""]
	lbl_comes.text = "-  " + "\n-  ".join(PackedStringArray(hall.comes(g)))
	lbl_stays.text = "-  " + "\n-  ".join(PackedStringArray(hall.STAYS))
	lbl_also.text = hall.also_stays(g)
	for c in hand_buttons:
		hand_buttons[c].set_pressed_no_signal(picked.has(c))
	var want: int = hall.hands_wanted(g)
	lbl_hands.text = "Three of the crew: %d of %d picked" % [picked.size(), want] if want == hall.HANDS else ("Nobody aboard to bring" if want == 0 else "The crew: %d of %d picked" % [picked.size(), want])
	btn_retire.disabled = picked.size() != want
	lbl_problem.text = problem if problem != "" else "A copy of your save is written first, to a file of its own that nothing writes over. You can load it from the Ship's Log whenever you miss her. If the copy cannot be written, nothing is handed over."
	lbl_problem.add_theme_color_override("font_color", UITheme.CORAL_LT if problem != "" else UITheme.MUTED)


func choose(id: String) -> void:
	if g.hall.block_reason(g) != "" or not g.hall.offers(g).has(id):
		return
	hull = id
	picked = []
	problem = ""
	hand_buttons = {}
	for old in hands_box.get_children():
		hands_box.remove_child(old)
		old.queue_free()
	var list: Array = g.crew.duplicate()
	list.sort_custom(func(a, b): return a.trips > b.trips if a.trips != b.trips else a.name < b.name)      # the longest serving first: they are who a captain takes
	for c in list:
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(224, 46)
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 12)
		b.icon = Roster.portrait(c.face)
		if b.icon != null:
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 36)
			for state in ["icon_pressed_color", "icon_hover_color", "icon_hover_pressed_color"]:      # the theme inks a pressed button's icon, which is no way to treat a face
				b.add_theme_color_override(state, Color.WHITE)
		var n: int = Roster.stripes_for(c.trips)
		b.text = "%s\n%s, %s" % [c.name if c.name != "" else "Somebody", Roster.job_name(c.role), "%d stripe%s" % [n, "" if n == 1 else "s"] if n > 0 else "no stripes yet"]
		b.tooltip_text = "%s. $%d a day.%s" % [Roster.PACE_WORDS[clampi(c.pace, 1, 5) - 1], int(c.wage), " " + Roster.trait_name(c.trait_id) + "." if c.trait_id != "" else ""]
		b.pressed.connect(pick.bind(c))
		hands_box.add_child(b)
		hand_buttons[c] = b
	g.refit_panel.refresh(g.money)


func pick(c) -> void:
	if picked.has(c):
		picked.erase(c)
	elif picked.size() < g.hall.hands_wanted(g):
		picked.append(c)
	_fill_sheet()


func back_to_shelf() -> void:
	hull = ""
	picked = []
	problem = ""
	ask.visible = false
	if is_visible_in_tree():
		g.refit_panel.refresh(g.money)


func _on_retire() -> void:
	if picked.size() != g.hall.hands_wanted(g):
		return
	var names: Array = picked.map(func(c): return c.name)
	lbl_ask.text = "%s retires today, with every room, every refit and the %s in the till. You keep %s, %syour rank and what hangs from it, and start again on the %s.\n\nHer copy is written first. Without one, this stops here." % [
		Hulls.title(g.hull), money(floorf(g.money)), money(g.hall.START), "" if names.is_empty() else ", ".join(PackedStringArray(names)) + ", ", Hulls.title(hull)]
	ask.visible = true


func _on_no() -> void:
	ask.visible = false


func _on_yes() -> void:
	ask.visible = false
	var went: String = g.hall.hand_over(g, hull, picked)
	if went != "":
		problem = went
		_fill_sheet()
		return
	hull = ""      # the dock is closed: the new ship is outside
	picked = []
	problem = ""


func _on_hall() -> void:
	g.hall.panel.open()


func spent_text() -> String:
	var n: int = g.hall.ships.size()
	return "Ships in the Hall: %d" % n


func footer(summary: Label, hint: Label) -> void:
	var hall = g.hall
	if hull != "":
		summary.text = "Choosing is free. Nothing happens until you have said yes twice."
		hint.text = "Pick the crew, read both lists, then Retire her. The question after that is the one that counts."
	elif hall.ready(g):
		summary.text = "The yard has %s hulls and a pen. You need neither." % ("three" if hall.offers(g).size() == 3 else "two")
		hint.text = "Choose one to see exactly what would come with you and what would not."
	else:
		summary.text = "Not yet: %s." % hall.block_reason(g).to_lower() if hall.block_reason(g) != "" else ""
		hint.text = "Whatever is in the till above $20,000 stays with the old ship, so there is no saving up past the price."


func _gui_input(_e: InputEvent) -> void:
	accept_event()
