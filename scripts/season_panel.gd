extends Control
# Cruise Shipulator - the Gazette's Season on the desk: two cards to pick from, or the one being sailed for with how it
# stands, and the rail of pennants under either. Built in code. The rules and the words are in scripts/season.gd.
#
# It opens by itself when new cards come (pending), but only once the captain has put down whatever else the post brought.

const Season = preload("res://scripts/season.gd")
const Pennants = preload("res://scripts/pennants.gd")
const UITheme = preload("res://scripts/ui_theme.gd")

const SCREEN := Vector2(1280, 764)
const CARD_W := 800.0
const TEXT_W := CARD_W - 48.0
const SLIP_W := 366.0


class Art extends Control:
	# One big pennant, or (id "") the rail with all eight.
	var id := ""
	var won: Array = []
	var t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if is_visible_in_tree():
			t += delta
			queue_redraw()

	func _draw() -> void:
		if id != "":
			Pennants.flag(self, Vector2(size.x / 2.0, 4), id, t, 2.6)
		else:
			Pennants.rack(self, Vector2(4, 5), won, 1.35, 40.0, t)


var g = null
var pending := false
var asking := false             # Give it up has been pressed once
var card: PanelContainer
var lbl_kicker: Label
var lbl_title: Label
var lbl_intro: Label
var row_cards: HBoxContainer
var rail: Art
var lbl_rail: Label
var row_answer: HBoxContainer
var btn_give_up: Button
var btn_close: Button
var picks: Array = []           # the Pick buttons, left to right


func _init() -> void:
	size = SCREEN
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UITheme.build()
	visible = false
	_build()


func _process(_delta: float) -> void:
	if pending and not visible and g != null and g.phase == g.PH_PORT and not g.modal_open() and g.open_panel_name() == "" and g.tool == "":
		pending = false
		g.sfx("charter")
		show_season()


func show_season() -> void:
	var s = g.season
	pending = false
	asking = false
	picks = []
	for child in row_cards.get_children():
		row_cards.remove_child(child)
		child.queue_free()
	var c: Dictionary = s.current()
	if not c.is_empty():
		lbl_kicker.text = "THE GAZETTE'S SEASON"
		lbl_title.text = str(c["title"])
		lbl_intro.text = "Cruise %d of %d. Win it and it is %s and the pennant; lose it, and it has cost you the time." % [mini(s.log.size() + 1, s.CRUISES), s.CRUISES, g.charters.cash(s.PRIZE)]
		_slip(c, false, TEXT_W)
	elif not s.offers.is_empty():
		lbl_kicker.text = "THE SHIPPING GAZETTE  -  SPORTING PAGES"
		lbl_title.text = "The Gazette's Season"
		lbl_intro.text = "Pick a card, Captain. Five cruises under it: win, and there is %s and a pennant to fly. Lose, and nobody will send you a bill. The ratings wanted go by how she has been doing lately." % g.charters.cash(s.PRIZE)
		for id in s.offers:
			_slip(s.written(s.find(str(id)), s.ask_now(g, s.find(str(id)))), g.phase == g.PH_PORT, SLIP_W)
	else:
		lbl_kicker.text = "THE GAZETTE'S SEASON"
		lbl_title.text = "Nothing on the desk"
		lbl_intro.text = "Two cards come with the next homecoming. Each is five cruises, %s and a pennant." % g.charters.cash(s.PRIZE)
	rail.won = s.pennants
	lbl_rail.text = "No pennants yet. The rail is up, which is a start." if s.pennants.is_empty() else ("%d of %d pennants%s" % [s.pennants.size(), s.CARDS.size(), ". They fly off the starboard bow." if s.pennants.size() < s.CARDS.size() else ": the full set. The Gazette has run out of flags, and will start again."])
	btn_give_up.visible = not c.is_empty() and g.phase == g.PH_PORT
	btn_give_up.text = "Give it up"
	btn_close.text = "Decide later" if c.is_empty() and not s.offers.is_empty() else "Close"
	visible = true
	card.reset_size()


