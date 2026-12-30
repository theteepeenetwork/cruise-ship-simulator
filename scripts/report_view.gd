extends Panel
# Cruise Shipulator - the end-of-cruise report, laid out as a sheet of ship's paper:
# stars and the profit up top, the ledger as a table, the rest underneath.
#
# A short report is one column on a narrow sheet, and leaves out what did not happen: a $0 row, or shelves nobody
# found empty (the printed report has every line). A long one (a commission, the Gazette, the Spa, the Theatre, trips
# ashore, goals) used to be squeezed down to 10 pt to fit. Now the sheet opens out instead: the books on the left
# (the ledger, the Gazette, a commission, goals and what the next cruise has sold) and what happened aboard on the
# right. Nothing is ever set smaller than 12 pt. The Purser's advice (scripts/advice.gd), when there is any,
# is a button of its own along the foot of the sheet.

const UITheme = preload("res://scripts/ui_theme.gd")

signal advice_pressed

var body: RichTextLabel       # the only column of a narrow sheet, and the left one of a wide sheet
var side: RichTextLabel       # the right column of a wide sheet
var advice_btn: Button        # the Purser's one line: a click goes to whatever sells it
var arrow: Polygon2D
var foot: Control = null      # the Back to port button, which the game owns: kept in the middle of the sheet
var title := ""
var stars := 0
var pct := ""
var profit := 0.0
var pax_n := 0
var font_px := 13             # the size the last report was set in
var wide := false             # and whether it took the wide sheet
var advice := ""

const SMALLEST := 12          # the smallest type the sheet will go down to before it scrolls
const SPOILED := 25           # units of food gone off that are worth a line when nobody went without
const SCREEN_W := 1280.0
const NARROW_W := 600.0
const WIDE_W := 1060.0
const WIDEST_W := 1220.0      # for the cruise on which everything happened: the long lines on the right stop wrapping
const MARGIN := 26.0
const LEFT_W := 452.0         # the books, on a wide sheet
const GUTTER := 30.0
const TOP := 88.0
const TEXT_H := 516.0         # from under the header to just above the Back to port button
const ADVICE_H := 46.0
const ADVICE_GAP := 8.0
const ADVICE := "Purser's advice"
const BOOKS := ["Shipping Gazette:", "PROMOTED", "Goals met", "Charter kept", "Charter lost", "Season", "Reputation "]      # lines that go with the ledger on a wide sheet
const SPILL := ["Shelves:", "Longest queue"]      # and these, when the right-hand column is full to the brim


func _init() -> void:
	size = Vector2(NARROW_W, 656)      # from under the top bar to just above the bottom bar, which stays in sight and in reach
	add_theme_stylebox_override("panel", UITheme.paper())
	body = column()
	side = column()
	side.visible = false
	advice_btn = Button.new()
	advice_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	advice_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	advice_btn.clip_text = false
	advice_btn.focus_mode = Control.FOCUS_NONE
	advice_btn.tooltip_text = "Back to port, and straight to it."
	advice_btn.add_theme_font_size_override("font_size", 12)
	advice_btn.add_theme_constant_override("line_spacing", -1)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var tint: float = 0.22 if state == "normal" or state == "focus" else (0.4 if state == "hover" else 0.6)
		var sb: StyleBoxFlat = UITheme.box(Color(UITheme.BRASS, tint), Color("9a7420"), 2, 8, 12.0, 4.0)
		sb.content_margin_right = 34.0      # room for the arrow
		advice_btn.add_theme_stylebox_override(state, sb)
	for colour in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		advice_btn.add_theme_color_override(colour, UITheme.INK)
	advice_btn.pressed.connect(func(): advice_pressed.emit())
	advice_btn.visible = false
	add_child(advice_btn)
	arrow = Polygon2D.new()      # it goes somewhere: the same arrow as the strip on the Cruise shelf
	arrow.polygon = PackedVector2Array([Vector2(-4, -6), Vector2(5, 0), Vector2(-4, 6)])
	arrow.color = Color("9a7420")
	advice_btn.add_child(arrow)


func column() -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.position = Vector2(MARGIN, TOP)
	l.size = Vector2(NARROW_W - 2.0 * MARGIN, TEXT_H)
	l.scroll_active = true
	l.add_theme_color_override("default_color", UITheme.INK)
	l.add_theme_font_size_override("normal_font_size", 13)
	l.add_theme_font_size_override("bold_font_size", 13)
	l.add_theme_constant_override("table_h_separation", 18)
	l.add_theme_constant_override("table_v_separation", 1)
	add_child(l)
	return l


func hexc(c: Color) -> String:
	return "#" + c.to_html(false)


func drawn_text() -> String:
	# Everything the sheet shows as text, whichever column it is in: for tests.
	return body.get_parsed_text() + ("\n" + side.get_parsed_text() if wide else "") + ("\n" + advice_btn.text if advice_btn.visible else "")


