extends RefCounted
# Cruise Shipulator - the ship's-office look: one palette, one Theme and a few helpers,
# shared by the HUD, the menu and every overlay panel. Everything is built from
# StyleBoxFlat and the engine's own font; the few icons (tick boxes, slider knob, arrows)
# are drawn into images here, so there are no art files.
#
#   const UITheme = preload("res://scripts/ui_theme.gd")
#   theme = UITheme.build()            # on a screen's top Control; children inherit it
#   UITheme.primary(btn_set_sail)      # the one main action on a screen
#   UITheme.heading(lbl_title)         # brass heading

# ---------------------------------------------------------------- palette
const NAVY := Color("14304a")      # panel fill
const DEEP := Color("0d2236")      # bars, wells, the darkest surfaces
const INK := Color("0a1a2a")       # text on paper and on brass, outlines
const CREAM := Color("f6ecd2")     # main text on dark, paper fill
const BRASS := Color("e2b04a")     # accents, borders, headings
const CORAL := Color("e8604c")     # primary action, warnings
const TEAL := Color("2a9d8f")      # positive, money up
const SEA := Color("1c6e8c")
const SKY := Color("8fd3e8")
const RED := Color("d64545")       # loss
const MUTED := Color("9fb3c8")     # secondary text

# Tints of the palette for small text on NAVY/DEEP, where TEAL and RED themselves are too
# dark to read comfortably, and a dimmer grey-blue for "not available" text.
const TEAL_LT := Color("62d2bf")
const CORAL_LT := Color("ff917c")
const FAINT := Color("7c94aa")
# Button blues: a shade or two up from the panel.
const BTN := Color("1f4a6b")
const BTN_HOVER := Color("2a6088")
const BTN_EDGE := Color("3f7299")
const BTN_OFF := Color("172c40")
const BTN_OFF_EDGE := Color("24405a")
const BACKDROP := Color(0.031, 0.082, 0.133, 0.97)   # behind a full-screen overlay

const FONT_SIZE := 13

static var _cache: Theme = null


