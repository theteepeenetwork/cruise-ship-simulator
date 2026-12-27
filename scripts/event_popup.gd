extends Control
# Cruise Shipulator - the random event popup.
# A modal card over a dimmed screen, all built in code. It pauses nothing and changes
# nothing: it shows an event, emits choice_made when the player picks, shows the result
# the game hands back via show_result(), and emits dismissed on Continue (then hides).

const Events = preload("res://scripts/events.gd")

const UITheme = preload("res://scripts/ui_theme.gd")

signal choice_made(event_id: String, choice_index: int)
signal dismissed

const SCREEN := Vector2(1280, 764)
const CARD_W := 720.0
const TEXT_W := CARD_W - 48.0

const C_GOLD := UITheme.BRASS
const C_DIM := UITheme.MUTED
const C_GOOD := UITheme.TEAL_LT
const C_BAD := UITheme.CORAL_LT

var event_id := ""
var chosen := -1
var choice_buttons: Array = []

var card: PanelContainer
var lbl_kicker: Label
var lbl_title: Label
var lbl_text: Label
var box_choices: VBoxContainer
var box_result: VBoxContainer
var lbl_chosen: Label
var lbl_result: Label
var btn_continue: Button


func _init() -> void:
	position = Vector2.ZERO
	size = SCREEN
	mouse_filter = Control.MOUSE_FILTER_STOP      # swallow every click while open
	theme = UITheme.build()
	visible = false
	_build()


# ---------------------------------------------------------------- public API
# Show an event (a Dictionary from Events.pick_event / get_event) with its choices.
# ctx is the same context the game gave pick_event; "money" decides which buttons are enabled.
func show_event(event: Dictionary, ctx: Dictionary) -> void:
	event_id = str(event.get("id", ""))
	chosen = -1
	var where := "IN PORT" if str(ctx.get("day_type", "sea")) == "port" else "AT SEA"
	lbl_kicker.text = "EVENT %s  -  DAY %d OF %d" % [where, int(ctx.get("day", 1)), int(ctx.get("total_days", 1))]
	lbl_title.text = str(event.get("name", ""))
	lbl_text.text = str(event.get("text", ""))
	for child in box_choices.get_children():
		box_choices.remove_child(child)
		child.queue_free()
	choice_buttons.clear()
	var money := float(ctx.get("money", 0.0))
	var choices: Array = event.get("choices", [])
	for i in choices.size():
		var c: Dictionary = choices[i]
		var affordable: bool = Events.can_afford(event_id, i, money, ctx)
		var b := Button.new()
		b.text = str(c["label"])
		b.custom_minimum_size = Vector2(TEXT_W, 36)
		b.add_theme_font_size_override("font_size", 16)
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = not affordable
		b.pressed.connect(_on_choice.bind(i))
		box_choices.add_child(b)
		choice_buttons.append(b)
		var summary: String = Events.choice_summary(event_id, i, ctx)
		if not affordable:
			summary = "You cannot afford this (you have %s). %s" % [Events.money_text(money), summary]
		var s := _label(box_choices, 13, C_BAD if not affordable else C_DIM)
		s.text = summary
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if i < choices.size() - 1:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, 6)
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box_choices.add_child(gap)
	box_choices.visible = true
	box_result.visible = false
	visible = true
	card.reset_size()


# Replace the choices with what happened. Call after handling choice_made.
func show_result(result_text: String) -> void:
	var e: Dictionary = Events.get_event(event_id)
	var label := ""
	if not e.is_empty() and chosen >= 0:
		var choices: Array = e["choices"]
		var c: Dictionary = choices[chosen]
		label = str(c["label"])
	lbl_chosen.text = ("You chose: " + label) if label != "" else ""
	lbl_chosen.visible = label != ""
	lbl_result.text = result_text
	box_choices.visible = false
	box_result.visible = true
	visible = true
	card.reset_size()


func close() -> void:
	visible = false


# ---------------------------------------------------------------- internals
func _on_choice(i: int) -> void:
	if chosen >= 0:
		return                       # one decision per event
	chosen = i
	for b in choice_buttons:
		b.disabled = true
	choice_made.emit(event_id, i)


func _on_continue() -> void:
	visible = false
	dismissed.emit()


func _label(parent: Control, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.custom_minimum_size = Vector2(TEXT_W, 0)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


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

	# The kicker is a little coral tag, like the slip on a telegram.
	lbl_kicker = _label(col, 12, UITheme.INK)
	lbl_kicker.custom_minimum_size = Vector2.ZERO
	lbl_kicker.autowrap_mode = TextServer.AUTOWRAP_OFF
	lbl_kicker.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	lbl_kicker.add_theme_stylebox_override("normal", UITheme.box(UITheme.CORAL, UITheme.INK, 0, 4, 8.0, 2.0))
	lbl_title = _label(col, 28, C_GOLD)
	UITheme.heading(lbl_title, 28)
	col.add_child(HSeparator.new())
	lbl_text = _label(col, 15, UITheme.CREAM)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 4)
	col.add_child(gap)

	box_choices = VBoxContainer.new()
	box_choices.add_theme_constant_override("separation", 3)
	col.add_child(box_choices)

	box_result = VBoxContainer.new()
	box_result.add_theme_constant_override("separation", 14)
	box_result.visible = false
	col.add_child(box_result)
	lbl_chosen = _label(box_result, 13, C_DIM)
	# What happened arrives on a slip of paper.
	var slip := PanelContainer.new()
	slip.add_theme_stylebox_override("panel", UITheme.paper())
	slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box_result.add_child(slip)
	lbl_result = _label(slip, 15, UITheme.INK)
	lbl_result.custom_minimum_size = Vector2(TEXT_W - 32.0, 0)
	btn_continue = Button.new()
	btn_continue.text = "Continue"
	btn_continue.custom_minimum_size = Vector2(200, 38)
	btn_continue.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_continue.add_theme_font_size_override("font_size", 16)
	btn_continue.focus_mode = Control.FOCUS_NONE
	btn_continue.pressed.connect(_on_continue)
	UITheme.primary(btn_continue)
	box_result.add_child(btn_continue)
