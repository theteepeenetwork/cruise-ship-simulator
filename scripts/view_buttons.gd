extends Control
# The little brass column down the left of the sea: closer, further off, and the whole ship.

const UITheme = preload("res://scripts/ui_theme.gd")
const SIDE := 34.0
const GAP := 4.0

var g
var at_x := 12.0
var btns := {}


func setup(game) -> void:
	g = game
	name = "ViewButtons"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add("in", "+", "Closer (the wheel, or +)", func(): g.view.zoom_by(1.25, g.view.window_area().get_center()))
	add("out", "-", "Further off (the wheel, or -)", func(): g.view.zoom_by(0.8, g.view.window_area().get_center()))
	add("fit", "Ship", "The whole ship again (F). Drag with the middle button, or use the arrow keys, to look about.", func(): g.view.whole = true)


func add(id: String, text: String, tip: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 11 if text.length() > 2 else 20)
	b.theme = UITheme.build()
	for st in ["normal", "hover", "pressed", "disabled"]:
		var box: StyleBox = b.get_theme_stylebox(st).duplicate()
		for m in ["left", "right", "top", "bottom"]:
			box.set("content_margin_" + m, 0.0)
		b.add_theme_stylebox_override(st, box)
	b.pressed.connect(cb)
	add_child(b)
	btns[id] = b


func _process(_d: float) -> void:
	if g == null or g.menu == null:
		return
	visible = not g.modal_open() and g.open_panel_name() == ""
	btns["fit"].disabled = g.view.whole
	btns["out"].disabled = g.view.whole
	var x: float = 12.0
	if g.details.visible and g.details.position.x < 640.0:      # the card has hopped over to this side
		x += g.details.position.x + g.details.size.x
	var y: float = g.view.window_area().end.y - (SIDE + GAP) * btns.size()
	for id in btns:
		btns[id].position = Vector2(x, y)
		btns[id].size = Vector2(SIDE, SIDE)
		y += SIDE + GAP
