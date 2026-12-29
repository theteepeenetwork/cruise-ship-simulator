extends Control
# Cruise Shipulator - the price-setting overlay.
# One row per price category: name, five level buttons (the current one highlighted), the
# resulting price, a cheeky description, what the level does, and last cruise's takings and
# walk-aways. Built in code. Clicking a level sets it straight away on the Prices instance,
# refreshes the panel and emits `changed`; the Close button emits `closed`.

const Prices = preload("res://scripts/prices.gd")

const UITheme = preload("res://scripts/ui_theme.gd")

signal changed
signal closed

const SCREEN := Vector2(1280, 764)
const BODY := Rect2(16, 58, 1248, 628)
const ROW_Y := 30.0            # first row, inside BODY
const ROW_PITCH := 84.0
const ROW_H := 78.0
const BTN_X := 168.0
const BTN_W := 124.0
const BTN_PITCH := 128.0
const INFO_X := 816.0          # price / effect column
const LAST_X := 1012.0          # last cruise column

const C_GOLD := UITheme.BRASS
const C_DIM := UITheme.MUTED
const C_FAINT := UITheme.FAINT
const C_GOOD := UITheme.TEAL_LT
const C_BAD := UITheme.CORAL_LT

var prices = null              # the Prices instance being edited
var info := {}                 # category -> {"base", "have", "last_sales", "last_balks"}

var lbl_title: Label
var lbl_sub: Label
var lbl_foot: Label
var btn_close: Button
var rows := {}                 # category -> Dictionary of that row's controls
var sb := {}                   # shared styleboxes


func _init() -> void:
	position = Vector2.ZERO
	size = SCREEN
	mouse_filter = Control.MOUSE_FILTER_STOP     # swallow every click while open
	theme = UITheme.build()
	visible = false
	_build()


# ---------------------------------------------------------------- public API
# `p_prices` is a scripts/prices.gd instance. `p_info` maps category ->
# {"base": float list price at Fair (0 = not applicable), "have": bool (is there such an
# outlet aboard), "last_sales": float, "last_balks": int}. Missing categories and missing
# keys are fine: base 0, have true, no figures.
func open(p_prices, p_info: Dictionary = {}) -> void:
	prices = p_prices
	info = p_info
	visible = true
	refresh()


func refresh() -> void:
	if prices == null:
		return
	for c in Prices.CATS:
		var cat: String = c
		_refresh_row(cat)


func close() -> void:
	visible = false


# Same as clicking a level button. Handy for tests.
func pick(cat: String, n: int) -> void:
	_on_level(cat, n)


# ---------------------------------------------------------------- helpers
static func money_text(v: float) -> String:
	var cents := int(round(absf(v) * 100.0))
	var whole := int(cents / 100)
	var frac := cents % 100
	var digits := str(whole)
	var out := ""
	while digits.length() > 3:
		out = "," + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	out = digits + out
	if frac != 0:
		out += ".%02d" % frac
	return ("-$" if v < 0.0 else "$") + out


static func percent_text(m: float) -> String:
	return "%+d%%" % int(round((m - 1.0) * 100.0))


static func signed_text(v: float) -> String:
	if is_equal_approx(v, round(v)):
		return "%+d" % int(round(v))
	return "%+.1f" % v


func _info(cat: String) -> Dictionary:
	if info.has(cat) and info[cat] is Dictionary:
		var d: Dictionary = info[cat]
		return d
	return {}


func _label(parent: Control, pos: Vector2, sz: Vector2, font_size: int, color: Color = UITheme.CREAM) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = sz
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", 0)
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, pos: Vector2, sz: Vector2, handler: Callable, font_size: int = 13) -> Button:
	var b := Button.new()
	b.clip_text = true           # before the text, so a long label cannot widen the button
	b.add_theme_font_size_override("font_size", font_size)
	b.text = text
	b.position = pos
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(handler)
	parent.add_child(b)
	return b