# ---------------------------------------------------------------- stylebox helpers
# A plain rounded box. The margins are the content margins on all four sides (-1 = default).
static func box(bg: Color, border: Color = Color(0, 0, 0, 0), width: int = 1, radius: int = 6, margin_h: float = -1.0, margin_v: float = -1.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	if margin_h >= 0.0:
		s.content_margin_left = margin_h
		s.content_margin_right = margin_h
	if margin_v >= 0.0:
		s.content_margin_top = margin_v
		s.content_margin_bottom = margin_v
	return s


# The standard panel: navy, brass edge, round corners, a soft shadow.
static func panel_box() -> StyleBoxFlat:
	var s := box(NAVY, BRASS, 2, 10, 12.0, 10.0)
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 6
	s.shadow_offset = Vector2(0, 3)
	return s


# Cream paper with an ink edge, for reports, letters and anything head office sends.
static func paper() -> StyleBoxFlat:
	var s := box(CREAM, INK, 2, 6, 16.0, 12.0)
	s.shadow_color = Color(0, 0, 0, 0.4)
	s.shadow_size = 5
	s.shadow_offset = Vector2(2, 3)
	return s


# A DEEP strip with a brass edge underneath (or on top, for a bar along the bottom).
static func bar(edge_on_top: bool = false) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = DEEP
	s.border_color = BRASS
	if edge_on_top:
		s.border_width_top = 2
	else:
		s.border_width_bottom = 2
	s.content_margin_left = 10.0
	s.content_margin_right = 10.0
	s.content_margin_top = 4.0
	s.content_margin_bottom = 4.0
	return s


# A row or card inside a panel. kind: "" (plain), "done" (finished, teal tinge), "now"
# (the current one, brass edge), "dim" (not available), "well" (a dark inset).
static func row(kind: String = "") -> StyleBoxFlat:
	match kind:
		"done":
			return box(Color("143d44"), Color("2a7f78"), 1, 6)
		"now":
			return box(Color("3d3520"), BRASS, 2, 6)
		"dim":
			return box(Color(0.04, 0.10, 0.16, 0.6), Color("1d3a55"), 1, 6)
		"well":
			return box(DEEP, Color("2a4f70"), 1, 5)
	return box(Color("1a3c5a"), Color("2f5a7e"), 1, 6)


# An option "chip" (one of several choices in a row). state: "" (not chosen), "hover",
# "on" (the chosen one: brass), "off" (disabled).
static func chip(state: String = "") -> StyleBoxFlat:
	match state:
		"hover":
			return box(BTN_HOVER, BRASS, 1, 6, 4.0, 3.0)
		"on":
			return box(BRASS, CREAM, 1, 6, 4.0, 3.0)
		"off":
			return box(BTN_OFF, BTN_OFF_EDGE, 1, 6, 4.0, 3.0)
	return box(BTN, BTN_EDGE, 1, 6, 4.0, 3.0)


# ---------------------------------------------------------------- widget helpers
# The call-to-action look: coral, for the one main button on a screen.
static func primary(b: Button) -> void:
	var normal := box(CORAL, Color("ffb09f"), 1, 6, 4.0, 3.0)
	normal.border_width_bottom = 3
	normal.border_color = Color("a83a2a")
	var hover := box(Color("f47a66"), CREAM, 1, 6, 4.0, 3.0)
	hover.border_width_bottom = 3
	var pressed := box(BRASS, CREAM, 1, 6, 4.0, 3.0)
	pressed.border_width_top = 3
	var off := box(Color("4a3a40"), Color("5d4a50"), 1, 6, 4.0, 3.0)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("disabled", off)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_hover_pressed_color", INK)
	b.add_theme_color_override("font_focus_color", INK)
	b.add_theme_color_override("font_disabled_color", Color("a8959a"))


# The secondary look: flat, an outline only, for Cancel and friends.
static func quiet(b: Button) -> void:
	var normal := box(Color(0, 0, 0, 0), Color("365d80"), 1, 6, 4.0, 3.0)
	var hover := box(Color(1, 1, 1, 0.07), MUTED, 1, 6, 4.0, 3.0)
	var pressed := box(Color(1, 1, 1, 0.14), BRASS, 1, 6, 4.0, 3.0)
	var off := box(Color(0, 0, 0, 0), Color("223c55"), 1, 6, 4.0, 3.0)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("disabled", off)
	b.add_theme_color_override("font_color", MUTED)
	b.add_theme_color_override("font_hover_color", CREAM)
	b.add_theme_color_override("font_pressed_color", BRASS)
	b.add_theme_color_override("font_hover_pressed_color", BRASS)
	b.add_theme_color_override("font_focus_color", CREAM)
	b.add_theme_color_override("font_disabled_color", FAINT)


# A brass heading.
static func heading(l: Label, size: int = 20) -> void:
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", BRASS)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)


# Money up is TEAL, money down is RED (best on paper or large; see money_colour_on_dark).
static func money_colour(v: float) -> Color:
	return TEAL if v >= 0.0 else RED


# The same idea in the lighter tints, for small figures on a navy panel.
static func money_colour_on_dark(v: float) -> Color:
	return TEAL_LT if v >= 0.0 else CORAL_LT


# The strip across the top of a full-screen overlay: add it first, labels go on top.
static func header_strip(parent: Control, height: float, width: float = 1280.0, edge: bool = false) -> Panel:
	var p := Panel.new()
	p.position = Vector2.ZERO
	p.size = Vector2(width, height)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := bar()
	if not edge:
		s.border_width_bottom = 0
	p.add_theme_stylebox_override("panel", s)
	parent.add_child(p)
	return p


# ---------------------------------------------------------------- the theme
static func build() -> Theme:
	if _cache != null:
		return _cache
	var t := Theme.new()
	t.default_font_size = FONT_SIZE

	# ---- Label
	t.set_color("font_color", "Label", CREAM)
	t.set_font_size("font_size", "Label", FONT_SIZE)

	# ---- Button (and the things that look like one)
	var b_normal := box(BTN, BTN_EDGE, 1, 6, 4.0, 3.0)
	var b_hover := box(BTN_HOVER, Color("7fb0d6"), 1, 6, 4.0, 3.0)
	var b_pressed := box(BRASS, CREAM, 1, 6, 4.0, 3.0)
	var b_off := box(BTN_OFF, BTN_OFF_EDGE, 1, 6, 4.0, 3.0)
	var b_focus := box(Color(0, 0, 0, 0), BRASS, 2, 6, 4.0, 3.0)
	b_focus.draw_center = false
	for cls in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", cls, b_normal)
		t.set_stylebox("hover", cls, b_hover)
		t.set_stylebox("pressed", cls, b_pressed)
		t.set_stylebox("hover_pressed", cls, b_pressed)
		t.set_stylebox("disabled", cls, b_off)
		t.set_stylebox("focus", cls, b_focus)
		t.set_color("font_color", cls, CREAM)
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, INK)
		t.set_color("font_hover_pressed_color", cls, INK)
		t.set_color("font_focus_color", cls, CREAM)
		t.set_color("font_disabled_color", cls, FAINT)
		t.set_color("icon_normal_color", cls, CREAM)
		t.set_color("icon_hover_color", cls, Color.WHITE)
		t.set_color("icon_pressed_color", cls, INK)
		t.set_color("icon_disabled_color", cls, FAINT)
		t.set_font_size("font_size", cls, FONT_SIZE)
		t.set_constant("h_separation", cls, 4)
	t.set_icon("arrow", "OptionButton", _arrow_icon(CREAM))
	t.set_constant("arrow_margin", "OptionButton", 6)

	# ---- CheckBox / CheckButton
	var flat := StyleBoxEmpty.new()
	flat.content_margin_left = 4.0
	flat.content_margin_right = 4.0
	flat.content_margin_top = 3.0
	flat.content_margin_bottom = 3.0
	for cls in ["CheckBox", "CheckButton"]:
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			t.set_stylebox(state, cls, flat)
		t.set_color("font_color", cls, CREAM)
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, CREAM)
		t.set_color("font_hover_pressed_color", cls, Color.WHITE)
		t.set_color("font_focus_color", cls, CREAM)
		t.set_color("font_disabled_color", cls, FAINT)
		t.set_constant("h_separation", cls, 6)
	t.set_icon("checked", "CheckBox", _check_icon(true, false))
	t.set_icon("unchecked", "CheckBox", _check_icon(false, false))
	t.set_icon("checked_disabled", "CheckBox", _check_icon(true, true))
	t.set_icon("unchecked_disabled", "CheckBox", _check_icon(false, true))
	t.set_icon("radio_checked", "CheckBox", _radio_icon(true, false))
	t.set_icon("radio_unchecked", "CheckBox", _radio_icon(false, false))
	t.set_icon("radio_checked_disabled", "CheckBox", _radio_icon(true, true))
	t.set_icon("radio_unchecked_disabled", "CheckBox", _radio_icon(false, true))
	t.set_icon("checked", "CheckButton", _switch_icon(true, false))
	t.set_icon("unchecked", "CheckButton", _switch_icon(false, false))
	t.set_icon("checked_disabled", "CheckButton", _switch_icon(true, true))
	t.set_icon("unchecked_disabled", "CheckButton", _switch_icon(false, true))

	# ---- Panel / PanelContainer / popups
	t.set_stylebox("panel", "Panel", panel_box())
	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_stylebox("panel", "PopupPanel", panel_box())
	var menu := box(DEEP, BRASS, 1, 6, 6.0, 6.0)
	menu.shadow_color = Color(0, 0, 0, 0.35)
	menu.shadow_size = 4
	t.set_stylebox("panel", "PopupMenu", menu)
	t.set_stylebox("hover", "PopupMenu", box(BTN_HOVER, Color(0, 0, 0, 0), 0, 4))
	var menu_sep := StyleBoxLine.new()
	menu_sep.color = Color(BRASS, 0.4)
	menu_sep.thickness = 1
	t.set_stylebox("separator", "PopupMenu", menu_sep)
	t.set_color("font_color", "PopupMenu", CREAM)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_color("font_disabled_color", "PopupMenu", FAINT)
	t.set_color("font_separator_color", "PopupMenu", BRASS)
	t.set_constant("v_separation", "PopupMenu", 6)
	t.set_constant("h_separation", "PopupMenu", 6)
	t.set_icon("radio_checked", "PopupMenu", _radio_icon(true, false))
	t.set_icon("radio_unchecked", "PopupMenu", _radio_icon(false, false))
	t.set_icon("checked", "PopupMenu", _check_icon(true, false))
	t.set_icon("unchecked", "PopupMenu", _check_icon(false, false))
	t.set_font_size("font_size", "PopupMenu", FONT_SIZE)

	# ---- LineEdit
	var le := box(DEEP, BTN_EDGE, 1, 5, 8.0, 5.0)
	var le_focus := box(DEEP, BRASS, 2, 5, 8.0, 5.0)
	var le_ro := box(BTN_OFF, BTN_OFF_EDGE, 1, 5, 8.0, 5.0)
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", le_focus)
	t.set_stylebox("read_only", "LineEdit", le_ro)
	t.set_color("font_color", "LineEdit", CREAM)
	t.set_color("font_placeholder_color", "LineEdit", FAINT)
	t.set_color("font_uneditable_color", "LineEdit", MUTED)
	t.set_color("caret_color", "LineEdit", BRASS)
	t.set_color("selection_color", "LineEdit", Color(BRASS, 0.4))

	# ---- sliders
	var track := box(DEEP, BTN_EDGE, 1, 4)
	track.content_margin_top = 4.0
	track.content_margin_bottom = 4.0
	track.content_margin_left = 4.0
	track.content_margin_right = 4.0
	var filled := box(Color(BRASS, 0.75), Color(0, 0, 0, 0), 0, 4)
	var filled_hi := box(BRASS, Color(0, 0, 0, 0), 0, 4)
	for cls in ["HSlider", "VSlider"]:
		t.set_stylebox("slider", cls, track)
		t.set_stylebox("grabber_area", cls, filled)
		t.set_stylebox("grabber_area_highlight", cls, filled_hi)
		t.set_icon("grabber", cls, _knob_icon(BRASS))
		t.set_icon("grabber_highlight", cls, _knob_icon(Color("f4cf7a")))
		t.set_icon("grabber_disabled", cls, _knob_icon(FAINT))
		t.set_icon("tick", cls, _tick_icon())

	# ---- scrolling: slim bars with a brass thumb
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	var sc_track := box(Color(DEEP, 0.8), Color(0, 0, 0, 0), 0, 4)
	sc_track.content_margin_left = 4.0
	sc_track.content_margin_right = 4.0
	sc_track.content_margin_top = 4.0
	sc_track.content_margin_bottom = 4.0
	var sc_grab := box(Color(BRASS, 0.7), Color(0, 0, 0, 0), 0, 4)
	var sc_grab_hi := box(BRASS, Color(0, 0, 0, 0), 0, 4)
	var sc_grab_down := box(Color("f4cf7a"), Color(0, 0, 0, 0), 0, 4)
	for cls in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", cls, sc_track)
		t.set_stylebox("scroll_focus", cls, sc_track)
		t.set_stylebox("grabber", cls, sc_grab)
		t.set_stylebox("grabber_highlight", cls, sc_grab_hi)
		t.set_stylebox("grabber_pressed", cls, sc_grab_down)

	# ---- ProgressBar
	t.set_stylebox("background", "ProgressBar", box(DEEP, BTN_EDGE, 1, 5))
	t.set_stylebox("fill", "ProgressBar", box(BRASS, DEEP, 1, 5))
	t.set_color("font_color", "ProgressBar", CREAM)
	t.set_color("font_outline_color", "ProgressBar", INK)
	t.set_constant("outline_size", "ProgressBar", 4)

	# ---- separators
	var hs := StyleBoxLine.new()
	hs.color = Color(BRASS, 0.55)
	hs.thickness = 1
	t.set_stylebox("separator", "HSeparator", hs)
	t.set_constant("separation", "HSeparator", 8)
	var vs := StyleBoxLine.new()
	vs.color = Color(BRASS, 0.55)
	vs.thickness = 1
	vs.vertical = true
	t.set_stylebox("separator", "VSeparator", vs)
	t.set_constant("separation", "VSeparator", 8)

	# ---- tooltips: a slip of cream paper
	var tip := box(CREAM, INK, 1, 4, 8.0, 5.0)
	tip.shadow_color = Color(0, 0, 0, 0.35)
	tip.shadow_size = 3
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", INK)
	t.set_color("font_shadow_color", "TooltipLabel", Color(0, 0, 0, 0))
	t.set_font_size("font_size", "TooltipLabel", FONT_SIZE)

	# ---- RichTextLabel
	t.set_color("default_color", "RichTextLabel", CREAM)
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	t.set_font_size("normal_font_size", "RichTextLabel", FONT_SIZE)
	t.set_font_size("bold_font_size", "RichTextLabel", FONT_SIZE)
	t.set_font_size("italics_font_size", "RichTextLabel", FONT_SIZE)

	_cache = t
	return t


