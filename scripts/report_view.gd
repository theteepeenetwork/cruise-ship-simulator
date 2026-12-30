extends Panel
# Cruise Shipulator - the end-of-cruise report, laid out as a sheet of ship's paper:
# stars and the profit up top, the ledger as a table, the rest underneath.

const UITheme = preload("res://scripts/ui_theme.gd")

var body: RichTextLabel
var title := ""
var stars := 0
var pct := ""
var profit := 0.0
var pax_n := 0
var font_px := 13             # the size the last report was set in

const SMALLEST := 10          # the smallest type the sheet will go down to before it scrolls


func _init() -> void:
	size = Vector2(600, 656)      # from under the top bar to just above the bottom bar, which stays in sight and in reach
	add_theme_stylebox_override("panel", UITheme.paper())
	body = RichTextLabel.new()
	body.bbcode_enabled = true
	body.position = Vector2(26, 88)
	body.size = Vector2(548, 516)
	body.scroll_active = true
	body.add_theme_color_override("default_color", UITheme.INK)
	body.add_theme_font_size_override("normal_font_size", 13)
	body.add_theme_font_size_override("bold_font_size", 13)
	body.add_theme_constant_override("table_h_separation", 18)
	body.add_theme_constant_override("table_v_separation", 1)
	add_child(body)


func hexc(c: Color) -> String:
	return "#" + c.to_html(false)


func show_report(text: String, cruise_profit: float) -> void:
	profit = cruise_profit
	var lines: PackedStringArray = text.split("\n")
	var out := ""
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
	# Ledger: "Name:   $123" lines become a two-column table.
	var in_table := false
	while i < lines.size():
		var ln: String = lines[i]
		var colon: int = ln.find(":")
		var rest: String = ln.substr(colon + 1).strip_edges() if colon > 0 else ""
		var is_money: bool = colon > 0 and not ln.begins_with(" ") and (rest.begins_with("$") or rest.begins_with("-$")) and ln.substr(colon + 1).begins_with(" ")
		if is_money and ln.substr(0, colon).length() <= 16:
			if not in_table:
				out += "[table=2]"
				in_table = true
			var amount: String = rest.get_slice(" ", 0)
			var note: String = rest.substr(amount.length()).strip_edges()
			var c: Color = UITheme.RED if amount.begins_with("-") and amount != "-$0" else UITheme.INK
			var label: String = ln.substr(0, colon)
			if label == "Profit":
				out += "[cell][b]Profit[/b][/cell][cell][right][b][color=%s]%s[/color][/b][/right][/cell]" % [hexc(UITheme.money_colour(profit)), amount]
			else:
				out += "[cell]%s[/cell][cell][right][color=%s]%s[/color][/right]%s[/cell]" % [label, hexc(c), amount, ("  " + note) if note != "" else ""]
		else:
			if in_table:
				out += "[/table]\n"
				in_table = false
			if ln.strip_edges() == "":
				out += "[font_size=5]\n[/font_size]"      # half a line between sections: the sheet is only so tall
			elif ln.strip_edges().ends_with(":") and not ln.begins_with(" "):
				out += "[b]%s[/b]\n" % ln
			elif ln.begins_with("PROMOTED") or ln.begins_with("Goals met") or ln.begins_with("Charter kept"):
				out += "[color=%s][b]%s[/b][/color]\n" % [hexc(UITheme.SEA), ln]
			elif ln.begins_with("Shipping Gazette:"):      # the stars (scripts/stars.gd): the verdict in bold, then what the next star wants
				var cut: int = ln.find(". ")
				out += "[b]" + (ln if cut < 0 else ln.substr(0, cut + 1) + "[/b]" + ln.substr(cut + 1)) + ("[/b]" if cut < 0 else "") + "\n"
			elif ln.begins_with("Charter lost"):
				out += "[color=%s][b]%s[/b][/color]\n" % [hexc(UITheme.RED), ln]
			else:
				out += ln + "\n"
		i += 1
	if in_table:
		out += "[/table]\n"
	var n: int = text.count("\n")
	var fs: int = 13 if n < 22 else (12 if n < 24 else 11)      # the Gazette's paragraph made every report a little longer
	# That is a guess from the number of lines. Some of them wrap, so the sheet is measured too, and the type taken down a size at a time
	# (to 10 at the smallest) until it all fits; a cruise on which everything happened still scrolls.
	while true:
		body.add_theme_font_size_override("normal_font_size", fs)
		body.add_theme_font_size_override("bold_font_size", fs)
		body.text = out.strip_edges()
		if fs <= SMALLEST or body.get_content_height() <= int(body.size.y):
			break
		fs -= 1
	font_px = fs
	body.scroll_to_line(0)
	queue_redraw()


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	draw_string(font, Vector2(26, 32), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UITheme.INK)
	draw_rect(Rect2(26, 39, 548, 2), UITheme.BRASS)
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
	draw_string(font, Vector2(374, 54), word, HORIZONTAL_ALIGNMENT_RIGHT, 200, 12, Color(UITheme.INK, 0.7))
	draw_string(font, Vector2(374, 78), "$%d" % int(absf(profit)), HORIZONTAL_ALIGNMENT_RIGHT, 200, 24, UITheme.money_colour(profit))
	draw_rect(Rect2(26, 84, 548, 1), Color(UITheme.INK, 0.25))