static func books(ln: String) -> bool:
	for b in BOOKS:
		if ln.begins_with(b):
			return true
	return false


static func nothing_to_say(ln: String) -> bool:
	# Excursions on a ship with no Tour Desk, shows with no Theatre, a handful of old lettuces: a first cruise is not told about them.
	if ln.begins_with("Shelves: 0 customers"):
		return int(ln.get_slice(", ", 1)) < SPOILED
	for row in ["Excursions:", "Events:", "Show fees:", "Port fees:", "Refunds:"]:
		if ln.begins_with(row):
			var sum: String = ln.substr(row.length()).strip_edges().get_slice(" ", 0)
			return (sum == "$0" or sum == "-$0") and (not ln.contains("(") or ln.contains("(0 furious)"))
	return false


func show_report(text: String, cruise_profit: float) -> void:
	profit = cruise_profit
	var lines: PackedStringArray = text.split("\n")
	var i := 0
	title = lines[0].strip_edges() if lines.size() > 0 else "CRUISE REPORT"
	# The line with the passenger count and the star rating feeds the header.
	while i < lines.size() and not lines[i].begins_with("Passengers:"):
		i += 1
	if i < lines.size():
		var head: String = lines[i]
		pax_n = int(head.get_slice(":", 1).strip_edges().get_slice(" ", 0))
		stars = head.count("*")
		var open: int = head.find("(")
		pct = head.substr(open + 1, head.find(")") - open - 1) if open >= 0 else ""
		i += 1
	else:
		i = 1
	# Every line is set once and goes into three texts: the whole report in order (the narrow sheet), and the books
	# and the rest (the two columns of the wide one). Ledger: "Name:   $123" lines become a two-column table.
	var out := ["", "", "", "", ""]       # all, books, aboard; and the last two again with the SPILL lines among the books
	var in_table := false
	var gap := [false, false, false, false, false]
	advice = ""
	while i < lines.size():
		var ln: String = lines[i]
		i += 1
		if ln.begins_with(ADVICE):      # the Purser's line is the button at the foot, not a line of the text
			advice = ln
			continue
		if nothing_to_say(ln):
			continue
		var colon: int = ln.find(":")
		var rest: String = ln.substr(colon + 1).strip_edges() if colon > 0 else ""
		var is_money: bool = colon > 0 and not ln.begins_with(" ") and (rest.begins_with("$") or rest.begins_with("-$")) and ln.substr(colon + 1).begins_with(" ")
		var bit := ""
		var to: int = 1 if books(ln) else 2
		if is_money and ln.substr(0, colon).length() <= 16:
			to = 1
			if not in_table:
				bit += "[table=2]"
				in_table = true
			var amount: String = rest.get_slice(" ", 0)
			var note: String = rest.substr(amount.length()).strip_edges()
			var c: Color = UITheme.RED if amount.begins_with("-") and amount != "-$0" else UITheme.INK
			var label: String = ln.substr(0, colon)
			if label == "Profit":
				bit += "[cell][b]Profit[/b][/cell][cell][right][b][color=%s]%s[/color][/b][/right][/cell]" % [hexc(UITheme.money_colour(profit)), amount]
			else:
				bit += "[cell]%s[/cell][cell][right][color=%s]%s[/color][/right]%s[/cell]" % [label, hexc(c), amount, ("  " + note) if note != "" else ""]
		else:
			if in_table:
				out[0] += "[/table]\n"
				out[1] += "[/table]\n"
				out[3] += "[/table]\n"
				in_table = false
			if ln.strip_edges() == "":
				gap = [true, true, true, true, true]      # half a line between sections: the sheet is only so tall
				continue
			elif ln.strip_edges().ends_with(":") and not ln.begins_with(" "):
				bit = "[b]%s[/b]\n" % ln
			elif ln.begins_with("PROMOTED") or ln.begins_with("Goals met") or ln.begins_with("Charter kept") or ln.begins_with("Season won"):
				bit = "[color=%s][b]%s[/b][/color]\n" % [hexc(UITheme.SEA), ln]
			elif ln.begins_with("Shipping Gazette:"):      # the stars (scripts/stars.gd): the verdict in bold, then what the next star wants
				var cut: int = ln.find(". ")
				bit = "[b]" + (ln if cut < 0 else ln.substr(0, cut + 1) + "[/b]" + ln.substr(cut + 1)) + ("[/b]" if cut < 0 else "") + "\n"
			elif ln.begins_with("Charter lost") or ln.begins_with("Season lost"):
				bit = "[color=%s][b]%s[/b][/color]\n" % [hexc(UITheme.RED), ln]
			else:
				bit = ln + "\n"
		for k in [0, to, 3 if to == 1 or SPILL.any(func(s): return ln.begins_with(s)) else 4]:
			if gap[k] and out[k] != "":
				out[k] += "[font_size=5]\n[/font_size]"
			gap[k] = false
			out[k] += bit
	if in_table:
		out[0] += "[/table]\n"
		out[1] += "[/table]\n"
		out[3] += "[/table]\n"
	# The narrow sheet at 13 pt if it all fits there, or at 12; if not, the wide one, at 13, at 12, and at 12 on the
	# widest sheet there is. Lines wrap, so it is measured, not guessed.
	advice_btn.visible = advice != ""
	advice_btn.text = advice
	var text_h: float = TEXT_H - ((ADVICE_H + ADVICE_GAP) if advice != "" else 0.0)
	wide = false
	font_px = 13
	lay_out(text_h)
	for fs in [13, SMALLEST]:
		font_px = fs
		set_type(body, out[0].strip_edges(), fs)
		if body.get_content_height() <= int(body.size.y):
			break
	if body.get_content_height() > int(body.size.y):
		wide = true
		for step in [[WIDE_W, 13], [WIDE_W, SMALLEST], [WIDEST_W, SMALLEST], [WIDEST_W, SMALLEST, 2]]:
			var fs: int = step[1]
			font_px = fs
			lay_out(text_h, step[0])
			var more: int = step[2] if step.size() > 2 else 0
			set_type(body, out[1 + more].strip_edges(), fs)
			set_type(side, out[2 + more].strip_edges(), fs)
			if body.get_content_height() <= int(body.size.y) and side.get_content_height() <= int(side.size.y):
				break
	body.scroll_to_line(0)
	side.scroll_to_line(0)
	queue_redraw()


