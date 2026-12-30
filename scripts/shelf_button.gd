extends BaseButton
# Cruise Shipulator - one control on the menu bar or on a shelf above it.
# It draws itself in every state the design asks for: normal, hover, pressed,
# keyboard focus, active, unavailable (with a padlock), too dear, and the two
# big buttons with a lip (BOARD and Hire).
#
# A locked button is not disabled: it still hovers, so it can say why.

const RoomArt = preload("res://scripts/room_art.gd")

const PANEL := Color("122134")
const FILL := Color("2a4968")
const EDGE := Color("4a7299")
const GOLD := Color("dab25c")
const CREAM := Color("f4ecd5")
const MINT := Color("80d0bf")
const CORAL := Color("d86954")
const OFF_FILL := Color("182a3f")
const DASH := Color("6d8298")
const OFF_TEXT := Color("a9b8c6")
const HOVER_FILL := Color("38628b")
const HOVER_EDGE := Color("a9c9e6")
const DOWN_FILL := Color("1d3550")
const LOSS := Color("ffb3a3")

signal chosen      # pressed while not locked

var kind := "menu"      # menu, shelf, tile, tool, board, hire, forecast, plain, advice
var title := "":
	set(v):
		if v != title:
			title = v
			queue_redraw()
var sub := "":
	set(v):
		if v != sub:
			sub = v
			queue_redraw()
var badge := "":
	set(v):
		if v != badge:
			badge = v
			queue_redraw()
var badge_hot := false:     # the badge wants looking at
	set(v):
		if v != badge_hot:
			badge_hot = v
			queue_redraw()
var figure := "":
	set(v):
		if v != figure:
			figure = v
			queue_redraw()
var tone := 0:      # forecast: 1 profit, -1 loss, 0 nothing to say yet
	set(v):
		if v != tone:
			tone = v
			queue_redraw()
var active := false:
	set(v):
		if v != active:
			active = v
			queue_redraw()
var locked := false:
	set(v):
		if v != locked:
			locked = v
			queue_redraw()
var dear := false:
	set(v):
		if v != dear:
			dear = v
			queue_redraw()
var tip := ""           # said in a tooltip while the pointer is over it
var icon: Texture2D
var padlock: Texture2D
var name_size := 12      # the size of a tile's name: the Build shelf sets it a size smaller
var room_id := ""
var cost := 0
var col := Color.WHITE
var size_tiles := Vector2i(1, 1)

static var bold: FontVariation
static var boxes := {}


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pressed.connect(_on_pressed)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func _on_pressed() -> void:
	if not locked:
		chosen.emit()


func _gui_input(e: InputEvent) -> void:
	# A mouse click must not leave the keyboard focus here, or Space would press
	# this button again instead of pausing the game.
	if e is InputEventMouseButton and not e.pressed and has_focus():
		release_focus.call_deferred()


static func heavy() -> Font:
	if bold == null:
		bold = FontVariation.new()
		bold.base_font = ThemeDB.fallback_font
		bold.variation_embolden = 0.55
	return bold


static func box(fill: Color, edge: Color, border: int, radius: int) -> StyleBoxFlat:
	var key := "%s|%s|%d|%d" % [fill.to_html(), edge.to_html(), border, radius]
	if not boxes.has(key):
		var sb := StyleBoxFlat.new()
		sb.bg_color = fill
		sb.border_color = edge
		sb.set_border_width_all(border)
		sb.set_corner_radius_all(radius)
		sb.anti_aliasing = true
		boxes[key] = sb
	return boxes[key]


static func dashed(ci: CanvasItem, r: Rect2, c: Color, width: float, radius: float = 8.0) -> void:
	# A dashed outline: four straight runs that stop short of the rounded corners.
	var a := r.position
	var b := r.end
	var k := radius * 0.6
	ci.draw_dashed_line(Vector2(a.x + k, a.y), Vector2(b.x - k, a.y), c, width, 5.0)
	ci.draw_dashed_line(Vector2(a.x + k, b.y), Vector2(b.x - k, b.y), c, width, 5.0)
	ci.draw_dashed_line(Vector2(a.x, a.y + k), Vector2(a.x, b.y - k), c, width, 5.0)
	ci.draw_dashed_line(Vector2(b.x, a.y + k), Vector2(b.x, b.y - k), c, width, 5.0)


static func tick(ci: CanvasItem, c: Vector2, s: float, colr: Color) -> void:
	ci.draw_polyline(PackedVector2Array([c + Vector2(-s, 0), c + Vector2(-s * 0.3, s * 0.7), c + Vector2(s, -s * 0.7)]), colr, 2.0)


static func cross(ci: CanvasItem, c: Vector2, s: float, colr: Color) -> void:
	ci.draw_line(c + Vector2(-s, -s), c + Vector2(s, s), colr, 2.0)
	ci.draw_line(c + Vector2(s, -s), c + Vector2(-s, s), colr, 2.0)


static func triangle(ci: CanvasItem, c: Vector2, s: float, up: bool, colr: Color) -> void:
	var d := -1.0 if up else 1.0
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s, -d * s * 0.6), c + Vector2(s, -d * s * 0.6), c + Vector2(0, d * s * 0.8)]), colr)


