extends Control
# Cruise Shipulator - the ship's tannoy. Every announcement drops down under the top
# bar in full, stays long enough to read, and is kept in a short log.

const UITheme = preload("res://scripts/ui_theme.gd")

const AREA := Rect2(230, 44, 820, 60)      # where the banner appears: two rows of it as a rule
const KEEP := 9
const ROWS := 4               # the most a banner grows to. Nearly everything fits two; a homecoming with news from the shipyard and the crew needs more
const LOG_ROWS := 3           # and the most the log gives one old announcement

var text := ""
var centre_x := 640.0:      # the banner moves left when the details panel is open
	set(v):
		if v != centre_x:
			centre_x = v
			queue_redraw()
var age := 99.0
var hold := 0.0
var history: Array = []
var log_open := false
var font: Font
var sb: StyleBoxFlat = null
var settled := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1280, 764)
	font = ThemeDB.fallback_font


func say(t: String) -> void:
	text = t
	age = 0.0
	hold = 3.5 + t.length() * 0.055
	history.push_front(t)
	if history.size() > KEEP:
		history.resize(KEEP)
	queue_redraw()


func hush() -> void:
	# Take the banner down at once. The words stay in the log.
	if showing():
		age = hold + 1.0
		queue_redraw()


func toggle_log() -> void:
	log_open = not log_open
	queue_redraw()


func showing() -> bool:
	return age < hold + 0.5


func banner_rect() -> Rect2:
	var w: float = minf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x, AREA.size.x - 130.0)
	var lines: int = rows_of(text, AREA.size.x - 130.0, 15, ROWS)
	var bw: float = w + 126.0
	return Rect2(maxf(8.0, centre_x - bw / 2.0), AREA.position.y + 4.0, bw, 30.0 + (lines - 1) * 20.0)


func rows_of(t: String, width: float, fs: int, most: int) -> int:
	# How many rows this takes when wrapped to this width, up to `most`.
	return clampi(roundi(font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, width, fs).y / font.get_height(fs)), 1, most)


func _process(delta: float) -> void:
	if showing() or log_open:
		age += delta
		# Redraw while it slides in, shakes or fades; hold still in between.
		var moving: bool = age < 1.2 or age > hold - 0.1 or log_open
		if moving or not settled:
			settled = not moving
			queue_redraw()


func _draw() -> void:
	if log_open:
		# Long announcements wrap here as they did on the banner: the end of one is usually the part that says what to do.
		var rows := 1 if history.is_empty() else 0
		for old in history:
			rows += rows_of(str(old), 588.0, 13, LOG_ROWS)
		var lr := Rect2(clampf(centre_x - 310.0, 8.0, 652.0), 46, 620, 34 + rows * 20 + history.size() * 4)      # clear of the details panel, like the banner
		draw_style_box(UITheme.panel_box(), lr)
		draw_string(font, lr.position + Vector2(16, 22), "THE TANNOY SAID", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UITheme.BRASS)
		if history.is_empty():
			draw_string(font, lr.position + Vector2(16, 44), "Nothing yet. Suspiciously quiet.", HORIZONTAL_ALIGNMENT_LEFT, 588, 13, UITheme.MUTED)
		var ly := 44.0
		for i in history.size():
			draw_multiline_string(font, lr.position + Vector2(16, ly), str(history[i]), HORIZONTAL_ALIGNMENT_LEFT, 588, 13, LOG_ROWS, UITheme.CREAM if i == 0 else UITheme.MUTED)
			ly += rows_of(str(history[i]), 588.0, 13, LOG_ROWS) * 20.0 + 4.0
		return
	if not showing() or text == "":
		return
	var a: float = clampf(age / 0.18, 0.0, 1.0) * clampf((hold + 0.5 - age) / 0.5, 0.0, 1.0)
	var r: Rect2 = banner_rect()
	r.position.y += (1.0 - clampf(age / 0.18, 0.0, 1.0)) * -14.0
	if sb == null:
		sb = StyleBoxFlat.new()
	sb.bg_color = Color(UITheme.DEEP, 0.94 * a)
	sb.border_color = Color(UITheme.BRASS, a)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(15)
	sb.shadow_color = Color(0, 0, 0, 0.35 * a)
	sb.shadow_size = 6
	draw_style_box(sb, r)
	# the loudspeaker, shaking while it bings
	var sp: Vector2 = r.position + Vector2(22, 15)
	if age < 1.1:
		sp += Vector2(sin(age * 60.0) * 1.2, 0)
	var brass := Color(UITheme.BRASS, a)
	draw_rect(Rect2(sp + Vector2(-8, -4), Vector2(6, 8)), brass)
	draw_colored_polygon(PackedVector2Array([sp + Vector2(-2, -4), sp + Vector2(6, -9), sp + Vector2(6, 9), sp + Vector2(-2, 4)]), brass)
	if age < 1.1:
		for i in 2:
			draw_arc(sp + Vector2(6, 0), 5.0 + i * 4.0 + fmod(age * 10.0, 4.0), -0.7, 0.7, 6, Color(UITheme.BRASS, a * 0.7), 1.5)
	draw_string(font, r.position + Vector2(40, 20), "BING BONG", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, brass)
	draw_multiline_string(font, r.position + Vector2(112, 21), text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 126.0, 15, ROWS, Color(UITheme.CREAM, a))
