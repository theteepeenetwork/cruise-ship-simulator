extends Button
# Cruise Shipulator - a build button: the name, a miniature of the thing, and its price.

const RoomArt = preload("res://scripts/room_art.gd")
const UITheme = preload("res://scripts/ui_theme.gd")

var id := ""
var title := ""
var cost := 0
var col := Color.WHITE
var size_tiles := Vector2i(1, 1)
var is_room := true
var can_afford := true
var chosen := false


func set_state(afford: bool, picked: bool) -> void:
	if afford != can_afford or picked != chosen:
		can_afford = afford
		chosen = picked
		queue_redraw()


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var ink: bool = chosen
	var text_col: Color = UITheme.INK if ink else UITheme.CREAM
	if chosen:
		draw_style_box(UITheme.box(UITheme.BRASS, UITheme.CREAM, 2, 6, 0, 0), Rect2(Vector2.ZERO, size))
	draw_string(font, Vector2(0, 12), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 10, text_col)
	var icon_r := Rect2(4, 16, minf(34.0, size.x * 0.44), 25)
	if is_room:
		RoomArt.icon(self, id, icon_r, col, size_tiles)
	else:
		tool_icon(icon_r)
	var price_col: Color = text_col
	if not can_afford:
		price_col = UITheme.RED if ink else UITheme.CORAL_LT
	elif not ink:
		price_col = UITheme.BRASS
	var px: float = icon_r.end.x + 2.0
	if cost <= 0:
		return
	if is_room:
		draw_string(font, Vector2(px, 33), "$%d" % cost, HORIZONTAL_ALIGNMENT_CENTER, size.x - px - 2.0, 10, price_col)
	else:
		draw_string(font, Vector2(24, 32), "$%d" % cost, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, price_col)


func tool_icon(r: Rect2) -> void:
	var c: Vector2 = Vector2(13, 29) if cost > 0 else Vector2(size.x / 2.0, 29)
	var b := Rect2(c - Vector2(9, 9), Vector2(18, 18))
	match id:
		"wall":
			draw_rect(b, Color(0.17, 0.22, 0.3))
			draw_rect(Rect2(b.position, Vector2(18, 5)), Color(0.36, 0.42, 0.52))
			draw_rect(b, UITheme.INK, false, 1.0)
		"carpet":
			draw_rect(b, Color(0.72, 0.16, 0.2))
			draw_rect(Rect2(b.position + Vector2(0, 2), Vector2(18, 2)), UITheme.BRASS)
			draw_rect(Rect2(b.position + Vector2(0, 14), Vector2(18, 2)), UITheme.BRASS)
		"stairs":
			draw_rect(b, Color(0.2, 0.22, 0.27))
			for i in 4:
				draw_rect(Rect2(b.position + Vector2(2, 2 + i * 4), Vector2(14, 3)), Color(0.93, 0.86, 0.62).darkened(0.12 * i))
		"lift":
			draw_rect(b, Color(0.3, 0.34, 0.42))
			draw_rect(b.grow(-2), Color(0.98, 0.93, 0.7))
			draw_rect(Rect2(b.position + Vector2(2, 2), Vector2(3, 14)), Color(0.62, 0.66, 0.72))
			draw_rect(Rect2(b.position + Vector2(13, 2), Vector2(3, 14)), Color(0.62, 0.66, 0.72))
		"bulldoze":
			draw_circle(c, 9.0, UITheme.CORAL)
			draw_line(c + Vector2(-4, -4), c + Vector2(4, 4), UITheme.CREAM, 3.0)
			draw_line(c + Vector2(4, -4), c + Vector2(-4, 4), UITheme.CREAM, 3.0)