func _draw() -> void:
	var mode := get_draw_mode()
	var down: bool = mode == DRAW_PRESSED or mode == DRAW_HOVER_PRESSED
	var over: bool = is_hovered()
	var font: Font = ThemeDB.fallback_font
	var r := Rect2(Vector2.ZERO, size)
	var text_col := CREAM

	if kind == "board" or kind == "hire":
		if locked:
			draw_style_box(box(OFF_FILL, OFF_FILL, 0, 8), r)
			dashed(self, r.grow(-1), DASH, 2.0)
			var tw: float = heavy().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
			var x0: float = (size.x - tw - 22.0) / 2.0
			if padlock != null:
				draw_texture_rect(padlock, Rect2(x0, size.y / 2.0 - 7.0, 12, 9).grow(1.5), false, OFF_TEXT)
			draw_string(heavy(), Vector2(x0 + 22.0, size.y / 2.0 + 7.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, OFF_TEXT)
		else:
			var base: Color = CORAL if kind == "board" else MINT
			var lip: Color = Color("a94836") if kind == "board" else Color("4f9d8d")
			var face: Color = base
			if down:
				face = Color("c25a46") if kind == "board" else Color("6abfae")
			elif over:
				face = Color("e67c67") if kind == "board" else Color("98e0d1")
			var top := Rect2(0, 0, size.x, size.y - 5.0)
			if down:
				top.position.y = 5.0      # pressed: the face drops onto the lip
			else:
				draw_style_box(box(lip, lip, 0, 8), r)
			draw_style_box(box(face, face, 0, 8), top)
			var ty: float = top.position.y + top.size.y / 2.0
			if sub == "":
				draw_string(heavy(), Vector2(0, ty + 7.0), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, PANEL)
			else:
				var w1: float = heavy().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
				var w2: float = font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
				var sx: float = (size.x - w1 - w2 - 8.0) / 2.0
				draw_string(heavy(), Vector2(sx, ty + 7.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, PANEL)
				draw_string(font, Vector2(sx + w1 + 8.0, ty + 6.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, PANEL)
		ring(r)
		return

	# Every other kind shares one frame.
	var off := Vector2(0, 2) if down else Vector2.ZERO
	draw_set_transform(off)
	if active:
		draw_style_box(box(GOLD, CREAM, 2, 8), r)
		text_col = PANEL
	elif locked:
		draw_style_box(box(HOVER_FILL.lerp(OFF_FILL, 0.75) if over else OFF_FILL, OFF_FILL, 0, 8), r)
		dashed(self, r.grow(-1), DASH, 2.0)
		text_col = OFF_TEXT
	elif dear:
		draw_style_box(box(HOVER_FILL.lerp(OFF_FILL, 0.6) if over else OFF_FILL, OFF_FILL, 0, 8), r)
		dashed(self, r.grow(-1), DASH, 2.0)
	elif down:
		draw_style_box(box(DOWN_FILL, EDGE, 2, 8), r)
	elif over:
		draw_style_box(box(HOVER_FILL, HOVER_EDGE, 2, 8), r)
	else:
		draw_style_box(box(FILL, EDGE, 2, 8), r)
	if active and dear:
		dashed(self, r.grow(-1.5), GOLD.darkened(0.45), 3.0)

	match kind:
		"menu":
			var x := 12.0
			if icon != null:
				draw_texture_rect(icon, Rect2(x, size.y / 2.0 - 12.0, 24, 24), false, text_col)
				x += 34.0
			draw_string(font, Vector2(x, size.y / 2.0 + 6.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, text_col)
			x += font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 8.0
			if badge != "":
				var bw: float = maxf(22.0, heavy().get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 12.0)
				draw_style_box(box(Color("d86954") if badge_hot else PANEL, PANEL, 0, 9), Rect2(x, size.y / 2.0 - 9.0, bw, 18))
				draw_string(heavy(), Vector2(x, size.y / 2.0 + 5.0), badge, HORIZONTAL_ALIGNMENT_CENTER, bw, 13, CREAM)
				x += bw + 8.0
			if active:
				triangle(self, Vector2(x + 5.0, size.y / 2.0), 5.0, false, PANEL)
		"shelf":
			draw_string(font, Vector2(14, 27), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, text_col)
			if locked and padlock != null:
				var tw2: float = font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
				draw_texture_rect(padlock, Rect2(14.0 + tw2 + 9.0, 16, 12, 9), false, OFF_TEXT)
			var sub_col: Color = text_col if active or locked else CREAM.darkened(0.08)
			draw_string(font, Vector2(14, 47), sub, HORIZONTAL_ALIGNMENT_LEFT, size.x - 20.0, 12, sub_col)
		"advice":
			# The Purser's one line along the top of the Cruise shelf (scripts/advice.gd): who is speaking in gold, what he
			# says in cream, and at the far end where a click goes. A size smaller when the line is a long one.
			var door_w: float = 0.0 if sub == "" else font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 30.0
			var cut: int = title.find(": ")
			var who: String = title.substr(0, cut + 1) if cut > 0 else ""
			var says: String = title.substr(cut + 2) if cut > 0 else title
			var room: float = size.x - 24.0 - door_w
			var fs := 13
			if heavy().get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 6.0 + font.get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
				fs = 12
			var who_w: float = heavy().get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(heavy(), Vector2(12, size.y / 2.0 + 5.0), who, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GOLD)
			draw_string(font, Vector2(12.0 + who_w + 6.0, size.y / 2.0 + 5.0), says, HORIZONTAL_ALIGNMENT_LEFT, room - who_w - 6.0, fs, text_col)
			if sub != "":
				draw_string(font, Vector2(size.x - door_w, size.y / 2.0 + 4.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GOLD)
				var tip_at := Vector2(size.x - 14.0, size.y / 2.0)
				draw_colored_polygon(PackedVector2Array([tip_at + Vector2(-4, -5), tip_at + Vector2(4, 0), tip_at + Vector2(-4, 5)]), GOLD)
		"close":
			cross(self, size / 2.0, 5.0, text_col)
		"plain":
			draw_string(font, Vector2(0, size.y / 2.0 + 5.0), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, text_col)
		"forecast":
			var colr: Color = MINT if tone >= 0 else LOSS
			if active:
				colr = PANEL
			if tone == 0:
				draw_string(font, Vector2(0, size.y / 2.0 + 6.0), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, CREAM)
			else:
				var w1: float = font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
				var w2: float = heavy().get_string_size(figure, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
				var sx: float = (size.x - (22.0 + w1 + 8.0 + w2)) / 2.0
				triangle(self, Vector2(sx + 7.0, size.y / 2.0), 7.0, tone > 0, colr)
				draw_string(font, Vector2(sx + 22.0, size.y / 2.0 + 6.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, colr if active else colr.lerp(CREAM, 0.25))
				draw_string(heavy(), Vector2(sx + 22.0 + w1 + 8.0, size.y / 2.0 + 7.0), figure, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, colr)
		"tile", "tool":
			draw_string(font, Vector2(0, 16), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, name_size, text_col)
			var pic := Rect2(size.x / 2.0 - 21.0, 22, 42, 34)
			if kind == "tile":
				draw_style_box(box(Color("c9a56e"), Color("8a6a3c"), 1, 3), pic)
				RoomArt.icon(self, room_id, pic.grow(-3), col, size_tiles)
			else:
				tool_icon(pic.get_center())
			if dear or locked:
				draw_rect(pic.grow(1), Color(OFF_FILL, 0.4))
			if locked and kind == "tile" and padlock != null:
				draw_texture_rect(padlock, Rect2(pic.get_center() - Vector2(8, 6), Vector2(16, 12)), false, CREAM)
			if cost > 0:
				var price := "$%s" % commas(cost)
				if dear:
					var pw: float = heavy().get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 10.0
					draw_style_box(box(CORAL, CORAL, 0, 4), Rect2((size.x - pw) / 2.0, 62, pw, 18))
					draw_string(heavy(), Vector2(0, 76), price, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, CREAM)
				else:
					draw_string(heavy(), Vector2(0, 76), price, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, PANEL if active else CREAM)
	draw_set_transform(Vector2.ZERO)
	ring(r)


func ring(r: Rect2) -> void:
	if has_focus():
		draw_style_box(box(Color(0, 0, 0, 0), CREAM, 3, 12), r.grow(5))


static func commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


func tool_icon(c: Vector2) -> void:
	var b := Rect2(c - Vector2(14, 14), Vector2(28, 28))
	match room_id:
		"wall":
			draw_rect(b, Color(0.17, 0.22, 0.3))
			draw_rect(Rect2(b.position, Vector2(28, 8)), Color(0.36, 0.42, 0.52))
			draw_rect(b, PANEL, false, 1.0)
		"carpet":
			draw_rect(b, Color(0.72, 0.16, 0.2))
			draw_rect(Rect2(b.position + Vector2(0, 3), Vector2(28, 3)), GOLD)
			draw_rect(Rect2(b.position + Vector2(0, 22), Vector2(28, 3)), GOLD)
		"stairs":
			draw_rect(b, Color(0.2, 0.22, 0.27))
			for i in 4:
				draw_rect(Rect2(b.position + Vector2(3, 3 + i * 6), Vector2(22, 5)), Color(0.93, 0.86, 0.62).darkened(0.12 * i))
		"lift":
			draw_rect(b, Color(0.3, 0.34, 0.42))
			draw_rect(b.grow(-3), Color(0.98, 0.93, 0.7))
			draw_rect(Rect2(b.position + Vector2(3, 3), Vector2(5, 22)), Color(0.62, 0.66, 0.72))
			draw_rect(Rect2(b.position + Vector2(20, 3), Vector2(5, 22)), Color(0.62, 0.66, 0.72))
		"bulldoze":
			draw_circle(c + Vector2(0, 6), 15.0, CORAL)
			draw_line(c + Vector2(-6, 0), c + Vector2(6, 12), CREAM, 4.0)
			draw_line(c + Vector2(6, 0), c + Vector2(-6, 12), CREAM, 4.0)