# ---------------------------------------------------------------- drawn icons
# Coverage (0..1) of a pixel centre by a disc of radius r around the image centre c.
static func _disc(p: Vector2, c: Vector2, r: float) -> float:
	return clampf(r + 0.5 - p.distance_to(c), 0.0, 1.0)


# Coverage of a pixel centre by a rounded square of half-size h and corner radius r.
static func _rsquare(p: Vector2, c: Vector2, h: float, r: float) -> float:
	var d := (p - c).abs() - Vector2(h - r, h - r)
	var outside := Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length() + minf(maxf(d.x, d.y), 0.0) - r
	return clampf(0.5 - outside, 0.0, 1.0)


# Distance from p to the segment a-b.
static func _seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _over(under: Color, top: Color, cover: float) -> Color:
	var a := top.a * cover
	var out_a := a + under.a * (1.0 - a)
	if out_a <= 0.0:
		return Color(0, 0, 0, 0)
	var rgb := (Vector3(top.r, top.g, top.b) * a + Vector3(under.r, under.g, under.b) * under.a * (1.0 - a)) / out_a
	return Color(rgb.x, rgb.y, rgb.z, out_a)


static func _texture(img: Image) -> ImageTexture:
	return ImageTexture.create_from_image(img)


static func _check_icon(on: bool, disabled: bool) -> ImageTexture:
	var n := 18
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) / 2.0
	var edge: Color = FAINT if disabled else (BRASS if on else BTN_EDGE.lightened(0.25))
	var fill: Color = BTN_OFF if disabled else (BRASS if on else DEEP)
	var mark: Color = FAINT if disabled else INK
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var col := Color(0, 0, 0, 0)
			col = _over(col, edge, _rsquare(p, c, 8.0, 3.5))
			col = _over(col, fill, _rsquare(p, c, 6.5, 2.5))
			if on:
				var d := minf(_seg(p, Vector2(4.5, 9.5), Vector2(7.5, 12.5)), _seg(p, Vector2(7.5, 12.5), Vector2(13.5, 5.5)))
				col = _over(col, mark, clampf(1.5 - d, 0.0, 1.0))
			img.set_pixel(x, y, col)
	return _texture(img)


