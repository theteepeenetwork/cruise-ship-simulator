extends Control
# Cruise Shipulator - the card for a swap: the old room outlined in red where it stands, the new one in gold where it
# would go, what each half costs, and one button that does both. The rules are in scripts/swap.gd; nothing is touched
# until the button is pressed, and a click anywhere off the card leaves the ship as she is.

const Swap = preload("res://scripts/swap.gd")
const UITheme = preload("res://scripts/ui_theme.gd")
const ShelfButton = preload("res://scripts/shelf_button.gd")

const SCREEN := Vector2(1280, 764)
const CARD_W := 460.0
const TEXT_W := CARD_W - 40.0
const GOLD := Color("ffd23f")

var g = null
var swap := {}
var seen_from := []
var card: PanelContainer
var lbl_title: Label
var lbl_what: Label
var lbl_sum: Label
var btn_do: Button
var btn_leave: Button


func _init() -> void:
	size = SCREEN
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UITheme.build()
	visible = false
	card = PanelContainer.new()
	var sb := UITheme.panel_box()
	sb.shadow_size = 14
	for side in ["content_margin_left", "content_margin_right"]:
		sb.set(side, 20)
	sb.content_margin_top = 14
	sb.content_margin_bottom = 16
	card.add_theme_stylebox_override("panel", sb)
	card.custom_minimum_size = Vector2(CARD_W, 0)
	add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	card.add_child(col)
	lbl_title = _label(col, 22, UITheme.BRASS)
	UITheme.heading(lbl_title, 22)
	lbl_what = _label(col, 14, UITheme.CREAM)
	lbl_sum = _label(col, 15, UITheme.TEAL_LT)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	btn_do = _button(row, "Do both", 200.0, _on_do)
	UITheme.primary(btn_do)
	btn_leave = _button(row, "Leave it", 140.0, close)
	UITheme.quiet(btn_leave)


func _label(parent: Control, fs: int, colour: Color) -> Label:
	var l := Label.new()
	l.custom_minimum_size = Vector2(TEXT_W, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", colour)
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


static func cash(v: float) -> String:
	return "%s$%s" % ["-" if v < 0.0 else "", ShelfButton.commas(int(absf(v)))]


func show_swap(s: Dictionary) -> void:
	if not Swap.still(g, s):
		g.announce_text("That swap will not do any more. Ask the Purser again.")
		return
	swap = s
	g.tool = ""
	g.show_deck(g.deck_of(s["cell"]))
	var new_name: String = str(g.DEFS[s["type"]]["name"])
	var old_name: String = str(g.DEFS[s["room"].type]["name"])
	lbl_title.text = "A %s for a %s" % [new_name, old_name]
	lbl_what.text = "Down comes %s, outlined in red. Up goes a %s, outlined in gold. You keep %d other %s." % [Swap.whereabouts(g, s["room"]), new_name, g.count_rooms(s["room"].type) - 1, old_name if g.count_rooms(s["room"].type) == 2 else old_name + "s"]
	var pay: float = Swap.to_pay(s)
	lbl_sum.text = "%s  %s\n%s, half refunded  -%s\n%s  %s" % [new_name, cash(s["cost"]), old_name, cash(s["refund"]), "To pay" if pay >= 0.0 else "Change", cash(absf(pay))]
	visible = true
	card.reset_size()
	place_card()
	queue_redraw()


func site(rect: Rect2i) -> Rect2:
	# Where a stretch of deck is on the screen.
	return g.view.on_screen(g.room_px(rect))


func both() -> Rect2:
	return site(swap["room"].rect).merge(site(Rect2i(swap["cell"], g.DEFS[swap["type"]]["size"])))


func place_card() -> void:
	# Beside the site, on whichever side has the room for it.
	var at: Rect2 = both().grow(24)
	var sz: Vector2 = card.get_combined_minimum_size()
	card.size = sz
	var x: float = at.position.x - sz.x if at.get_center().x > SCREEN.x / 2.0 else at.end.x
	card.position = Vector2(clampf(x, 12.0, SCREEN.x - sz.x - 12.0), clampf(at.get_center().y - sz.y / 2.0, 52.0, 690.0 - sz.y))


func close() -> void:
	visible = false
	swap = {}


func _on_do() -> void:
	var s: Dictionary = swap
	close()
	var gone: String = str(g.DEFS[s["room"].type]["name"])
	if Swap.carry_out(g, s):
		g.announce_text("The %s is gone and the %s is up. Nobody will mention it at dinner." % [gone, str(g.DEFS[s["type"]]["name"])])
	else:
		g.sfx("error")
		g.announce_text("The yard could not do it after all. Nothing has been changed.")
	g.advice.cached_at = -1.0


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and not card.get_rect().has_point(e.position):
		close()
		accept_event()


func _draw() -> void:
	if swap.is_empty():
		return
	var hole: Rect2 = both().grow(16)      # the rest of the ship steps back a little
	var shade := Color(UITheme.INK, 0.5)
	draw_rect(Rect2(0, 0, SCREEN.x, hole.position.y), shade)
	draw_rect(Rect2(0, hole.end.y, SCREEN.x, SCREEN.y - hole.end.y), shade)
	draw_rect(Rect2(0, hole.position.y, hole.position.x, hole.size.y), shade)
	draw_rect(Rect2(hole.end.x, hole.position.y, SCREEN.x - hole.end.x, hole.size.y), shade)
	var new_quad: PackedVector2Array = quad(Rect2i(swap["cell"], g.DEFS[swap["type"]]["size"]), 2.0)
	draw_colored_polygon(new_quad, Color(GOLD, 0.3))
	edge(new_quad, UITheme.INK, 9.0)
	edge(new_quad, GOLD, 5.0)
	var old_quad: PackedVector2Array = quad(swap["room"].rect, -4.0)
	edge(old_quad, UITheme.INK, 5.0)
	for i in 4:
		draw_dashed_line(old_quad[i], old_quad[(i + 1) % 4], Color("ff7a66"), 3.0, 9.0)
	var e: Array = g.entry_for(Rect2i(swap["cell"], g.DEFS[swap["type"]]["size"]), int(swap["door"]))      # and the way in
	var dir := Vector2(e[1])
	var mid: Vector2 = g.centre(e[0]) - dir * 13.0
	var across := Vector2(-dir.y, dir.x)
	var arrow := PackedVector2Array()
	for p in [mid + across * 10.0, mid - across * 10.0, mid + dir * 13.0]:
		arrow.append(g.view.iso.to_view(p))
	draw_colored_polygon(arrow, GOLD)


func quad(rect: Rect2i, grow: float) -> PackedVector2Array:
	return g.view.iso.quad(g.room_px(rect).grow(grow), 0.0)


func edge(q: PackedVector2Array, col: Color, w: float) -> void:
	draw_polyline(PackedVector2Array([q[0], q[1], q[2], q[3], q[0]]), col, w, true)


func _process(_delta: float) -> void:
	if visible and not swap.is_empty() and [g.view.iso.zoom, g.view.iso.origin] != seen_from:      # the ship moves as the Build shelf shuts: the outlines go with her
		seen_from = [g.view.iso.zoom, g.view.iso.origin]
		place_card()
		queue_redraw()
