extends Control
# Cruise Shipulator - a commission, as it arrives: a letter on a card over the dimmed
# screen, with its conditions, the fee, the forfeit and the three things a captain can do
# about it. Built in code. The rules and the words are in scripts/charters.gd; this only
# shows the one on the desk and passes the answer back.

const UITheme = preload("res://scripts/ui_theme.gd")

const SCREEN := Vector2(1280, 764)
const CARD_W := 680.0
const TEXT_W := CARD_W - 48.0


class Seal extends Control:
	# A blob of sealing wax with an anchor pressed into it, and the ribbon it holds down.
	func _init() -> void:
		custom_minimum_size = Vector2(64, 64)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := Vector2(32, 30)
		var wax := Color("b8322a")
		draw_colored_polygon(PackedVector2Array([c + Vector2(-9, 14), c + Vector2(-17, 34), c + Vector2(-9, 30), c + Vector2(-3, 36), c + Vector2(1, 14)]), UITheme.SEA)
		draw_colored_polygon(PackedVector2Array([c + Vector2(1, 14), c + Vector2(5, 36), c + Vector2(11, 30), c + Vector2(18, 33), c + Vector2(9, 12)]), UITheme.SEA.darkened(0.2))
		for i in 9:      # the wax ran a little before it set
			var a: float = TAU * float(i) / 9.0 + 0.3
			draw_circle(c + Vector2(cos(a), sin(a)) * 20.0, 6.5 + 1.5 * float(i % 3), wax)
		draw_circle(c, 21.0, wax)
		draw_circle(c, 15.5, wax.darkened(0.18))
		draw_arc(c, 15.5, 0.0, TAU, 32, wax.lightened(0.25), 1.5)
		var ink := wax.lightened(0.45)
		draw_line(c + Vector2(0, -8), c + Vector2(0, 9), ink, 2.5)
		draw_line(c + Vector2(-5, -4), c + Vector2(5, -4), ink, 2.5)
		draw_arc(c + Vector2(0, -10), 2.6, 0.0, TAU, 12, ink, 2.0)
		draw_arc(c + Vector2(0, 1), 8.5, 0.15 * PI, 0.85 * PI, 12, ink, 2.5)


var g = null
var card: PanelContainer
var lbl_kicker: Label
var lbl_title: Label
var lbl_from: Label
var lbl_letter: Label
var box_conds: VBoxContainer
var lbl_terms: Label
var lbl_money: Label
var row_answer: HBoxContainer
var btn_accept: Button
var btn_decline: Button
var btn_later: Button


func _init() -> void:
	position = Vector2.ZERO
	size = SCREEN
	mouse_filter = Control.MOUSE_FILTER_STOP      # swallow every click while open
	theme = UITheme.build()
	visible = false
	_build()


func setup(game) -> void:
	g = game


# ---------------------------------------------------------------- public
func show_offer() -> void:
	# Show whatever is on the desk: a letter to answer, or the one already accepted, to read again.
	var c: Dictionary = g.charters.current()
	if c.is_empty():
		visible = false
		return
	g.charters.measure(g)      # the fee and a few of the conditions are written for the ship
	var taken: bool = g.charters.taken
	lbl_kicker.text = "COMMISSION ACCEPTED" if taken else "A COMMISSION  -  BY THE MORNING POST"
	lbl_title.text = str(c["title"])
	lbl_from.text = "From " + str(c["from"])
	lbl_letter.text = str(c["letter"])
	for child in box_conds.get_children():
		box_conds.remove_child(child)
		child.queue_free()
	for cond in c["conds"]:
		var l := _label(box_conds, 15, UITheme.CREAM)
		l.text = "-  %s: %s" % [str(cond[3]), g.charters.want_text(c, cond, g.charters.size)]
	lbl_terms.text = (str(c.get("terms", "")) + (" The rating goes by how she has been doing lately: word gets about." if g.charters.asked > 0 else "") + " " + g.season.clash(g, str(c["id"]))).strip_edges()
	lbl_terms.visible = lbl_terms.text != ""
	lbl_money.text = "Keep every condition and the fee is %s for the %d days now planned, paid when you are home: a longer route pays more. Miss one and it is a forfeit of %s and %d reputation." % [g.charters.cash(g.charters.fee()), g.charters.days, g.charters.cash(g.charters.forfeit()), int(c["rep"])]
	var can: bool = not taken and g.phase == g.PH_PORT
	btn_accept.visible = can
	btn_decline.visible = can
	btn_later.text = "Decide later" if can else "Close"
	visible = true
	card.reset_size()


func close() -> void:
	visible = false


# ---------------------------------------------------------------- internals
func _on_accept() -> void:
	visible = false
	g.charters.accept(g)


func _on_decline() -> void:
	visible = false
	g.charters.decline(g)


func _label(parent: Control, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.custom_minimum_size = Vector2(TEXT_W, 0)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(text: String, width: float, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 38)
	b.add_theme_font_size_override("font_size", 16)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	row_answer.add_child(b)
	return b


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(UITheme.INK, 0.72)
	dim.position = Vector2.ZERO
	dim.size = SCREEN
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE     # this Control itself stops the clicks
	add_child(dim)

	var centre := CenterContainer.new()
	centre.position = Vector2.ZERO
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
	col.add_theme_constant_override("separation", 8)
	card.add_child(col)

	lbl_kicker = _label(col, 12, UITheme.INK)
	lbl_kicker.custom_minimum_size = Vector2.ZERO
	lbl_kicker.autowrap_mode = TextServer.AUTOWRAP_OFF
	lbl_kicker.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	lbl_kicker.add_theme_stylebox_override("normal", UITheme.box(UITheme.BRASS, UITheme.INK, 0, 4, 8.0, 2.0))
	lbl_title = _label(col, 28, UITheme.BRASS)
	UITheme.heading(lbl_title, 28)
	col.add_child(HSeparator.new())

	# The letter itself, on paper, with the sender's seal in the corner.
	var slip := PanelContainer.new()
	slip.add_theme_stylebox_override("panel", UITheme.paper())
	slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(slip)
	var across := HBoxContainer.new()
	across.add_theme_constant_override("separation", 12)
	slip.add_child(across)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 6)
	across.add_child(words)
	lbl_from = _label(words, 13, UITheme.INK.lightened(0.25))
	lbl_from.custom_minimum_size = Vector2(TEXT_W - 108.0, 0)
	lbl_letter = _label(words, 15, UITheme.INK)
	lbl_letter.custom_minimum_size = Vector2(TEXT_W - 108.0, 0)
	var seal := Seal.new()
	seal.size_flags_vertical = Control.SIZE_SHRINK_END
	across.add_child(seal)

	var head := _label(col, 13, UITheme.MUTED)
	head.text = "THE CONDITIONS"
	box_conds = VBoxContainer.new()
	box_conds.add_theme_constant_override("separation", 2)
	col.add_child(box_conds)
	lbl_terms = _label(col, 14, UITheme.CORAL_LT)
	lbl_money = _label(col, 14, UITheme.TEAL_LT)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 4)
	col.add_child(gap)

	row_answer = HBoxContainer.new()
	row_answer.alignment = BoxContainer.ALIGNMENT_CENTER
	row_answer.add_theme_constant_override("separation", 12)
	col.add_child(row_answer)
	btn_accept = _button("Accept", 180.0, _on_accept)
	UITheme.primary(btn_accept)
	btn_decline = _button("Decline", 140.0, _on_decline)
	btn_later = _button("Decide later", 160.0, close)
	UITheme.quiet(btn_later)