static func _radio_icon(on: bool, disabled: bool) -> ImageTexture:
	var n := 18
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) / 2.0
	var edge: Color = FAINT if disabled else (BRASS if on else BTN_EDGE.lightened(0.25))
	var fill: Color = BTN_OFF if disabled else DEEP
	var mark: Color = FAINT if disabled else BRASS
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var col := Color(0, 0, 0, 0)
			col = _over(col, edge, _disc(p, c, 7.5))
			col = _over(col, fill, _disc(p, c, 6.0))
			if on:
				col = _over(col, mark, _disc(p, c, 3.2))
			img.set_pixel(x, y, col)
	return _texture(img)


static func _switch_icon(on: bool, disabled: bool) -> ImageTexture:
	var w := 36
	var h := 18
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var a := Vector2(9.0, 9.0)
	var b := Vector2(27.0, 9.0)
	var track: Color = BTN_OFF if disabled else (TEAL if on else DEEP)
	var edge: Color = FAINT if disabled else (TEAL_LT if on else BTN_EDGE)
	var knob: Color = FAINT if disabled else (CREAM if on else MUTED)
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := _seg(p, a, b)
			var col := Color(0, 0, 0, 0)
			col = _over(col, edge, clampf(8.5 - d, 0.0, 1.0))
			col = _over(col, track, clampf(7.5 - d, 0.0, 1.0))
			col = _over(col, knob, _disc(p, b if on else a, 5.0))
			img.set_pixel(x, y, col)
	return _texture(img)


static func _knob_icon(colour: Color) -> ImageTexture:
	var n := 18
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) / 2.0
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var col := Color(0, 0, 0, 0)
			col = _over(col, INK, _disc(p, c, 8.0))
			col = _over(col, colour, _disc(p, c, 6.5))
			col = _over(col, Color(1, 1, 1, 0.45), _disc(p, c + Vector2(-1.5, -2.0), 2.0))
			img.set_pixel(x, y, col)
	return _texture(img)


static func _tick_icon() -> ImageTexture:
	var img := Image.create(2, 6, false, Image.FORMAT_RGBA8)
	img.fill(Color(MUTED, 0.6))
	return _texture(img)


static func _arrow_icon(colour: Color) -> ImageTexture:
	var n := 14
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := minf(_seg(p, Vector2(3.0, 5.0), Vector2(7.0, 9.5)), _seg(p, Vector2(7.0, 9.5), Vector2(11.0, 5.0)))
			img.set_pixel(x, y, Color(colour, clampf(1.4 - d, 0.0, 1.0)))
	return _texture(img)