func set_type(l: RichTextLabel, bb: String, fs: int) -> void:
	l.add_theme_font_size_override("normal_font_size", fs)
	l.add_theme_font_size_override("bold_font_size", fs)
	l.text = bb


func fits() -> bool:
	# Nothing on the sheet needs scrolling to be read.
	return body.get_content_height() <= int(body.size.y) and (not wide or side.get_content_height() <= int(side.size.y))


func lay_out(text_h: float, wide_w: float = WIDE_W) -> void:
	# The sheet stays centred where it was, and ends where it did: above the bottom bar.
	var mid: float = position.x + size.x / 2.0
	size.x = wide_w if wide else NARROW_W
	position.x = clampf(mid - size.x / 2.0, 0.0, SCREEN_W - size.x)
	body.size = Vector2(LEFT_W if wide else NARROW_W - 2.0 * MARGIN, text_h)
	side.visible = wide
	side.position = Vector2(MARGIN + LEFT_W + GUTTER, TOP)
	side.size = Vector2(size.x - side.position.x - MARGIN, text_h)
	advice_btn.position = Vector2(MARGIN, TOP + text_h + ADVICE_GAP)
	advice_btn.size = Vector2(size.x - 2.0 * MARGIN, ADVICE_H)
	arrow.position = Vector2(advice_btn.size.x - 18.0, ADVICE_H / 2.0)
	if foot != null:
		foot.position.x = (size.x - foot.size.x) / 2.0


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var w: float = size.x - 2.0 * MARGIN
	draw_string(font, Vector2(MARGIN, 32), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UITheme.INK)
	draw_rect(Rect2(MARGIN, 39, w, 2), UITheme.BRASS)
	for s in 5:
		var c := Vector2(42 + s * 34, 62)
		var pts := PackedVector2Array()
		for k in 10:
			var rr: float = 14.0 if k % 2 == 0 else 6.0
			var a: float = -PI / 2.0 + k * TAU / 10.0
			pts.append(c + Vector2(cos(a), sin(a)) * rr)
		draw_colored_polygon(pts, UITheme.BRASS if s < stars else Color(0.82, 0.78, 0.66))
		pts.append(pts[0])
		draw_polyline(pts, UITheme.INK, 1.5, true)
	draw_string(font, Vector2(206, 59), "%s happy" % pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UITheme.INK)
	draw_string(font, Vector2(206, 76), "%d passengers" % pax_n, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(UITheme.INK, 0.7))
	var word: String = "PROFIT" if profit >= 0.0 else "LOSS"
	draw_string(font, Vector2(size.x - MARGIN - 200.0, 54), word, HORIZONTAL_ALIGNMENT_RIGHT, 200, 12, Color(UITheme.INK, 0.7))
	draw_string(font, Vector2(size.x - MARGIN - 200.0, 78), "$%d" % int(absf(profit)), HORIZONTAL_ALIGNMENT_RIGHT, 200, 24, UITheme.money_colour(profit))
	draw_rect(Rect2(MARGIN, 84, w, 1), Color(UITheme.INK, 0.25))
	if wide:      # a rule down the gutter, and a word over each column
		draw_rect(Rect2(MARGIN + LEFT_W + GUTTER / 2.0, TOP + 4.0, 1, body.size.y - 8.0), Color(UITheme.INK, 0.2))