func close() -> void:
	visible = false


func _pick(id: String) -> void:
	visible = false
	g.season.pick(g, id)


func _on_give_up() -> void:
	if not asking:
		asking = true
		btn_give_up.text = "Really give it up"
		return
	visible = false
	g.season.give_up(g)


func _slip(c: Dictionary, can_pick: bool, w: float) -> void:
	# A card: the pennant, what it asks in full, and how it stands if it is under way.
	var s = g.season
	var under_way: bool = s.card == str(c["id"])
	var slip := PanelContainer.new()
	slip.add_theme_stylebox_override("panel", UITheme.paper())
	slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slip.custom_minimum_size = Vector2(w, 0)
	row_cards.add_child(slip)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	slip.add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	col.add_child(top)
	var art := Art.new()
	art.id = str(c["id"])
	art.custom_minimum_size = Vector2(52, 74)
	top.add_child(art)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 4)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(words)
	var inner: float = w - 92.0
	if not under_way:
		var t := _label(words, 19, UITheme.INK, inner)
		t.text = str(c["title"])
	_label(words, 13, UITheme.INK.lightened(0.25), inner).text = str(c["blurb"])
	for line in s.asks(c, s.size if under_way else g.ship_size()):
		_label(col, 14, UITheme.INK, w - 30.0).text = "-  " + line
	if under_way:
		for r in s.rows(g).slice(1):
			_label(col, 14, UITheme.RED if r[2] else UITheme.SEA, w - 30.0).text = "%s: %s" % [r[0], r[1]]
	elif s.pennants.has(str(c["id"])):
		_label(col, 13, UITheme.SEA, w - 30.0).text = "You have this pennant already. The prize is the same."
	if can_pick:
		var gap := Control.new()
		gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_child(gap)
		var b := _button(col, "Sail for this one", w - 60.0, _pick.bind(str(c["id"])))
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		UITheme.primary(b)
		picks.append(b)


func _label(parent: Control, fs: int, colour: Color, w: float = TEXT_W) -> Label:
	var l := Label.new()
	l.custom_minimum_size = Vector2(w, 0)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", colour)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, w: float, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, 38)
	b.add_theme_font_size_override("font_size", 16)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(UITheme.INK, 0.72)
	dim.size = SCREEN
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var centre := CenterContainer.new()
	centre.size = SCREEN
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	card = PanelContainer.new()
	card.custom_minimum_size = Vector2(CARD_W, 0)
	var sb := UITheme.panel_box()
	sb.shadow_size = 14
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 18
	sb.content_margin_bottom = 20
	card.add_theme_stylebox_override("panel", sb)
	centre.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	card.add_child(col)
	lbl_kicker = _label(col, 12, UITheme.INK, 0.0)
	lbl_kicker.autowrap_mode = TextServer.AUTOWRAP_OFF
	lbl_kicker.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	lbl_kicker.add_theme_stylebox_override("normal", UITheme.box(UITheme.BRASS, UITheme.INK, 0, 4, 8.0, 2.0))
	lbl_title = _label(col, 28, UITheme.BRASS)
	UITheme.heading(lbl_title, 28)
	lbl_intro = _label(col, 15, UITheme.CREAM)
	row_cards = HBoxContainer.new()
	row_cards.add_theme_constant_override("separation", 20)
	col.add_child(row_cards)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	col.add_child(foot)
	rail = Art.new()
	rail.custom_minimum_size = Vector2(334, 44)
	foot.add_child(rail)
	lbl_rail = _label(foot, 13, UITheme.MUTED, TEXT_W - 348.0)
	lbl_rail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row_answer = HBoxContainer.new()
	row_answer.alignment = BoxContainer.ALIGNMENT_CENTER
	row_answer.add_theme_constant_override("separation", 12)
	col.add_child(row_answer)
	btn_give_up = _button(row_answer, "Give it up", 180.0, _on_give_up)
	btn_close = _button(row_answer, "Close", 160.0, close)
	UITheme.quiet(btn_close)