func _rect(parent: Control, pos: Vector2, sz: Vector2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = sz
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _box(bg: Color, border: Color, width: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(3)
	return s


func _style(b: Button, normal: StyleBox, hovered: StyleBox) -> void:
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hovered)
	b.add_theme_stylebox_override("pressed", hovered)
	b.add_theme_stylebox_override("disabled", normal)


# ---------------------------------------------------------------- building
func _build() -> void:
	sb["lvl"] = UITheme.chip()
	sb["lvl_hover"] = UITheme.chip("hover")
	sb["lvl_sel"] = UITheme.chip("on")
	sb["row"] = UITheme.row()
	sb["row_none"] = UITheme.row("dim")

	_rect(self, Vector2.ZERO, SCREEN, UITheme.BACKDROP)
	UITheme.header_strip(self, 56.0)
	lbl_title = _label(self, Vector2(16, 2), Vector2(800, 36), 22, C_GOLD)
	UITheme.heading(lbl_title, 22)
	lbl_title.text = "The Price List"
	lbl_sub = _label(self, Vector2(16, 36), Vector2(1100, 18), 12, C_DIM)
	lbl_sub.text = "Dearer prices earn more per sale, but annoy the passengers and send some of them away empty-handed."

	var p := Panel.new()
	p.position = BODY.position
	p.size = BODY.size
	add_child(p)
	var heads := [["WHAT", 14.0], ["HOW MUCH", BTN_X], ["PRICE AND EFFECT", INFO_X], ["LAST CRUISE", LAST_X]]
	for h in heads:
		var hl := _label(p, Vector2(float(h[1]), 9), Vector2(260, 16), 11, C_GOLD)
		hl.text = str(h[0])

	var y := ROW_Y
	for c in Prices.CATS:
		var cat: String = c
		var r := {}
		var bg := Panel.new()
		bg.position = Vector2(6, y)
		bg.size = Vector2(BODY.size.x - 12, ROW_H)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.add_theme_stylebox_override("panel", sb["row"])
		p.add_child(bg)
		r["bg"] = bg
		var name_lbl := _label(bg, Vector2(10, 12), Vector2(146, 24), 16)
		name_lbl.text = Prices.cat_name(cat)
		r["name"] = name_lbl
		r["none"] = _label(bg, Vector2(10, 44), Vector2(146, 18), 12, C_FAINT)
		var btns: Array = []
		for n in Prices.LEVEL_NAMES.size():
			var b := _button(bg, Prices.level_name(n), Vector2(BTN_X - 6 + float(n) * BTN_PITCH, 8), Vector2(BTN_W, 32), _on_level.bind(cat, n), 12)
			btns.append(b)
		r["btns"] = btns
		r["desc"] = _label(bg, Vector2(BTN_X - 6, 48), Vector2(BTN_PITCH * 5.0 - 4.0, 20), 12, C_DIM)
		r["price"] = _label(bg, Vector2(INFO_X - 6, 12), Vector2(190, 24), 16)
		r["effect"] = _label(bg, Vector2(INFO_X - 6, 48), Vector2(192, 20), 12)
		r["takings"] = _label(bg, Vector2(LAST_X - 6, 14), Vector2(222, 20), 13)
		r["walked"] = _label(bg, Vector2(LAST_X - 6, 48), Vector2(222, 20), 12)
		rows[cat] = r
		y += ROW_PITCH

	lbl_foot = _label(self, Vector2(16, 700), Vector2(1000, 40), 12, C_DIM)
	lbl_foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_foot.text = "Penny pinchers mind a steep price more (and love a giveaway more) than high rollers do. The fare is charged at boarding: a dear ticket means fewer bookings, and guests who arrive expecting the earth."
	btn_close = _button(self, "Close", Vector2(1104, 698), Vector2(160, 44), _on_close, 16)
	UITheme.primary(btn_close)


# ---------------------------------------------------------------- refreshing
func _refresh_row(cat: String) -> void:
	var r: Dictionary = rows[cat]
	var d := _info(cat)
	var base := float(d.get("base", 0.0))
	var have := bool(d.get("have", true))
	var lvl: int = prices.level(cat)
	var faded := Color.WHITE if have else Color(1, 1, 1, 0.5)

	var bg: Panel = r["bg"]
	bg.add_theme_stylebox_override("panel", sb["row"] if have else sb["row_none"])
	var name_lbl: Label = r["name"]
	name_lbl.modulate = faded
	var none_lbl: Label = r["none"]
	none_lbl.text = "" if have else "(none aboard)"
	none_lbl.add_theme_color_override("font_color", C_FAINT)
	if cat == "fare" and float(d.get("suite_mult", 0.0)) > 0.0 and base > 0.0:
		# Suites are sold at a fixed multiple of the fare, so they get a line of their own under it.
		# From the fare before it was rounded for this list, so it is the figure the forecast and the Suite itself quote.
		none_lbl.text = "Suite fare: %s" % money_text(roundf(float(d.get("suite_base", base)) * prices.mult(cat) * float(d["suite_mult"])))
		none_lbl.add_theme_color_override("font_color", C_GOLD)

	var btns: Array = r["btns"]
	for n in btns.size():
		var b: Button = btns[n]
		var on: bool = n == lvl
		_style(b, sb["lvl_sel"] if on else sb["lvl"], sb["lvl_sel"] if on else sb["lvl_hover"])
		b.add_theme_color_override("font_color", UITheme.INK if on else UITheme.CREAM)
		b.add_theme_color_override("font_hover_color", UITheme.INK if on else Color.WHITE)
		b.add_theme_color_override("font_pressed_color", UITheme.INK if on else Color.WHITE)
		b.modulate = faded

	var desc: Label = r["desc"]
	desc.text = prices.describe(cat)
	desc.modulate = faded

	var m: float = prices.mult(cat)
	var price: Label = r["price"]
	if base > 0.0:
		price.text = "%s -> %s" % [money_text(base), money_text(base * m)]
	else:
		price.text = "x%.2f" % m
	price.add_theme_color_override("font_color", _tone(float(lvl - Prices.DEFAULT_LEVEL), UITheme.CREAM))
	price.modulate = faded

	var effect: Label = r["effect"]
	if cat == "fare":
		var bits: Array = ["%s bookings" % percent_text(prices.demand_mult())]
		var mood: float = prices.arrival_mood()
		if mood != 0.0:
			bits.append("arrival mood %s" % signed_text(mood))
		effect.text = ", ".join(PackedStringArray(bits))
	else:
		var j: float = prices.joy(cat, 1.0)
		var bc: float = prices.balk_chance(cat, 1.0)
		var parts: Array = []
		if j != 0.0:
			parts.append("mood %s a sale" % signed_text(j))
		if bc > 0.0:
			parts.append("%d%% walk away" % int(round(bc * 100.0)))
		effect.text = ", ".join(PackedStringArray(parts)) if parts.size() > 0 else "no hard feelings"
	effect.add_theme_color_override("font_color", _tone(float(lvl - Prices.DEFAULT_LEVEL), C_DIM))
	effect.modulate = faded

	var takings: Label = r["takings"]
	var walked: Label = r["walked"]
	takings.modulate = faded
	walked.modulate = faded
	if cat == "fare":
		takings.text = "%s in fares" % money_text(float(d["last_sales"])) if d.has("last_sales") else ""
		walked.text = ""
	elif d.has("last_sales") or d.has("last_balks"):
		var ls := float(d.get("last_sales", 0.0))
		var lb := int(d.get("last_balks", 0))
		takings.text = "%s taken" % money_text(ls)
		walked.text = "nobody walked away" if lb <= 0 else ("1 walked away" if lb == 1 else "%d walked away" % lb)
		walked.add_theme_color_override("font_color", C_DIM if lb <= 0 else C_BAD)
	else:
		takings.text = "" if not have else "no figures yet"
		takings.add_theme_color_override("font_color", C_FAINT)
		walked.text = ""
		return
	takings.add_theme_color_override("font_color", UITheme.CREAM)


# Green below Fair (good for the passengers), red above, `neutral` at Fair.
func _tone(delta: float, neutral: Color) -> Color:
	if delta < 0.0:
		return C_GOOD
	if delta > 0.0:
		return C_BAD
	return neutral


# ---------------------------------------------------------------- handlers
func _on_level(cat: String, n: int) -> void:
	if prices == null:
		return
	prices.set_level(cat, n)
	refresh()
	changed.emit()


func _on_close() -> void:
	close()
	closed.emit()
